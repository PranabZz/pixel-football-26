-- strengths.lua — How the AI reads its own players. Turns attributes into 0..1 "suitability"
-- scores for actions (run in behind, attack a cross, shoot from range, take on a man, play
-- a through ball...) and records the reasons behind each decision for the AI debugger.
-- Pure Lua. Reads only p.attrs (already cached on the match player), never the database.
local Attr = require("src.gameplay.players.attributes.attributes")
local S = {}

local clamp = require("src.physics.interpolation.interpolation").clamp
-- 50 -> 0, 90 -> 1: "how far above an ordinary player is he at this?"
local function skill(v) return clamp(((v or 60) - 50) / 40, 0, 1) end
local function avg(a, keys) local s = 0 for _, k in ipairs(keys) do s = s + (a[k] or 60) end return s / #keys end
S.skill = skill

function S.runBehind(p) local a = Attr.attrsOf(p) return skill(avg(a, { "speed", "acceleration", "offBall" })) end
function S.aerial(p) local a = Attr.attrsOf(p) return skill(avg(a, { "heading", "aerialFinishing", "jumping" })) end
function S.aerialDefence(p) local a = Attr.attrsOf(p) return skill(avg(a, { "headingDefence", "jumping", "strength" })) end
function S.longRange(p) local a = Attr.attrsOf(p) return skill(avg(a, { "longShots", "shooting", "curve" })) end
function S.takeOn(p) local a = Attr.attrsOf(p) return skill(avg(a, { "dribbling", "oneOnOne", "balance", "acceleration" })) end
function S.finisher(p) local a = Attr.attrsOf(p) return skill(avg(a, { "finishing", "attPositioning", "composure" })) end
function S.throughBall(p) local a = Attr.attrsOf(p) return skill(avg(a, { "throughAccuracy", "vision" })) end
function S.switchPlay(p) local a = Attr.attrsOf(p) return skill(avg(a, { "longPassing", "vision" })) end
function S.crosser(p) return skill(Attr.attrsOf(p).crossing) end
function S.tackler(p) local a = Attr.attrsOf(p) return skill(avg(a, { "tackling", "defPositioning" })) end
function S.marker(p) return skill(Attr.attrsOf(p).marking) end

-- Team attacking plan weights from the 11 on the pitch: the best specialist for each plan
-- counts most (a single elite target man is enough to make crossing worthwhile).
-- Every plan keeps a floor weight so the AI stays varied and unpredictable.
function S.planWeights(match, team)
  local best = { cross_header = 0, long_range = 0, dribble = 0, pass_combo = 0 }
  local who = {}
  local crossers, passers = 0, 0
  for slot = 2, match.TEAM_SIZE do
    local p = match:get(team, slot)
    if p and not p.dismissed then
      local function take(plan, v) if v > best[plan] then best[plan], who[plan] = v, p end end
      if p.role == "FWD" or p.role == "MID" then
        take("cross_header", S.aerial(p))
        take("long_range", S.longRange(p))
        take("dribble", S.takeOn(p))
      end
      crossers = math.max(crossers, S.crosser(p))
      if p.role == "MID" then passers = passers + avg(Attr.attrsOf(p), { "passing", "vision", "throughAccuracy" }) end
    end
  end
  best.cross_header = best.cross_header * 0.7 + crossers * 0.3
  local nMid = 0
  for slot = 2, match.TEAM_SIZE do local p = match:get(team, slot) if p and p.role == "MID" and not p.dismissed then nMid = nMid + 1 end end
  best.pass_combo = (nMid > 0) and skill(passers / nMid) or 0.3
  local w = {}
  for plan, v in pairs(best) do w[plan] = 0.35 + v * 1.65 end -- 0.35 floor .. 2.0 for elite specialists
  return w, who, best
end

-- Weighted pick that never repeats the previous plan back-to-back.
function S.pickPlan(weights, prev, rnd)
  local order = { "cross_header", "long_range", "dribble", "pass_combo" }
  local total = 0
  for _, k in ipairs(order) do if k ~= prev then total = total + weights[k] end end
  local r = rnd() * total
  for _, k in ipairs(order) do
    if k ~= prev then
      r = r - weights[k]
      if r <= 0 then return k end
    end
  end
  return order[1] ~= prev and order[1] or order[2]
end

-- Decision log for the AI Attribute Debugger: what was chosen and which attributes drove it.
-- factors = { {"pace", 88}, {"heading", 91} }. Keeps the last 24 decisions per match.
function S.record(match, p, action, factors, score)
  local entry = { t = match.time or 0, team = p.team, name = p.name, action = action, factors = factors, score = score }
  p.aiWhy = entry
  match.aiLog = match.aiLog or {}
  local log = match.aiLog
  log[#log + 1] = entry
  if #log > 24 then table.remove(log, 1) end
end

return S
