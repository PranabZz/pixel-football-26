-- career/career.lua — One Club Career: the user's club, 15 AI clubs, the season's two divisions
-- (each a League with goals-first tie-breaks), promotion/relegation, history and saving.
-- Pure Lua, no love.*. File I/O goes through src/data/save_file.lua (injectable fs for tests).
local Cfg = require("src.career.config")
local Clubs = require("src.career.clubs")
local League = require("src.competitions.league")
local Save = require("src.data.save_file")

local Career = {}
Career.__index = Career
Career.FILE = "career_save.lua"

local function newLeague(self, div, ids)
  local teams = {}
  for i, id in ipairs(ids) do teams[i] = self:team(id) end
  local hasUser = false
  for _, id in ipairs(ids) do if id == self.club.id then hasUser = true end end
  return League.new(teams, hasUser and self:team(self.club.id) or nil, {
    name = Cfg.DIVISION_NAMES[div], halfSecs = self.halfSecs, difficulty = self.difficulty, tiebreak = "goals",
  })
end

-- clubOpts: name, short, primary, secondary, style, badge, stadium, formation, identity (see Clubs.newRecord).
function Career.new(clubOpts, opts)
  opts = opts or {}
  clubOpts.id, clubOpts.tier = Cfg.USER_CLUB_ID, Cfg.USER_TIER
  local self = setmetatable({
    version = Cfg.VERSION, season = 1, halfSecs = opts.halfSecs or Cfg.HALF_SECS,
    difficulty = opts.difficulty or Cfg.DIFFICULTY,
    club = Clubs.newRecord(clubOpts), ai = Clubs.generateAI(opts.seed or 0),
    divisionIds = { {}, {} }, history = {}, honours = {},
  }, Career)
  self.club.region = clubOpts.region
  for _, rec in ipairs(self.ai) do
    local ids = self.divisionIds[rec.startDivision]
    ids[#ids + 1] = rec.id
    rec.startDivision = nil
  end
  table.insert(self.divisionIds[2], 1, self.club.id)   -- the user's club starts in Division 2
  self:startSeason()
  return self
end

function Career:record(id)
  if id == self.club.id then return self.club end
  for _, r in ipairs(self.ai) do if r.id == id then return r end end
end

function Career:team(id) local r = self:record(id); return r and Clubs.team(r) end

function Career:allTeams()
  local t = { self:team(self.club.id) }
  for _, r in ipairs(self.ai) do t[#t + 1] = Clubs.team(r) end
  return t
end

function Career:startSeason()
  self.leagues = { newLeague(self, 1, self.divisionIds[1]), newLeague(self, 2, self.divisionIds[2]) }
end

function Career:userDivision()
  for d = 1, 2 do for _, id in ipairs(self.divisionIds[d]) do if id == self.club.id then return d end end end
end

function Career:userLeague() return self.leagues[self:userDivision()] end

function Career:position(id)
  local d = self:divisionOf(id)
  for _, row in ipairs(self.leagues[d]:standings()) do if row.id == id then return row.pos, row end end
end

function Career:divisionOf(id)
  for d = 1, 2 do for _, x in ipairs(self.divisionIds[d]) do if x == id then return d end end end
end

-- The user's next fixture (nil when the season is over).
function Career:userFixture()
  local lg = self:userLeague()
  if lg.completed then return nil end
  return lg:userFixture()
end

function Career:seasonOver() return self.leagues[1].completed and self.leagues[2].completed end

-- Record the user's result, then play out the rest of that matchweek in BOTH divisions (real fixtures,
-- league engine simulation). Returns false if the fixture is not the user's current one.
function Career:recordUserResult(fixture, hg, ag, goalLog, fpH, fpA)
  local lg = self:userLeague()
  if fixture ~= lg:userFixture() then return false end
  local week = lg.week
  lg:recordFixture(fixture, hg, ag, goalLog, fpH, fpA)
  lg:simRemainingInWeek(week)
  local other = self.leagues[3 - self:userDivision()]
  if not other.completed and other.week == week then other:simRemainingInWeek(week) end
  return true
end

-- Movements for the finished season: promoted (Div 2 top), relegated (Div 1 bottom), champions.
function Career:movements()
  local t1, t2 = self.leagues[1]:standings(), self.leagues[2]:standings()
  local up, down = {}, {}
  for i = 1, Cfg.PROMOTED do up[#up + 1] = t2[i].id end
  for i = #t1 - Cfg.RELEGATED + 1, #t1 do down[#down + 1] = t1[i].id end
  return { promoted = up, relegated = down, champion1 = t1[1].id, champion2 = t2[1].id }
end

-- Close the season: record history/honours, swap promoted/relegated clubs, generate new fixtures.
-- Squads, identities and (later) facilities and finances carry over untouched. Returns the movements.
function Career:endSeason()
  if not self:seasonOver() then return nil end
  local mv = self:movements()
  local div = self:userDivision()
  local pos, row = self:position(self.club.id)
  local status = "stayed"
  for _, id in ipairs(mv.promoted) do if id == self.club.id then status = "promoted" end end
  for _, id in ipairs(mv.relegated) do if id == self.club.id then status = "relegated" end end
  self.history[#self.history + 1] = { season = self.season, division = div, pos = pos, pts = row.pts,
    w = row.w, d = row.d, l = row.l, gf = row.gf, ga = row.ga, status = status }
  self.honours[#self.honours + 1] = { season = self.season, div1 = mv.champion1, div2 = mv.champion2 }

  local isUp, isDown = {}, {}
  for _, id in ipairs(mv.promoted) do isUp[id] = true end
  for _, id in ipairs(mv.relegated) do isDown[id] = true end
  local d1, d2 = {}, {}
  for _, id in ipairs(self.divisionIds[1]) do if isDown[id] then d2[#d2 + 1] = id else d1[#d1 + 1] = id end end
  for _, id in ipairs(self.divisionIds[2]) do if isUp[id] then d1[#d1 + 1] = id else d2[#d2 + 1] = id end end
  self.divisionIds = { d1, d2 }
  self.season = self.season + 1
  self:startSeason()
  return mv, status
end

---------------------------------------------------------------- save / load
local function strip(rec)
  local o = {}
  for k, v in pairs(rec) do if k ~= "_team" then o[k] = v end end
  return o
end

function Career:toTable()
  local ai = {}
  for i, r in ipairs(self.ai) do ai[i] = strip(r) end
  local leagues = {}
  for d = 1, 2 do
    local lg = self.leagues[d]
    leagues[d] = { name = lg.name, teamIds = lg.teamIds, userId = lg.userId, halfSecs = lg.halfSecs,
      difficulty = lg.difficulty, tiebreak = lg.tiebreak, week = lg.week, completed = lg.completed,
      weeks = lg.weeks, players = lg.players }
  end
  return { version = self.version, season = self.season, halfSecs = self.halfSecs, difficulty = self.difficulty,
    club = strip(self.club), ai = ai, divisionIds = self.divisionIds, history = self.history,
    honours = self.honours, leagues = leagues }
end

-- Validates the shape; returns nil for anything unusable (caller keeps the old save / starts fresh).
function Career.fromTable(t)
  if type(t) ~= "table" or type(t.club) ~= "table" or type(t.ai) ~= "table" or type(t.leagues) ~= "table"
    or type(t.divisionIds) ~= "table" then return nil end
  if type(t.club.players) ~= "table" or #t.club.players < 16 then return nil end
  local self = setmetatable({
    version = t.version or 1, season = tonumber(t.season) or 1, halfSecs = t.halfSecs or Cfg.HALF_SECS,
    difficulty = t.difficulty or Cfg.DIFFICULTY, club = t.club, ai = t.ai, divisionIds = t.divisionIds,
    history = t.history or {}, honours = t.honours or {},
  }, Career)
  local teams = self:allTeams()
  self.leagues = {}
  for d = 1, 2 do
    local lg = League.deserialize(t.leagues[d], teams)
    if not lg then return nil end
    self.leagues[d] = lg
  end
  if not self:userDivision() then return nil end
  return self
end

function Career:save(fs) return Save.write(Career.FILE, Save.serialize(self:toTable()), fs) end
function Career.load(fs) return Career.fromTable(Save.read(Career.FILE, fs)) end
function Career.hasSave(fs) return Save.exists(Career.FILE, fs) end

return Career
