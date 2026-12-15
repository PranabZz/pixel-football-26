-- store.lua — Player & team database: the data-access layer.
-- Owns schema versioning, migrations, seeding, validation, persistence and the read cache.
-- Gameplay, AI and rendering never call this module; main.lua (and tests) open a store and
-- `attach` it, which hands each team a plain cached `team.squad` for matches to read.
--
-- API (stable — a SQLite backend would keep it):
--   Store.open{ fs=, file=, teams= }        -> store   (creates, migrates, seeds, validates)
--   store:getTeam(id) / store:listTeams(kind)
--   store:getSquad(teamId) / store:getPlayer(id)
--   store:updateAttr(playerId, key, value)  -> ok, err (validated, saved)
--   store:reset()                            -> wipe + reseed
--   store:checkIntegrity()                   -> { problem strings }
--   store:attach(teams)                      -> sets team.squad / team.ratings / team.rating
local C = require("src.gameplay.players.attributes.catalog")
local Seed = require("src.data.db.seed")
local Ratings = require("src.data.ratings")
local Backend = require("src.data.db.lua_backend")

local Store = {}
Store.__index = Store
Store.SCHEMA_VERSION = 2
Store.FILE = "players_db.lua"
Store.DEV_FILE = "players_db_dev.lua" -- Developer Mode edits go here, never into the main file

local COLUMNS = {}
for i, k in ipairs(C.KEYS) do COLUMNS[i] = k end
COLUMNS[#COLUMNS + 1] = "weakFoot"

-- Migrations: MIGRATIONS[v] upgrades a db from v-1 to v. Never edit a shipped one; add v+1.
-- (Adding an attribute needs no migration: missing columns are filled by C.sanitize.)
local MIGRATIONS = {
  [1] = function(db) db.teams = db.teams or {}; db.players = db.players or {} end,
  -- v2: the 8 domestic clubs were removed (nations only). Their players are dropped by index().
  [2] = function(db)
    local keep = {}
    for _, t in ipairs(db.teams) do if t.kind ~= "club" then keep[#keep + 1] = t end end
    db.teams = keep
  end,
}

local function copy(t)
  local o = {}
  for k, v in pairs(t) do o[k] = v end
  return o
end

function Store.open(opts)
  local self = setmetatable({
    fs = opts.fs or Backend.memoryFs(), file = opts.file or Store.FILE,
    teams = opts.teams or {}, warnings = {}, cache = {}, dirty = false,
  }, Store)
  local db
  local raw = self.fs.read(self.file)
  if raw then
    local err
    db, err = Backend.decode(raw)
    if not db then
      -- Keep the unreadable file for inspection instead of silently overwriting it.
      self.fs.write(self.file .. ".corrupt", raw)
      self.warnings[#self.warnings + 1] = "database unreadable (" .. err .. "); backed up and reseeded"
    end
  end
  if not db and opts.copyFrom then db = opts.copyFrom:snapshot() end
  self.db = db or { schemaVersion = 0 }
  self:migrate()
  self:index()
  self:seedMissing()
  self:validate()
  self:recomputeRatings()
  if self.dirty then self:save() end
  return self
end

function Store:migrate()
  local db = self.db
  if db.schemaVersion > Store.SCHEMA_VERSION then
    self.warnings[#self.warnings + 1] = "database is newer than this game (v" .. db.schemaVersion .. ")"
    return
  end
  for v = db.schemaVersion + 1, Store.SCHEMA_VERSION do
    MIGRATIONS[v](db)
    db.schemaVersion = v
    self.dirty = true
  end
end

function Store:index()
  self.teamById, self.playerById, self.squadIds = {}, {}, {}
  local keepT, keepP = {}, {}
  for _, t in ipairs(self.db.teams) do
    if type(t.id) == "number" and not self.teamById[t.id] then self.teamById[t.id] = t; keepT[#keepT + 1] = t
    else self.dirty = true end
  end
  for _, p in ipairs(self.db.players) do
    -- Drop rows with duplicate/invalid ids or unknown teams (seed re-adds proper ones).
    if type(p.id) == "number" and not self.playerById[p.id] and self.teamById[p.teamId] then
      self.playerById[p.id] = p
      keepP[#keepP + 1] = p
    else self.dirty = true end
  end
  self.db.teams, self.db.players = keepT, keepP
end

function Store:seedMissing()
  local added = 0
  for _, team in ipairs(self.teams) do
    if not self.teamById[team.id] then
      local row = Seed.teamRow(team)
      self.db.teams[#self.db.teams + 1] = row
      self.teamById[row.id] = row
      added = added + 1
    end
    if team.identity then
      local seeded
      for slot = 1, #team.identity do
        if not self.playerById[Seed.playerId(team.id, slot)] then
          seeded = seeded or Seed.players(team)
          local p = seeded[slot]
          self.db.players[#self.db.players + 1] = p
          self.playerById[p.id] = p
          added = added + 1
        end
      end
    end
  end
  if added > 0 then self.dirty = true; self.cache = {} end
  return added
end

function Store:validate()
  local repaired = 0
  for _, p in ipairs(self.db.players) do
    if type(p.attrs) ~= "table" then p.attrs = {} end
    repaired = repaired + C.sanitize(p.attrs)
    if not C.OVR_WEIGHTS[p.position] then p.position = "MID"; repaired = repaired + 1 end
    if type(p.name) ~= "string" or p.name == "" then p.name = "Player " .. p.id; repaired = repaired + 1 end
    if type(p.num) ~= "number" then p.num = p.squadSlot or 99; repaired = repaired + 1 end
  end
  if repaired > 0 then
    self.dirty = true
    self.warnings[#self.warnings + 1] = repaired .. " invalid player fields repaired"
  end
  return repaired
end

function Store:recomputeRatings()
  for _, t in ipairs(self.db.teams) do
    local r = Ratings.team(self:getSquad(t.id))
    t.ratings = r
  end
end

function Store:save()
  local ok = self.fs.write(self.file, Backend.encode(self.db, COLUMNS))
  if ok then self.dirty = false
  else self.warnings[#self.warnings + 1] = "could not write " .. self.file end
  return ok
end

-- Deep copy of the raw rows, used to start the isolated dev database.
function Store:snapshot()
  local db = { schemaVersion = self.db.schemaVersion, teams = {}, players = {} }
  for i, t in ipairs(self.db.teams) do db.teams[i] = copy(t) end
  for i, p in ipairs(self.db.players) do local r = copy(p); r.attrs = copy(p.attrs); db.players[i] = r end
  return db
end

---------------------------------------------------------------- queries
function Store:getTeam(id)
  local t = self.teamById[id]
  return t and copy(t) or nil
end

function Store:listTeams(kind)
  local out = {}
  for _, t in ipairs(self.db.teams) do if not kind or t.kind == kind then out[#out + 1] = copy(t) end end
  return out
end

-- Read-only view of one player: stored fields + derived ones (ovr, style, legacy stats).
-- attrs is a copy, so a match can never write into the database by accident.
local function view(p)
  local v = copy(p)
  v.attrs = copy(p.attrs)
  v.role = p.position
  v.ovr = C.overall(p.position, p.attrs)
  v.style = C.style(p.position, p.attrs)
  local l = C.legacy(p.position, p.attrs)
  v.pas, v.def, v.sht, v.div, v.spd = l.pas, l.def, l.sht, l.div, l.spd
  if p.position ~= "GK" then v.div = nil end
  return v
end
Store.view = view

-- Cached per team until an update invalidates it. Returns views in squad order.
function Store:getSquad(teamId)
  local c = self.cache[teamId]
  if c then return c end
  local list = {}
  for _, p in ipairs(self.db.players) do if p.teamId == teamId then list[#list + 1] = p end end
  table.sort(list, function(a, b) return (a.squadSlot or 99) < (b.squadSlot or 99) end)
  for i, p in ipairs(list) do list[i] = view(p) end
  self.cache[teamId] = list
  return list
end

function Store:getPlayer(id)
  local p = self.playerById[id]
  return p and view(p) or nil
end

function Store:search(text)
  text = (text or ""):lower()
  local out = {}
  for _, p in ipairs(self.db.players) do
    if text == "" or p.name:lower():find(text, 1, true) then out[#out + 1] = view(p) end
  end
  return out
end

---------------------------------------------------------------- writes
function Store:updateAttr(playerId, key, value)
  local p = self.playerById[playerId]
  if not p then return false, "no player " .. tostring(playerId) end
  if type(value) ~= "number" or value ~= value then return false, "value must be a number" end
  if key == "weakFoot" then
    if value < C.WEAK_FOOT_MIN or value > C.WEAK_FOOT_MAX then return false, "weakFoot must be 1..5" end
  elseif not C.LABEL[key] then return false, "unknown attribute " .. tostring(key)
  elseif value < C.MIN or value > C.MAX then return false, key .. " must be " .. C.MIN .. ".." .. C.MAX end
  p.attrs[key] = math.floor(value + 0.5)
  p.edited = true -- marks hand-edited rows in inspectors
  self.cache[p.teamId] = nil
  local t = self.teamById[p.teamId]
  t.ratings = Ratings.team(self:getSquad(p.teamId))
  return self:save()
end

function Store:reset()
  self.db = { schemaVersion = 0 }
  self.cache = {}
  self:migrate()
  self:index()
  self:seedMissing()
  self:recomputeRatings()
  return self:save()
end

function Store:checkIntegrity()
  local problems, ids, nums = {}, {}, {}
  for _, p in ipairs(self.db.players) do
    if ids[p.id] then problems[#problems + 1] = "duplicate player id " .. p.id end
    ids[p.id] = true
    if not self.teamById[p.teamId] then problems[#problems + 1] = "player " .. p.id .. " has unknown team" end
    local key = p.teamId .. ":" .. tostring(p.num)
    if nums[key] then problems[#problems + 1] = "team " .. p.teamId .. " shirt " .. tostring(p.num) .. " used twice" end
    nums[key] = true
    for _, k in ipairs(C.KEYS) do
      local v = p.attrs[k]
      if type(v) ~= "number" or v < C.MIN or v > C.MAX then problems[#problems + 1] = "player " .. p.id .. " bad " .. k end
    end
  end
  for _, t in ipairs(self.db.teams) do
    local n = #self:getSquad(t.id)
    if n ~= 16 then problems[#problems + 1] = t.name .. " has " .. n .. " players" end
  end
  return problems
end

-- Give static team tables (kits, names, tactics) their squad and computed ratings.
function Store:attach(teams)
  for _, team in ipairs(teams) do
    local sq = self:getSquad(team.id)
    if #sq > 0 then
      team.squad = {}
      for i, p in ipairs(sq) do team.squad[i] = view(self.playerById[p.id]) end
      local row = self.teamById[team.id]
      team.ratings = row and row.ratings or Ratings.team(sq)
      team.rating = Ratings.legacy(team.ratings)
    end
  end
end

return Store
