-- Pure-Lua 8-Team Double Round-Robin League Engine (La Liga-style H2H tie-breakers,
-- player goal & assist leaderboards, AI simulation & save/load persistence).
local League = {}
League.__index = League

local SAVE_FILE = "league_save.lua"

local function strength(t) return (t.rating.spd or 3) + (t.rating.sht or 3) + (t.rating.def or 3) end

local function poisson(l)
  local L, k, p = math.exp(-l), 0, 1
  repeat k = k + 1; p = p * math.random() until p <= L
  return k - 1
end

-- Pure-Lua serializer for safe save/load persistence (works headlessly & in LÖVE)
local function serializeVal(v)
  local tv = type(v)
  if tv == "number" or tv == "boolean" then return tostring(v)
  elseif tv == "string" then return string.format("%q", v)
  elseif tv == "table" then
    local parts = {}
    local isArr = (#v > 0)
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

-- Balanced 8-team Double Round-Robin schedule (Berger / Circle Method):
-- 14 matchweeks, 4 matches/week, 56 total matches, 7 Home + 7 Away per team, zero duplicates.
local function buildSchedule(teamIds)
  local n = #teamIds -- 8
  local rot = {}
  for i = 1, n do rot[i] = teamIds[i] end
  local weeks = {}
  -- First half: 7 matchweeks
  for w = 1, n - 1 do
    local wk = {}
    for i = 1, n / 2 do
      local a, b = rot[i], rot[n + 1 - i]
      -- Alternate home/away cleanly for balanced home/away cadence
      local swap = (i == 1 and w % 2 == 0) or (i > 1 and (w + i) % 2 == 1)
      local h, aw = swap and b or a, swap and a or b
      wk[#wk + 1] = { id = (w - 1) * (n / 2) + i, week = w, homeId = h, awayId = aw, played = false }
    end
    weeks[w] = wk
    -- Rotate slots 2..n clockwise (keep slot 1 fixed)
    local last = rot[n]
    for i = n, 3, -1 do rot[i] = rot[i - 1] end
    rot[2] = last
  end
  -- Second half: mirror weeks 1..7 with home & away swapped (weeks 8..14)
  for w = 1, n - 1 do
    local wk = {}
    for i, f in ipairs(weeks[w]) do
      local w2 = w + (n - 1)
      wk[#wk + 1] = { id = (w2 - 1) * (n / 2) + i, week = w2, homeId = f.awayId, awayId = f.homeId, played = false }
    end
    weeks[w + (n - 1)] = wk
  end
  return weeks
end

function League.new(teams, userTeam, opts)
  opts = opts or {}
  local targetSize = opts.size or #teams
  assert(targetSize >= 4 and targetSize % 2 == 0, "League size must be an even number >= 4")
  local chosen = teams
  if #teams > targetSize then
    local user = userTeam or teams[1]
    chosen = { user }
    local seen = { [user.id] = true }
    local rest = {}
    for _, t in ipairs(teams) do if not seen[t.id] then rest[#rest + 1] = t end end
    for i = #rest, 2, -1 do
      local j = math.random(i); rest[i], rest[j] = rest[j], rest[i]
    end
    for i = 1, targetSize - 1 do chosen[#chosen + 1] = rest[i] end
  end
  local byId, ids = {}, {}
  for i, t in ipairs(chosen) do
    byId[t.id] = t
    ids[i] = t.id
  end
  local self = setmetatable({
    name = opts.name or "WORLD PREMIER LEAGUE",
    teams = chosen,
    byId = byId,
    teamIds = ids,
    userId = userTeam and userTeam.id or ids[1],
    halfSecs = opts.halfSecs or 120,
    difficulty = opts.difficulty or "normal",
    playMode = (opts.playMode == "manager") and "manager" or "player",
    tiebreak = opts.tiebreak,   -- nil = head-to-head right after points; "goals" = GD, GF, then H2H
    week = 1,
    completed = false,
    weeks = buildSchedule(ids),
    players = {}, -- key "teamId:playerName" -> { name, teamId, teamShort, goals, assists, mp }
  }, League)
  return self
end

function League:userTeam() return self.byId[self.userId] end

function League:weekFixtures(w) return self.weeks[w or self.week] or {} end

function League:userFixture(w)
  for _, f in ipairs(self:weekFixtures(w or self.week)) do
    if f.homeId == self.userId or f.awayId == self.userId then return f end
  end
end

function League:ensurePlayer(teamId, name)
  local key = tostring(teamId) .. ":" .. tostring(name)
  local rec = self.players[key]
  if not rec then
    local t = self.byId[teamId]
    rec = { name = name, teamId = teamId, teamShort = t and t.short or "?", goals = 0, assists = 0, mp = 0 }
    self.players[key] = rec
  end
  return rec
end

-- Pick a realistic scorer or assister from a team's XI weighted by attacking/passing ratings
local function pickWeightedPlayer(team, forAssist, excludeName)
  local sq = team.squad or {}
  local cands, total = {}, 0
  for slot = 2, math.min(11, #sq) do
    local pl = sq[slot]
    if pl and pl.name ~= excludeName then
      local w = forAssist and ((pl.pas or 68) - 45 + (slot >= 6 and 25 or 5))
        or ((pl.sht or 68) - 45 + (slot >= 9 and 45 or (slot >= 6 and 18 or 2)))
      w = math.max(2, w)
      total = total + w
      cands[#cands + 1] = { pl = pl, w = w }
    end
  end
  if total <= 0 then return sq[10] or { name = team.short .. " #10" } end
  local r, acc = math.random() * total, 0
  for _, c in ipairs(cands) do
    acc = acc + c.w
    if r <= acc then return c.pl end
  end
  return cands[#cands].pl
end

-- Record a completed match result (from played match OR AI simulation); prevents duplicates!
function League:recordFixture(f, hg, ag, goalLog, fairPlayH, fairPlayA)
  if not f or f.played then return false end
  f.played = true
  f.hg, f.ag = hg, ag
  f.fairPlayH = fairPlayH or 0
  f.fairPlayA = fairPlayA or 0
  f.goalLog = goalLog or {}

  -- Increment matches played (mp) for starting XI of both teams
  for _, tid in ipairs({ f.homeId, f.awayId }) do
    local t = self.byId[tid]
    if t and t.squad then
      for slot = 1, math.min(11, #t.squad) do
        local rec = self:ensurePlayer(tid, t.squad[slot].name)
        rec.mp = rec.mp + 1
      end
    end
  end

  -- Attribute goals (excluding own goals!) & assists
  for _, g in ipairs(f.goalLog) do
    if not g.ownGoal and g.scorerName and g.scorerTeamId then
      local sr = self:ensurePlayer(g.scorerTeamId, g.scorerName)
      sr.goals = sr.goals + 1
    end
    if not g.ownGoal and g.assistName and g.assistTeamId and g.assistName ~= g.scorerName then
      local ar = self:ensurePlayer(g.assistTeamId, g.assistName)
      ar.assists = ar.assists + 1
    end
  end

  -- Advance matchweek if all 4 fixtures of current week are played
  local allDone = true
  for _, wf in ipairs(self:weekFixtures(self.week)) do
    if not wf.played then allDone = false; break end
  end
  if allDone then
    if self.week < #self.weeks then self.week = self.week + 1
    else self.completed = true end
  end
  return true
end

-- Simulate a single AI-vs-AI league fixture using team strengths + realistic goal/assist attribution
function League:simFixture(f)
  if not f or f.played then return end
  local h, a = self.byId[f.homeId], self.byId[f.awayId]
  local d = strength(h) - strength(a) + 0.45 -- subtle home advantage
  local hg = poisson(math.max(0.30, 1.32 + 0.16 * d))
  local ag = poisson(math.max(0.25, 1.12 - 0.16 * d))
  local glog = {}
  local function genGoals(team, count, side)
    for _ = 1, count do
      local sc = pickWeightedPlayer(team, false)
      local as = (math.random() < 0.72) and pickWeightedPlayer(team, true, sc.name) or nil
      glog[#glog + 1] = {
        team = side,
        scorerName = sc.name, scorerTeamId = team.id,
        assistName = as and as.name or nil, assistTeamId = as and team.id or nil,
        ownGoal = false, minute = math.random(1, 90),
      }
    end
  end
  genGoals(h, hg, 1)
  genGoals(a, ag, 2)
  local fpH = math.random(0, 3)
  local fpA = math.random(0, 3)
  self:recordFixture(f, hg, ag, glog, fpH, fpA)
end

-- Simulate all remaining unplayed AI fixtures in the current matchweek
function League:simRemainingInWeek(w)
  local wk = self:weekFixtures(w or self.week)
  for _, f in ipairs(wk) do
    if not f.played then self:simFixture(f) end
  end
end

-- Compute La Liga Head-to-Head mini-table ONLY for completed matches between `tiedIds`
local function computeH2H(self, tiedSet)
  local h2h = {}
  for id in pairs(tiedSet) do h2h[id] = { pts = 0, gf = 0, ga = 0, gd = 0, mp = 0 } end
  local anyMatch = false
  for _, wk in ipairs(self.weeks) do
    for _, f in ipairs(wk) do
      if f.played and tiedSet[f.homeId] and tiedSet[f.awayId] then
        anyMatch = true
        local rh, ra = h2h[f.homeId], h2h[f.awayId]
        rh.mp, ra.mp = rh.mp + 1, ra.mp + 1
        rh.gf, rh.ga = rh.gf + f.hg, rh.ga + f.ag
        ra.gf, ra.ga = ra.gf + f.ag, ra.ga + f.hg
        if f.hg > f.ag then rh.pts = rh.pts + 3
        elseif f.ag > f.hg then ra.pts = ra.pts + 3
        else rh.pts, ra.pts = rh.pts + 1, ra.pts + 1 end
      end
    end
  end
  for _, r in pairs(h2h) do r.gd = r.gf - r.ga end
  return h2h, anyMatch
end

-- La Liga Standings:
-- 1. Points  2. H2H Points (mini-table among tied teams)  3. H2H GD  4. Overall GD  5. Overall GF  6. Fair Play  7. team.id
-- tiebreak = "goals" (Club Career): 1. Points 2. GD 3. GF 4. H2H points 5. H2H GD 6. Fair Play 7. team.id
function League:standings()
  local rows = {}
  local map = {}
  for _, id in ipairs(self.teamIds) do
    local r = { team = self.byId[id], id = id, mp = 0, w = 0, d = 0, l = 0, gf = 0, ga = 0, gd = 0, pts = 0, fairPlay = 0 }
    rows[#rows + 1] = r
    map[id] = r
  end
  for _, wk in ipairs(self.weeks) do
    for _, f in ipairs(wk) do
      if f.played then
        local rh, ra = map[f.homeId], map[f.awayId]
        rh.mp, ra.mp = rh.mp + 1, ra.mp + 1
        rh.gf, rh.ga = rh.gf + f.hg, rh.ga + f.ag
        ra.gf, ra.ga = ra.gf + f.ag, ra.ga + f.hg
        rh.fairPlay = rh.fairPlay + (f.fairPlayH or 0)
        ra.fairPlay = ra.fairPlay + (f.fairPlayA or 0)
        if f.hg > f.ag then rh.w, ra.l, rh.pts = rh.w + 1, ra.l + 1, rh.pts + 3
        elseif f.ag > f.hg then ra.w, rh.l, ra.pts = ra.w + 1, rh.l + 1, ra.pts + 3
        else rh.d, ra.d, rh.pts, ra.pts = rh.d + 1, ra.d + 1, rh.pts + 1, ra.pts + 1 end
      end
    end
  end
  for _, r in ipairs(rows) do r.gd = r.gf - r.ga end

  -- First group by overall points
  table.sort(rows, function(a, b) return a.pts > b.pts end)

  -- Resolve every tied-points group with exact La Liga Head-to-Head mini-table!
  local i = 1
  while i <= #rows do
    local j = i
    while j < #rows and rows[j + 1].pts == rows[i].pts do j = j + 1 end
    if j > i then
      local tiedSet, sub = {}, {}
      for k = i, j do tiedSet[rows[k].id] = true; sub[#sub + 1] = rows[k] end
      local h2h, hasH2H = computeH2H(self, tiedSet)
      local goalsFirst = self.tiebreak == "goals"
      table.sort(sub, function(a, b)
        if goalsFirst then
          if a.gd ~= b.gd then return a.gd > b.gd end
          if a.gf ~= b.gf then return a.gf > b.gf end
        end
        if hasH2H then
          local ha, hb = h2h[a.id], h2h[b.id]
          if ha.pts ~= hb.pts then return ha.pts > hb.pts end
          if ha.gd ~= hb.gd then return ha.gd > hb.gd end
        end
        if a.gd ~= b.gd then return a.gd > b.gd end
        if a.gf ~= b.gf then return a.gf > b.gf end
        if a.fairPlay ~= b.fairPlay then return a.fairPlay < b.fairPlay end
        return a.id < b.id
      end)
      for k = 1, #sub do rows[i + k - 1] = sub[k] end
    end
    i = j + 1
  end

  for idx, r in ipairs(rows) do r.pos = idx end
  return rows
end

function League:topScorers(limit)
  local list = {}
  for _, rec in pairs(self.players) do
    if rec.goals > 0 then list[#list + 1] = rec end
  end
  table.sort(list, function(a, b)
    if a.goals ~= b.goals then return a.goals > b.goals end
    if a.assists ~= b.assists then return a.assists > b.assists end
    if a.mp ~= b.mp then return a.mp < b.mp end
    return a.name < b.name
  end)
  if limit and #list > limit then
    local out = {}; for i = 1, limit do out[i] = list[i] end; return out
  end
  return list
end

function League:topAssists(limit)
  local list = {}
  for _, rec in pairs(self.players) do
    if rec.assists > 0 then list[#list + 1] = rec end
  end
  table.sort(list, function(a, b)
    if a.assists ~= b.assists then return a.assists > b.assists end
    if a.goals ~= b.goals then return a.goals > b.goals end
    if a.mp ~= b.mp then return a.mp < b.mp end
    return a.name < b.name
  end)
  if limit and #list > limit then
    local out = {}; for i = 1, limit do out[i] = list[i] end; return out
  end
  return list
end

function League:summary()
  local tbl = self:standings()
  local scorers = self:topScorers(1)
  local assisters = self:topAssists(1)
  local totalGoals, totalMatches, bestAtk, bestDef = 0, 0, tbl[1], tbl[1]
  for _, r in ipairs(tbl) do
    totalGoals = totalGoals + r.gf
    if r.gf > bestAtk.gf then bestAtk = r end
    if r.ga < bestDef.ga then bestDef = r end
  end
  for _, wk in ipairs(self.weeks) do
    for _, f in ipairs(wk) do if f.played then totalMatches = totalMatches + 1 end end
  end
  return {
    champion = tbl[1] and tbl[1].team or nil,
    standings = tbl,
    topScorer = scorers[1],
    topAssist = assisters[1],
    topAssister = assisters[1],
    bestAttack = bestAtk,
    bestDefense = bestDef,
    totalGoals = totalGoals,
    totalMatches = totalMatches,
  }
end

function League:serialize()
  local data = {
    name = self.name,
    teamIds = self.teamIds,
    userId = self.userId,
    halfSecs = self.halfSecs,
    difficulty = self.difficulty,
    playMode = self.playMode or "player",
    tiebreak = self.tiebreak,
    week = self.week,
    completed = self.completed,
    weeks = self.weeks,
    players = self.players,
  }
  return "return " .. serializeVal(data) .. "\n"
end

function League.deserialize(data, allTeams)
  if type(data) == "string" then
    local loader = loadstring or load
    local fn = loader and loader(data)
    if not fn then return nil end
    local ok, tbl = pcall(fn)
    if not ok then return nil end
    data = tbl
  end
  if type(data) ~= "table" or not data.teamIds then return nil end
  local byId, teams = {}, {}
  for _, t in ipairs(allTeams) do byId[t.id] = t end
  for _, id in ipairs(data.teamIds) do
    if not byId[id] then return nil end
    teams[#teams + 1] = byId[id]
  end
  return setmetatable({
    name = data.name or "WORLD PREMIER LEAGUE",
    teams = teams,
    byId = byId,
    teamIds = data.teamIds,
    userId = data.userId or data.teamIds[1],
    halfSecs = data.halfSecs or 120,
    difficulty = data.difficulty or "normal",
    playMode = (data.playMode == "manager") and "manager" or "player",
    tiebreak = data.tiebreak,
    week = data.week or 1,
    completed = data.completed or false,
    weeks = data.weeks or {},
    players = data.players or {},
  }, League)
end

function League:save()
  if not (love and love.filesystem and love.filesystem.write) then return false end
  return pcall(love.filesystem.write, SAVE_FILE, self:serialize())
end

function League.load(allTeams)
  if not (love and love.filesystem and love.filesystem.getInfo and love.filesystem.getInfo(SAVE_FILE)) then return nil end
  local ok, chunk = pcall(love.filesystem.load, SAVE_FILE)
  if ok and chunk then
    local ok2, data = pcall(chunk)
    if ok2 and type(data) == "table" then return League.deserialize(data, allTeams) end
  end
  return nil
end

function League.hasSave()
  return love and love.filesystem and love.filesystem.getInfo and love.filesystem.getInfo(SAVE_FILE) ~= nil
end

return League
