-- catalog.lua — The single list of player attributes (1..99 scale) plus the pure
-- functions that read them: overall rating, strengths/weaknesses, playing style and the
-- legacy summary stats (pas/def/sht/div/spd) that older gameplay code still reads.
-- Pure Lua, no love.*. The data store (src/data/db) persists exactly these keys.
local C = {}

-- { key, label, group }. Keys already used by gameplay keep their old names.
C.ATTRS = {
  -- Technical
  { "ballControl", "Ball control", "Technical" }, { "dribbling", "Dribbling", "Technical" },
  { "passing", "Short passing", "Technical" }, { "longPassing", "Long passing", "Technical" },
  { "throughAccuracy", "Through balls", "Technical" }, { "crossing", "Crossing", "Technical" },
  { "shooting", "Shot power", "Technical" }, { "finishing", "Finishing", "Technical" },
  { "longShots", "Long shots", "Technical" }, { "firstTouch", "First touch", "Technical" },
  { "curve", "Curve", "Technical" },
  -- Physical
  { "acceleration", "Acceleration", "Physical" }, { "speed", "Sprint speed", "Physical" },
  { "staminaStat", "Stamina", "Physical" }, { "strength", "Strength", "Physical" },
  { "jumping", "Jumping", "Physical" }, { "balance", "Balance", "Physical" },
  -- Attacking
  { "attPositioning", "Att. positioning", "Attacking" }, { "offBall", "Off-ball runs", "Attacking" },
  { "oneOnOne", "One-on-one", "Attacking" }, { "pressureFinishing", "Pressure finish", "Attacking" },
  { "aerialFinishing", "Aerial finishing", "Attacking" }, { "volleys", "Volleys", "Attacking" },
  { "bicycle", "Bicycle kick", "Attacking" }, { "heading", "Heading accuracy", "Attacking" },
  -- Defending
  { "tackling", "Tackling", "Defending" }, { "interceptions", "Interceptions", "Defending" },
  { "marking", "Marking", "Defending" }, { "defPositioning", "Def. positioning", "Defending" },
  { "blocking", "Blocking", "Defending" }, { "headingDefence", "Heading (def)", "Defending" },
  -- Goalkeeping
  { "reflexes", "Reflexes", "Goalkeeping" }, { "gkPositioning", "GK positioning", "Goalkeeping" },
  { "handling", "Handling", "Goalkeeping" }, { "diving", "Diving", "Goalkeeping" },
  { "gkOneOnOne", "1v1 saves", "Goalkeeping" }, { "distribution", "Distribution", "Goalkeeping" },
  -- Mental
  { "composure", "Composure", "Mental" }, { "decisions", "Decision-making", "Mental" },
  { "vision", "Vision", "Mental" }, { "aggression", "Aggression", "Mental" },
  { "workRate", "Work rate", "Mental" },
}
C.GROUPS = { "Technical", "Physical", "Attacking", "Defending", "Goalkeeping", "Mental" }
C.MIN, C.MAX = 1, 99
C.KEYS, C.LABEL, C.GROUP = {}, {}, {}
for i, a in ipairs(C.ATTRS) do C.KEYS[i] = a[1]; C.LABEL[a[1]] = a[2]; C.GROUP[a[1]] = a[3] end
-- weakFoot is the one non-1..99 attribute (1..5 stars); validated separately.
C.WEAK_FOOT_MIN, C.WEAK_FOOT_MAX = 1, 5

local clamp = require("src.physics.interpolation.interpolation").clamp
C.clamp = clamp

-- Position weights for the overall rating. Attributes not listed do not count for that role,
-- so a striker's poor tackling does not drag his overall down.
C.OVR_WEIGHTS = {
  GK  = { reflexes = 3, diving = 3, handling = 2, gkPositioning = 3, gkOneOnOne = 2, distribution = 1, composure = 1, jumping = 1 },
  DEF = { tackling = 3, marking = 3, defPositioning = 3, interceptions = 2, headingDefence = 2, strength = 2,
          blocking = 1, speed = 1, acceleration = 1, passing = 1, composure = 1 },
  MID = { passing = 3, vision = 2, ballControl = 2, firstTouch = 1, throughAccuracy = 2, longPassing = 1, dribbling = 1,
          decisions = 2, staminaStat = 1, workRate = 1, tackling = 1, interceptions = 1, longShots = 1 },
  FWD = { finishing = 3, attPositioning = 2, composure = 1, shooting = 1, dribbling = 1, oneOnOne = 1, offBall = 1,
          acceleration = 1, speed = 1, heading = 1, ballControl = 1, pressureFinishing = 1 },
}

-- A forward's real value is his best way of scoring: a 92-heading target man is elite even with
-- 62 pace. So FWD/MID overall blends the weighted average with the player's top-3 key attributes.
function C.overall(role, a)
  local w = C.OVR_WEIGHTS[role] or C.OVR_WEIGHTS.MID
  local sum, tot, best = 0, 0, {}
  for k, wt in pairs(w) do
    local v = a[k] or 50
    sum, tot = sum + v * wt, tot + wt
    best[#best + 1] = v
  end
  table.sort(best, function(x, y) return x > y end)
  local top = ((best[1] or 50) + (best[2] or 50) + (best[3] or 50)) / 3
  return math.floor(sum / tot * 0.75 + top * 0.25 + 0.5)
end

-- Attributes worth mentioning for a role (a GK is never praised for "Bicycle kick").
local RELEVANT = {
  GK = { "reflexes", "diving", "handling", "gkPositioning", "gkOneOnOne", "distribution", "jumping", "composure", "acceleration" },
}
local function relevantKeys(role)
  if RELEVANT[role] then return RELEVANT[role] end
  local out = {}
  for _, k in ipairs(C.KEYS) do if C.GROUP[k] ~= "Goalkeeping" then out[#out + 1] = k end end
  return out
end

-- Top-n strengths and bottom-n weaknesses, measured against what this role normally needs
-- (weights) so a defender's low finishing is not listed as a "weakness".
function C.strengthsWeaknesses(role, a, n)
  n = n or 3
  local w = C.OVR_WEIGHTS[role] or C.OVR_WEIGHTS.MID
  local list = {}
  for _, k in ipairs(relevantKeys(role)) do list[#list + 1] = { k = k, v = a[k] or 50 } end
  table.sort(list, function(x, y) if x.v ~= y.v then return x.v > y.v end return x.k < y.k end)
  local strengths = {}
  for i = 1, math.min(n, #list) do strengths[i] = list[i].k end
  local weak = {}
  for i = #list, 1, -1 do
    local k = list[i].k
    if (w[k] or 0) > 0 or C.GROUP[k] == "Physical" or C.GROUP[k] == "Mental" then weak[#weak + 1] = k end
    if #weak >= n then break end
  end
  return strengths, weak
end

-- Playing style label emerges from the attributes (not stored), so editing attributes changes it.
local STYLES = {
  FWD = {
    { "Aerial threat", { "heading", "aerialFinishing", "jumping", "strength" } },
    { "Pace merchant", { "acceleration", "speed", "oneOnOne", "offBall" } },
    { "Long-range shooter", { "longShots", "shooting", "curve" } },
    { "Clinical finisher", { "finishing", "attPositioning", "composure", "pressureFinishing" } },
    { "Acrobat", { "volleys", "bicycle", "balance" } },
  },
  MID = {
    { "Playmaker", { "passing", "firstTouch", "ballControl", "composure" } },
    { "Deep-lying passer", { "longPassing", "vision", "curve" } },
    { "Creator", { "throughAccuracy", "vision", "decisions" } },
    { "Box-to-box runner", { "acceleration", "speed", "staminaStat", "offBall" } },
    { "Ball winner", { "tackling", "interceptions", "marking", "workRate" } },
    { "Dribbler", { "dribbling", "ballControl", "balance", "oneOnOne" } },
  },
  DEF = {
    { "Stopper", { "tackling", "strength", "headingDefence", "marking" } },
    { "Recovery defender", { "speed", "acceleration", "interceptions" } },
    { "Ball-playing defender", { "passing", "longPassing", "composure", "vision" } },
    { "Defensive full-back", { "tackling", "staminaStat", "defPositioning" } },
    { "Overlapping full-back", { "speed", "crossing", "staminaStat", "offBall" } },
  },
  GK = {
    { "Shot stopper", { "reflexes", "diving" } },
    { "1v1 specialist", { "gkOneOnOne", "gkPositioning", "acceleration" } },
    { "Commanding keeper", { "jumping", "handling", "strength" } },
    { "Sweeper keeper", { "acceleration", "speed", "gkPositioning" } },
    { "Distributor", { "distribution", "passing", "longPassing" } },
  },
}
C.STYLES = STYLES
function C.style(role, a)
  local best, bestV = "Balanced", -1
  for _, s in ipairs(STYLES[role] or STYLES.MID) do
    local sum = 0
    for _, k in ipairs(s[2]) do sum = sum + (a[k] or 50) end
    local v = sum / #s[2]
    if v > bestV then best, bestV = s[1], v end
  end
  return best
end

-- Legacy summary stats still read by match.lua / AI / HUD. Derived here, never stored,
-- so the 1..99 attributes stay the only source of truth.
function C.legacy(role, a)
  local pas = math.floor(a.passing * 0.6 + a.vision * 0.2 + a.longPassing * 0.2 + 0.5)
  local def = math.floor((a.tackling + a.marking + a.defPositioning) / 3 + 0.5)
  local sht = math.floor(a.finishing * 0.5 + a.shooting * 0.3 + a.longShots * 0.2 + 0.5)
  local div = math.floor((a.reflexes + a.diving + a.gkPositioning + a.handling) / 4 + 0.5)
  -- Run speed in px/s before BALANCE.playerSpeed: sprint 40 -> 88, 70 -> 95.5, 95 -> 101.8
  local spd = 78 + a.speed * 0.25
  return { pas = pas, def = def, sht = sht, div = div, spd = spd }
end

-- Fill missing keys with a neutral 50 and clamp everything into range. Returns number repaired.
function C.sanitize(a)
  local fixed = 0
  for _, k in ipairs(C.KEYS) do
    local v = a[k]
    if type(v) ~= "number" or v ~= v then a[k] = 50; fixed = fixed + 1
    elseif v < C.MIN or v > C.MAX or v % 1 ~= 0 then a[k] = clamp(math.floor(v + 0.5), C.MIN, C.MAX); fixed = fixed + 1 end
  end
  if type(a.weakFoot) ~= "number" then a.weakFoot = 3; fixed = fixed + 1
  else a.weakFoot = clamp(math.floor(a.weakFoot), C.WEAK_FOOT_MIN, C.WEAK_FOOT_MAX) end
  return fixed
end

return C
