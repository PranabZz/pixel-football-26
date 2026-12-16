-- game/worldcup.lua — Pure-Lua International World Cup Engine (32-team & 48-team formats).
-- Supports Group Stage -> R32 (48-team) -> R16 -> QF -> SF -> 3rd Place -> Final,
-- real Match.new AI-vs-AI simulation for non-user fixtures, Golden Boot & Top Assists, and persistence.
local Match = require("src.gameplay.match.match")

local WC = {}
WC.__index = WC

local SAVE_FILE = "worldcup_save.lua"
local GROUP_LETTERS = { "A","B","C","D","E","F","G","H","I","J","K","L" }

local function serializeVal(v)
  local tv = type(v)
  if tv == "number" or tv == "boolean" then return tostring(v)
  elseif tv == "string" then return string.format("%q", v)
  elseif tv == "table" then
    local parts = {}
    if #v > 0 then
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

local function teamStrength(t)
  return (t.rating and ((t.rating.spd or 3) + (t.rating.sht or 3) + (t.rating.def or 3)) or 9)
end

-- Build 8 groups (32 teams) or 12 groups (48 teams) using 4-pot seeding for balanced groups
local function buildGroups(selectedTeams)
  local n = #selectedTeams
  local numGroups = math.floor(n / 4)
  -- Sort by strength descending to form 4 balanced seeding pots
  local sorted = {}
  for i, t in ipairs(selectedTeams) do sorted[i] = t end
  table.sort(sorted, function(a, b)
    local sa, sb = teamStrength(a), teamStrength(b)
    if sa ~= sb then return sa > sb end
    return a.id < b.id
  end)

  local groups = {}
  for g = 1, numGroups do
    groups[g] = { name = "GROUP " .. GROUP_LETTERS[g], teamIds = {}, matches = {} }
  end
  -- Snake-draft pots 1..4 across groups for fair global distribution
  for pot = 0, 3 do
    local slice = {}
    for i = 1, numGroups do slice[i] = sorted[pot * numGroups + i] end
    -- Shuffle within each pot
    for i = #slice, 2, -1 do
      local j = math.random(i)
      slice[i], slice[j] = slice[j], slice[i]
    end
    for g = 1, numGroups do
      groups[g].teamIds[pot + 1] = slice[g].id
    end
  end
  -- Generate 3 matchdays (6 fixtures) per group
  for g = 1, numGroups do
    local ids = groups[g].teamIds
    local pairs = {
      { 1, ids[1], ids[2] }, { 1, ids[3], ids[4] },
      { 2, ids[1], ids[3] }, { 2, ids[2], ids[4] },
      { 3, ids[1], ids[4] }, { 3, ids[2], ids[3] },
    }
    for idx, p in ipairs(pairs) do
      groups[g].matches[idx] = {
        id = g * 10 + idx, groupIdx = g, day = p[1],
        homeId = p[2], awayId = p[3], played = false,
      }
    end
  end
  return groups
end

function WC.new(allNations, userNation, opts)
  opts = opts or {}
  local size = (opts.size == 48) and 48 or 32
  local byId = {}
  for _, t in ipairs(allNations) do byId[t.id] = t end
  local user = userNation or allNations[1]

  -- Pick `size` unique nations (always including the user's nation!)
  local pool = { user }
  local seen = { [user.id] = true }
  local rest = {}
  for _, t in ipairs(allNations) do
    if not seen[t.id] then rest[#rest + 1] = t end
  end
  for i = #rest, 2, -1 do
    local j = math.random(i); rest[i], rest[j] = rest[j], rest[i]
  end
  for i = 1, math.min(#rest, size - 1) do
    pool[#pool + 1] = rest[i]
    seen[rest[i].id] = true
  end

  local self = setmetatable({
    title = opts.title or "WORLD CHAMPIONSHIP 26",
    size = #pool,
    byId = byId,
    teamIds = {},
    userId = user.id,
    halfSecs = opts.halfSecs or 120,
    difficulty = opts.difficulty or "normal",
    stage = "groups", -- "groups" | "knockout" | "over"
    groupDay = 1,     -- 1..3
    groups = buildGroups(pool),
    koRound = 0,
    koRounds = {},    -- array of { name, matches = { { homeId, awayId, played, hg, ag, winnerId, pens } } }
    thirdPlace = nil, -- { homeId, awayId, played, hg, ag, winnerId, pens }
    championId = nil,
    runnerUpId = nil,
    thirdId = nil,
    players = {},     -- "teamId:name" -> { name, teamId, teamShort, goals, assists, mp }
  }, WC)
  for i, t in ipairs(pool) do self.teamIds[i] = t.id end
  return self
end

function WC:userTeam() return self.byId[self.userId] end

-- Power-ups unlock once the user's nation has scored MORE than this many goals in this tournament.
-- Counted from the saved fixtures (regular + extra time, never shoot-out kicks), so a result that is
-- loaded or replayed twice can't count twice: recordMatch refuses an already-played fixture.
WC.POWER_GOALS = 10
function WC:userGoals()
  local n, uid = 0, self.userId
  local function add(f)
    if f and f.played then
      if f.homeId == uid then n = n + (f.hg or 0) elseif f.awayId == uid then n = n + (f.ag or 0) end
    end
  end
  for _, g in ipairs(self.groups or {}) do for _, f in ipairs(g.matches or {}) do add(f) end end
  for _, rd in ipairs(self.koRounds or {}) do for _, f in ipairs(rd.matches or {}) do add(f) end end
  add(self.thirdPlace)
  return n
end
function WC:powersUnlocked() return self:userGoals() > WC.POWER_GOALS end

-- User's played record this cup (groups + knockouts): { p, w, d, l, gf, ga }. Penalty shoot-outs count as draws.
function WC:userRecord()
  local r, uid = { p = 0, w = 0, d = 0, l = 0, gf = 0, ga = 0 }, self.userId
  local function add(f)
    if not f or not f.played or (f.homeId ~= uid and f.awayId ~= uid) then return end
    local gf, ga = f.hg or 0, f.ag or 0
    if f.awayId == uid then gf, ga = ga, gf end
    r.p, r.gf, r.ga = r.p + 1, r.gf + gf, r.ga + ga
    if gf > ga then r.w = r.w + 1 elseif gf < ga then r.l = r.l + 1 else r.d = r.d + 1 end
  end
  for _, g in ipairs(self.groups or {}) do for _, f in ipairs(g.matches or {}) do add(f) end end
  for _, rd in ipairs(self.koRounds or {}) do for _, f in ipairs(rd.matches or {}) do add(f) end end
  add(self.thirdPlace)
  return r
end

function WC:ensurePlayer(teamId, name)
  local key = tostring(teamId) .. ":" .. tostring(name)
  local rec = self.players[key]
  if not rec then
    local t = self.byId[teamId]
    rec = { name = name, teamId = teamId, teamShort = t and t.short or "?", goals = 0, assists = 0, mp = 0 }
    self.players[key] = rec
  end
  return rec
end

-- Real Match.new football simulation for AI-vs-AI World Cup fixtures (never random score rolls!)
function WC:simFixtureReal(f, isKnockout)
  if not f or f.played then return end
  local a, b = self.byId[f.homeId], self.byId[f.awayId]
  local m = Match.new(a, b, {
    humans = 0, half = 10, knockout = isKnockout, fastSim = true,
    drawRule = isKnockout and "et_pens" or "draw",
    difficulty = self.difficulty,
  })
  for _ = 1, 2400 do
    m:update(1 / 25, {})
    if m.phase == "over" then break end
  end
  local hg, ag = m.score[1], m.score[2]
  local winnerId, pens = nil, false
  if hg > ag then winnerId = f.homeId
  elseif ag > hg then winnerId = f.awayId
  elseif isKnockout then
    pens = true
    if m.shootout and m.shootout.winner then
      winnerId = (m.shootout.winner == 1) and f.homeId or f.awayId
    else
      winnerId = (math.random() < 0.5) and f.homeId or f.awayId
    end
  end
  self:recordMatch(f, hg, ag, m.goalLog, winnerId, pens)
end

function WC:recordMatch(f, hg, ag, goalLog, winnerId, pens, fpH, fpA)
  if not f or f.played then return false end
  f.played = true
  f.hg, f.ag = hg, ag
  f.fpH, f.fpA = fpH or 0, fpA or 0
  -- Strictly enforce World Cup Group Stage draw rules: NO fake penalty winner on a group-stage draw!
  local isGroupMatch = (self.stage == "groups") or (f.day ~= nil)
  if isGroupMatch and hg == ag then
    f.winnerId = nil
    f.pens = false
  else
    f.winnerId = winnerId or (hg > ag and f.homeId or (ag > hg and f.awayId or nil))
    f.pens = (hg == ag) and (pens or false) or false
  end

  for _, tid in ipairs({ f.homeId, f.awayId }) do
    local t = self.byId[tid]
    if t and t.squad then
      for slot = 1, math.min(11, #t.squad) do
        local rec = self:ensurePlayer(tid, t.squad[slot].name)
        rec.mp = rec.mp + 1
      end
    end
  end
  for _, g in ipairs(goalLog or {}) do
    if not g.ownGoal and g.scorerName and g.scorerTeamId then
      self:ensurePlayer(g.scorerTeamId, g.scorerName).goals = self:ensurePlayer(g.scorerTeamId, g.scorerName).goals + 1
    end
    if not g.ownGoal and g.assistName and g.assistTeamId and g.assistName ~= g.scorerName then
      self:ensurePlayer(g.assistTeamId, g.assistName).assists = self:ensurePlayer(g.assistTeamId, g.assistName).assists + 1
    end
  end
  return true
end

-- Compute Head-to-Head mini-table among a subset of tied group teams
local function computeGroupH2H(groupMatches, tiedSet)
  local h2h = {}
  for id in pairs(tiedSet) do h2h[id] = { pts = 0, gf = 0, ga = 0, gd = 0 } end
  for _, f in ipairs(groupMatches) do
    if f.played and tiedSet[f.homeId] and tiedSet[f.awayId] then
      local rh, ra = h2h[f.homeId], h2h[f.awayId]
      rh.gf, rh.ga = rh.gf + f.hg, rh.ga + f.ag
      ra.gf, ra.ga = ra.gf + f.ag, ra.ga + f.hg
      if f.hg > f.ag then rh.pts = rh.pts + 3
      elseif f.ag > f.hg then ra.pts = ra.pts + 3
      else rh.pts, ra.pts = rh.pts + 1, ra.pts + 1 end
    end
  end
  for _, r in pairs(h2h) do r.gd = r.gf - r.ga end
  return h2h
end

-- FIFA World Cup Group Standings & Tie-Breaking:
-- 1. Points  2. Overall GD  3. Overall GF  4. H2H Points  5. H2H GD  6. H2H GF  7. Fair Play (fewer cards)  8. Deterministic ID
function WC:groupStandings(gIdx)
  local g = self.groups[gIdx]
  if not g then return {} end
  local rows, map = {}, {}
  for _, id in ipairs(g.teamIds) do
    local r = { team = self.byId[id], id = id, mp = 0, w = 0, d = 0, l = 0, gf = 0, ga = 0, gd = 0, pts = 0, fp = 0 }
    rows[#rows + 1] = r; map[id] = r
  end
  for _, f in ipairs(g.matches) do
    if f.played then
      local rh, ra = map[f.homeId], map[f.awayId]
      rh.mp, ra.mp = rh.mp + 1, ra.mp + 1
      rh.gf, rh.ga = rh.gf + f.hg, rh.ga + f.ag
      ra.gf, ra.ga = ra.gf + f.ag, ra.ga + f.hg
      rh.fp, ra.fp = rh.fp + (f.fpH or 0), ra.fp + (f.fpA or 0)
      if f.hg > f.ag then rh.w, rh.pts, ra.l = rh.w + 1, rh.pts + 3, ra.l + 1
      elseif f.ag > f.hg then ra.w, ra.pts, rh.l = ra.w + 1, ra.pts + 3, rh.l + 1
      else rh.d, ra.d, rh.pts, ra.pts = rh.d + 1, ra.d + 1, rh.pts + 1, ra.pts + 1 end
    end
  end
  for _, r in ipairs(rows) do r.gd = r.gf - r.ga end
  -- Primary sort: Points -> Overall GD -> Overall GF
  table.sort(rows, function(a, b)
    if a.pts ~= b.pts then return a.pts > b.pts end
    if a.gd ~= b.gd then return a.gd > b.gd end
    if a.gf ~= b.gf then return a.gf > b.gf end
    return a.id < b.id
  end)
  -- Resolve tied blocks (identical pts, gd, gf) via H2H mini-table -> Fair Play -> ID
  local i = 1
  while i <= #rows do
    local j = i
    while j < #rows and rows[j + 1].pts == rows[i].pts and rows[j + 1].gd == rows[i].gd and rows[j + 1].gf == rows[i].gf do
      j = j + 1
    end
    if j > i then
      local tiedSet, sub = {}, {}
      for k = i, j do tiedSet[rows[k].id] = true; sub[#sub + 1] = rows[k] end
      local h2h = computeGroupH2H(g.matches, tiedSet)
      table.sort(sub, function(a, b)
        local ha, hb = h2h[a.id], h2h[b.id]
        if ha.pts ~= hb.pts then return ha.pts > hb.pts end
        if ha.gd ~= hb.gd then return ha.gd > hb.gd end
        if ha.gf ~= hb.gf then return ha.gf > hb.gf end
        if a.fp ~= b.fp then return a.fp < b.fp end
        return a.id < b.id
      end)
      for k = 1, #sub do rows[i + k - 1] = sub[k] end
    end
    i = j + 1
  end
  return rows
end

function WC:userGroupIdx()
  for gIdx, g in ipairs(self.groups) do
    for _, id in ipairs(g.teamIds) do if id == self.userId then return gIdx end end
  end
  return 1
end

function WC:userMatch()
  if self.stage == "groups" then
    local g = self.groups[self:userGroupIdx()]
    if not g then return nil end
    for _, f in ipairs(g.matches) do
      if f.day == self.groupDay and not f.played and (f.homeId == self.userId or f.awayId == self.userId) then
        return f, false
      end
    end
  elseif self.stage == "knockout" then
    local rd = self.koRounds[self.koRound]
    if rd then
      for _, f in ipairs(rd.matches) do
        if not f.played and (f.homeId == self.userId or f.awayId == self.userId) then return f, true end
      end
    end
    if self.thirdPlace and not self.thirdPlace.played and (self.thirdPlace.homeId == self.userId or self.thirdPlace.awayId == self.userId) then
      return self.thirdPlace, true
    end
  end
  return nil, false
end

local function koRoundName(numMatches)
  if numMatches == 16 then return "ROUND OF 32"
  elseif numMatches == 8 then return "ROUND OF 16"
  elseif numMatches == 4 then return "QUARTER-FINALS"
  elseif numMatches == 2 then return "SEMI-FINALS"
  else return "FINAL" end
end

function WC:startKnockout()
  local winners, runners, thirds = {}, {}, {}
  for g = 1, #self.groups do
    local st = self:groupStandings(g)
    winners[g] = st[1].id
    runners[g] = st[2].id
    thirds[g]  = st[3]
  end
  local qualifiers = {}
  if #self.groups == 8 then
    -- 32-team: A1 vs B2, C1 vs D2, E1 vs F2, G1 vs H2, B1 vs A2, D1 vs C2, F1 vs E2, H1 vs G2
    for i = 1, 8, 2 do
      qualifiers[#qualifiers + 1] = { homeId = winners[i], awayId = runners[i + 1], played = false }
    end
    for i = 1, 8, 2 do
      qualifiers[#qualifiers + 1] = { homeId = winners[i + 1], awayId = runners[i], played = false }
    end
  else
    -- 48-team: 12 winners + 12 runners-up + 8 best 3rd-place teams = 32 teams (16 matches in R32)
    table.sort(thirds, function(a, b)
      if a.pts ~= b.pts then return a.pts > b.pts end
      if a.gd ~= b.gd then return a.gd > b.gd end
      if a.gf ~= b.gf then return a.gf > b.gf end
      return a.id < b.id
    end)
    local seeds = {}
    for i = 1, 12 do seeds[#seeds + 1] = winners[i] end
    for i = 1, 12 do seeds[#seeds + 1] = runners[i] end
    for i = 1, 8  do seeds[#seeds + 1] = thirds[i].id end
    for i = 1, 16 do
      qualifiers[i] = { homeId = seeds[i], awayId = seeds[33 - i], played = false }
    end
  end
  self.stage = "knockout"
  self.koRound = 1
  self.koRounds = { { name = koRoundName(#qualifiers), matches = qualifiers } }
end

-- Non-blocking incremental simulation queue for UI/mobile (simulates 1 AI match per frame -> ZERO ANR freeze!)
function WC:prepareSimQueue()
  local q = {}
  if self.stage == "groups" then
    for _, g in ipairs(self.groups) do
      for _, f in ipairs(g.matches) do
        if f.day == self.groupDay and not f.played then
          q[#q + 1] = { f = f, ko = false }
        end
      end
    end
  elseif self.stage == "knockout" then
    local rd = self.koRounds[self.koRound]
    if rd then
      for _, f in ipairs(rd.matches) do
        if not f.played then q[#q + 1] = { f = f, ko = true } end
      end
      if #rd.matches == 1 and self.thirdPlace and not self.thirdPlace.played then
        q[#q + 1] = { f = self.thirdPlace, ko = true }
      end
    end
  end
  self._simQueue = q
  self._simTotal = #q
  self._simDone = 0
  if #q == 0 then
    self:finalizeAdvance()
    return false
  end
  return true
end

function WC:simPending()
  return self._simQueue ~= nil and #self._simQueue > 0
end

function WC:simProgress()
  return self._simDone or 0, self._simTotal or 0
end

function WC:finalizeAdvance()
  if self.stage == "groups" then
    if self.groupDay < 3 then
      self.groupDay = self.groupDay + 1
    else
      self:startKnockout()
    end
  elseif self.stage == "knockout" then
    local rd = self.koRounds[self.koRound]
    if not rd then return end
    if #rd.matches == 1 then
      local fin = rd.matches[1]
      self.championId = fin.winnerId
      self.runnerUpId = (fin.winnerId == fin.homeId) and fin.awayId or fin.homeId
      self.thirdId = self.thirdPlace and self.thirdPlace.winnerId or nil
      self.stage = "over"
    else
      local nextMatches = {}
      for i = 1, #rd.matches, 2 do
        nextMatches[#nextMatches + 1] = {
          homeId = rd.matches[i].winnerId,
          awayId = rd.matches[i + 1].winnerId,
          played = false,
        }
      end
      if #rd.matches == 2 then
        local sf1, sf2 = rd.matches[1], rd.matches[2]
        local l1 = (sf1.winnerId == sf1.homeId) and sf1.awayId or sf1.homeId
        local l2 = (sf2.winnerId == sf2.homeId) and sf2.awayId or sf2.homeId
        self.thirdPlace = { homeId = l1, awayId = l2, played = false }
      end
      self.koRound = self.koRound + 1
      self.koRounds[self.koRound] = { name = koRoundName(#nextMatches), matches = nextMatches }
    end
  end
  self._simQueue = nil
end

function WC:stepSimQueue(maxPerStep)
  if not self._simQueue then return false end
  local n = maxPerStep or 1
  for _ = 1, n do
    local item = table.remove(self._simQueue, 1)
    if not item then break end
    self:simFixtureReal(item.f, item.ko)
    self._simDone = (self._simDone or 0) + 1
  end
  if #self._simQueue == 0 then
    self:finalizeAdvance()
    self:save()
    return false
  end
  return true
end

-- Synchronous helper for headless tests (uses fastSim, completes cleanly)
function WC:simAndAdvance()
  if self:prepareSimQueue() then
    while self:stepSimQueue(4) do end
  end
end

function WC:currentRoundName()
  if self.stage == "groups" then return "GROUP STAGE · DAY " .. self.groupDay
  elseif self.stage == "knockout" then
    local rd = self.koRounds[self.koRound]
    return rd and rd.name or "KNOCKOUT"
  end
  return "WORLD CHAMPIONS"
end

function WC:topScorers(limit)
  local list = {}
  for _, rec in pairs(self.players) do if rec.goals > 0 then list[#list + 1] = rec end end
  table.sort(list, function(a, b)
    if a.goals ~= b.goals then return a.goals > b.goals end
    if a.assists ~= b.assists then return a.assists > b.assists end
    return a.name < b.name
  end)
  if limit and #list > limit then local o = {}; for i = 1, limit do o[i] = list[i] end; return o end
  return list
end

function WC:topAssists(limit)
  local list = {}
  for _, rec in pairs(self.players) do if rec.assists > 0 then list[#list + 1] = rec end end
  table.sort(list, function(a, b)
    if a.assists ~= b.assists then return a.assists > b.assists end
    if a.goals ~= b.goals then return a.goals > b.goals end
    return a.name < b.name
  end)
  if limit and #list > limit then local o = {}; for i = 1, limit do o[i] = list[i] end; return o end
  return list
end

function WC:serialize()
  return "return " .. serializeVal({
    title = self.title, size = self.size, teamIds = self.teamIds, userId = self.userId,
    halfSecs = self.halfSecs, difficulty = self.difficulty, stage = self.stage,
    groupDay = self.groupDay, groups = self.groups, koRound = self.koRound,
    koRounds = self.koRounds, thirdPlace = self.thirdPlace,
    championId = self.championId, runnerUpId = self.runnerUpId, thirdId = self.thirdId,
    players = self.players,
  }) .. "\n"
end

function WC.deserialize(data, allNations)
  if type(data) == "string" then
    local loader = loadstring or load
    local fn = loader and loader(data)
    if not fn then return nil end
    local ok, tbl = pcall(fn)
    if not ok then return nil end
    data = tbl
  end
  if type(data) ~= "table" or not data.groups then return nil end
  local byId = {}
  for _, t in ipairs(allNations) do byId[t.id] = t end
  return setmetatable({
    title = data.title or "WORLD CHAMPIONSHIP 26",
    size = data.size or 32,
    byId = byId,
    teamIds = data.teamIds or {},
    userId = data.userId,
    halfSecs = data.halfSecs or 120,
    difficulty = data.difficulty or "normal",
    stage = data.stage or "groups",
    groupDay = data.groupDay or 1,
    groups = data.groups,
    koRound = data.koRound or 0,
    koRounds = data.koRounds or {},
    thirdPlace = data.thirdPlace,
    championId = data.championId,
    runnerUpId = data.runnerUpId,
    thirdId = data.thirdId,
    players = data.players or {},
  }, WC)
end

function WC:save()
  if not (love and love.filesystem and love.filesystem.write) then return false end
  return pcall(love.filesystem.write, SAVE_FILE, self:serialize())
end

function WC.load(allNations)
  if not (love and love.filesystem and love.filesystem.getInfo and love.filesystem.getInfo(SAVE_FILE)) then return nil end
  local ok, chunk = pcall(love.filesystem.load, SAVE_FILE)
  if ok and chunk then
    local ok2, data = pcall(chunk)
    if ok2 and type(data) == "table" then return WC.deserialize(data, allNations) end
  end
  return nil
end

function WC.hasSave()
  return love and love.filesystem and love.filesystem.getInfo and love.filesystem.getInfo(SAVE_FILE) ~= nil
end

return WC
