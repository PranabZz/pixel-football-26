-- Customizable Knockout Tournament (4-team or 8-team, custom name/duration/ET/difficulty & persistence).
local B = {}
B.__index = B
B.ROUND_NAMES_8 = { "QUARTER-FINALS", "SEMI-FINALS", "FINAL" }
B.ROUND_NAMES_4 = { "SEMI-FINALS", "FINAL" }
B.ROUND_NAMES   = B.ROUND_NAMES_8
B.PRESET_NAMES  = { "CHAMPIONS CUP", "CONTINENTAL SHIELD", "SUPER CUP", "GLOBAL TROPHY" }

local SAVE_FILE = "tournament_save.lua"

local function strength(t) return t.rating.spd + t.rating.sht + t.rating.def end
local function poisson(l)
  local L, k, p = math.exp(-l), 0, 1
  repeat k = k + 1; p = p * math.random() until p <= L
  return k - 1
end

local function serializeVal(v)
  local tv = type(v)
  if tv == "number" or tv == "boolean" then return tostring(v)
  elseif tv == "string" then return string.format("%q", v)
  elseif tv == "table" then
    local parts, isArr = {}, (#v > 0)
    if isArr then
      for i = 1, #v do parts[#parts + 1] = serializeVal(v[i]) end
    else
      for k, val in pairs(v) do
        local ks = (type(k) == "string" and k:match("^[%a_][%w_]*$")) and k or ("[" .. serializeVal(k) .. "]")
        parts[#parts + 1] = ks .. "=" .. serializeVal(val)
      end
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  return "nil"
end

-- Decide a drawn game on penalties (slightly favours the better side)
function B.penalties(a, b)
  return (math.random() < 0.5 + 0.03 * (strength(a) - strength(b))) and a or b
end

function B.simulate(a, b)
  local d = strength(a) - strength(b)
  local ga, gb = poisson(math.max(0.35, 1.4 + 0.18*d)), poisson(math.max(0.35, 1.4 - 0.18*d))
  local winner, pens = (ga > gb) and a or b, false
  if ga == gb then winner, pens = B.penalties(a, b), true end
  return { ga = ga, gb = gb, winner = winner, pens = pens }
end

function B.new(teams, user, opts)
  opts = opts or {}
  local teamCount = (opts.teamCount == 4) and 4 or 8
  local self = setmetatable({
    user = user,
    round = 1,
    teamCount = teamCount,
    title = opts.name or "CHAMPIONS CUP",
    halfSecs = opts.halfSecs or 120,
    extraTime = (opts.extraTime ~= false), -- true -> et_pens, false -> direct pens
    difficulty = opts.difficulty or "normal",
  }, B)

  -- Pick participating teams (always include user!)
  local pool = {}
  for _, t in ipairs(teams) do if t ~= user then pool[#pool + 1] = t end end
  for i = #pool, 2, -1 do local j = math.random(i); pool[i], pool[j] = pool[j], pool[i] end
  local list = { user }
  for i = 1, math.min(teamCount - 1, #pool) do list[#list + 1] = pool[i] end
  for i = #list, 2, -1 do local j = math.random(i); list[i], list[j] = list[j], list[i] end

  self.rounds = { {} }
  for i = 1, #list, 2 do
    self.rounds[1][#self.rounds[1] + 1] = { a = list[i], b = list[i + 1] }
  end
  return self
end

function B:matches() return self.rounds[self.round] end
function B:name()
  local names = (self.teamCount == 4) and B.ROUND_NAMES_4 or B.ROUND_NAMES_8
  return names[self.round] or "FINAL"
end
function B:drawRule() return self.extraTime and "et_pens" or "pens" end

function B:userMatch()
  for _, m in ipairs(self:matches()) do
    if not m.result and (m.a == self.user or m.b == self.user) then return m end
  end
end

function B:record(m, ga, gb, winner, pens)
  if m.result then return end -- prevent overwriting completed matches!
  m.result = { ga = ga, gb = gb, winner = winner, pens = pens }
end

function B:simOthers()
  for _, m in ipairs(self:matches()) do
    if not m.result then m.result = B.simulate(m.a, m.b) end
  end
end

function B:userAlive()
  for _, m in ipairs(self:matches()) do
    if (m.a == self.user or m.b == self.user) then return not m.result or m.result.winner == self.user end
  end
  return false
end

-- Returns champion if the final just finished, else builds the next round
function B:advance()
  local ms, winners = self:matches(), {}
  for _, m in ipairs(ms) do winners[#winners + 1] = m.result.winner end
  if #winners == 1 then return winners[1] end
  local nxt = {}
  for i = 1, #winners, 2 do nxt[#nxt + 1] = { a = winners[i], b = winners[i + 1] } end
  self.rounds[#self.rounds + 1] = nxt
  self.round = self.round + 1
end

function B:serialize()
  local rData = {}
  for ri, ms in ipairs(self.rounds) do
    local rm = {}
    for mi, m in ipairs(ms) do
      rm[mi] = {
        aId = m.a.id, bId = m.b.id,
        res = m.result and { ga = m.result.ga, gb = m.result.gb, winId = m.result.winner.id, pens = m.result.pens } or nil,
      }
    end
    rData[ri] = rm
  end
  local data = {
    title = self.title,
    teamCount = self.teamCount,
    halfSecs = self.halfSecs,
    extraTime = self.extraTime,
    difficulty = self.difficulty,
    userId = self.user.id,
    round = self.round,
    rounds = rData,
  }
  return "return " .. serializeVal(data) .. "\n"
end

function B.deserialize(data, allTeams)
  if type(data) == "string" then
    local loader = loadstring or load
    local fn = loader and loader(data)
    if not fn then return nil end
    local ok, tbl = pcall(fn)
    if not ok then return nil end
    data = tbl
  end
  if type(data) ~= "table" or not data.rounds then return nil end
  local byId = {}
  for _, t in ipairs(allTeams) do byId[t.id] = t end
  local user = byId[data.userId]
  if not user then return nil end
  local rounds = {}
  for ri, ms in ipairs(data.rounds) do
    local rm = {}
    for mi, m in ipairs(ms) do
      local a, b = byId[m.aId], byId[m.bId]
      if not a or not b then return nil end
      local res = m.res and { ga = m.res.ga, gb = m.res.gb, winner = byId[m.res.winId], pens = m.res.pens } or nil
      rm[mi] = { a = a, b = b, result = res }
    end
    rounds[ri] = rm
  end
  return setmetatable({
    user = user,
    round = data.round or 1,
    teamCount = data.teamCount or 8,
    title = data.title or "CHAMPIONS CUP",
    halfSecs = data.halfSecs or 120,
    extraTime = (data.extraTime ~= false),
    difficulty = data.difficulty or "normal",
    rounds = rounds,
  }, B)
end

function B:save()
  if not (love and love.filesystem and love.filesystem.write) then return false end
  return pcall(love.filesystem.write, SAVE_FILE, self:serialize())
end

function B.load(allTeams)
  if not (love and love.filesystem and love.filesystem.getInfo and love.filesystem.getInfo(SAVE_FILE)) then return nil end
  local ok, chunk = pcall(love.filesystem.load, SAVE_FILE)
  if ok and chunk then
    local ok2, data = pcall(chunk)
    if ok2 and type(data) == "table" then return B.deserialize(data, allTeams) end
  end
  return nil
end

function B.hasSave()
  return love and love.filesystem and love.filesystem.getInfo and love.filesystem.getInfo(SAVE_FILE) ~= nil
end

return B
