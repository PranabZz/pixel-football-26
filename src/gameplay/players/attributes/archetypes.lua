-- archetypes.lua — Seed-time player generator. Turns (role, quality, archetype) into a full
-- 1..99 attribute table. Only src/data/db/seed.lua calls this; after seeding, the data store
-- is the source of truth and nothing regenerates attributes.
-- Pure Lua, deterministic (own PRNG), so the same seed always yields the same squad.
local C = require("src.gameplay.players.attributes.catalog")
local A = {}

-- Park-Miller PRNG: exact in doubles, identical in LuaJIT and Lua 5.4.
function A.rng(seed)
  local s = math.floor(math.abs(seed)) % 2147483646 + 1
  return function(lo, hi)
    s = (s * 16807) % 2147483647
    local f = (s - 1) / 2147483646
    if lo then return lo + math.floor(f * (hi - lo + 1)) end
    return f
  end
end

-- Role baseline: offset from the player's quality level. Unlisted outfield attrs: -8,
-- unlisted goalkeeping attrs for outfielders: -45, unlisted outfield attrs for GKs: -48.
local ROLE = {
  FWD = { finishing = 7, attPositioning = 6, offBall = 2, shooting = 2, longShots = -4, ballControl = 0, dribbling = 0,
    firstTouch = -2, oneOnOne = 0, pressureFinishing = -2, heading = -6, aerialFinishing = -6, volleys = -4, bicycle = -14,
    acceleration = 0, speed = 0, staminaStat = -6, strength = -6, jumping = -6, balance = -4, composure = 0,
    passing = -10, longPassing = -18, throughAccuracy = -16, crossing = -14, curve = -10, vision = -10, decisions = -6,
    tackling = -38, interceptions = -34, marking = -38, defPositioning = -36, blocking = -30, headingDefence = -26,
    aggression = -10, workRate = -8 },
  MID = { passing = 7, vision = 3, ballControl = 2, firstTouch = 2, throughAccuracy = 4, longPassing = -4, dribbling = -2,
    decisions = 2, staminaStat = 0, workRate = 0, tackling = -10, interceptions = -8, marking = -12, defPositioning = -10,
    blocking = -14, longShots = -4, finishing = -18, attPositioning = -12, shooting = -6, curve = -6, crossing = -8,
    heading = -18, aerialFinishing = -26, headingDefence = -18, volleys = -18, bicycle = -30, oneOnOne = -10,
    pressureFinishing = -20, acceleration = -4, speed = -6, strength = -10, jumping = -12, balance = -2, offBall = -8,
    composure = -2, aggression = -10 },
  DEF = { tackling = 4, marking = 4, defPositioning = 4, interceptions = 2, headingDefence = 2, blocking = 0, strength = 0,
    jumping = -2, composure = -4, speed = -6, acceleration = -6, passing = -12, longPassing = -14, vision = -18,
    ballControl = -16, firstTouch = -16, dribbling = -24, throughAccuracy = -26, crossing = -20, finishing = -36,
    longShots = -30, shooting = -22, curve = -26, attPositioning = -36, offBall = -30, oneOnOne = -30,
    pressureFinishing = -38, aerialFinishing = -24, heading = -10, volleys = -34, bicycle = -44, staminaStat = -4,
    balance = -10, decisions = -6, aggression = 0, workRate = -2 },
  GK = { reflexes = 2, diving = 2, handling = 0, gkPositioning = 2, gkOneOnOne = -2, distribution = -8, jumping = -6,
    composure = -4, decisions = -8, strength = -10, acceleration = -24, speed = -30, passing = -24, longPassing = -20,
    vision = -28, ballControl = -30, firstTouch = -30, staminaStat = -10, balance = -14 },
}

-- Archetypes: plus = clear strengths (+12), minus = clear weaknesses (-14). Examples from the
-- brief; they are starting points — noise and quality make every player different.
A.LIST = {
  FWD = {
    { id = "aerial", plus = { "heading", "aerialFinishing", "jumping", "strength", "volleys" }, minus = { "acceleration", "speed", "dribbling" } },
    { id = "fast", plus = { "acceleration", "speed", "oneOnOne", "offBall" }, minus = { "heading", "aerialFinishing", "strength", "longPassing" } },
    { id = "longrange", plus = { "shooting", "longShots", "curve", "composure" }, minus = { "speed", "heading", "aerialFinishing" } },
    { id = "clinical", plus = { "finishing", "attPositioning", "composure", "pressureFinishing", "oneOnOne" }, minus = { "longShots", "strength" } },
    { id = "acrobat", plus = { "volleys", "bicycle", "balance", "firstTouch" }, minus = { "strength", "staminaStat" } },
  },
  MID = {
    { id = "playmaker", plus = { "passing", "firstTouch", "ballControl", "composure" }, minus = { "tackling", "strength" } },
    { id = "switcher", plus = { "longPassing", "vision", "curve", "crossing" }, minus = { "dribbling", "acceleration" } },
    { id = "creator", plus = { "throughAccuracy", "vision", "decisions" }, minus = { "strength", "tackling", "heading" } },
    { id = "runner", plus = { "acceleration", "speed", "staminaStat", "offBall" }, minus = { "passing", "longPassing", "vision" } },
    { id = "destroyer", plus = { "tackling", "interceptions", "marking", "workRate", "aggression" }, minus = { "finishing", "dribbling", "curve" } },
    { id = "dribbler", plus = { "dribbling", "ballControl", "balance", "oneOnOne" }, minus = { "heading", "marking", "strength" } },
  },
  DEF = {
    { id = "stopper", plus = { "tackling", "strength", "headingDefence", "marking", "jumping" }, minus = { "speed", "acceleration", "passing" } },
    { id = "fastcb", plus = { "speed", "acceleration", "interceptions" }, minus = { "headingDefence", "strength" } },
    { id = "ballplayer", plus = { "passing", "longPassing", "composure", "vision" }, minus = { "strength", "aggression" } },
    { id = "defensivefb", plus = { "tackling", "staminaStat", "defPositioning" }, minus = { "crossing", "dribbling" } },
    { id = "attackingfb", plus = { "speed", "crossing", "staminaStat", "offBall" }, minus = { "marking", "headingDefence" } },
  },
  GK = {
    { id = "reflex", plus = { "reflexes", "diving" }, minus = { "distribution", "handling" } },
    { id = "oneonone", plus = { "gkOneOnOne", "gkPositioning", "acceleration" }, minus = { "jumping" } },
    { id = "aerial", plus = { "jumping", "handling", "strength" }, minus = { "reflexes" } },
    { id = "sweeper", plus = { "acceleration", "speed", "gkPositioning" }, minus = { "handling" } },
    { id = "distributor", plus = { "distribution", "passing", "longPassing" }, minus = { "diving" } },
  },
}

-- Pick an archetype for a role, cycling through a shuffled pool so team-mates in the same
-- position get different profiles. `bag` is per-team state: bag[role] = remaining ids.
function A.pick(role, rng, bag)
  local list = A.LIST[role] or A.LIST.MID
  bag[role] = bag[role] or {}
  if #bag[role] == 0 then
    for i = 1, #list do bag[role][i] = list[i] end
    for i = #bag[role], 2, -1 do local j = rng(1, i); bag[role][i], bag[role][j] = bag[role][j], bag[role][i] end
  end
  return table.remove(bag[role])
end

function A.byId(role, id)
  for _, a in ipairs(A.LIST[role] or {}) do if a.id == id then return a end end
end

-- Build one attribute table. quality ~ 50..92 is the player's level.
function A.generate(role, quality, arch, rng)
  local base = ROLE[role] or ROLE.MID
  local plus, minus = {}, {}
  for _, k in ipairs(arch and arch.plus or {}) do plus[k] = true end
  for _, k in ipairs(arch and arch.minus or {}) do minus[k] = true end
  local a = {}
  for _, k in ipairs(C.KEYS) do
    local isGkAttr = C.GROUP[k] == "Goalkeeping"
    local off = base[k]
    if off == nil then off = (role == "GK") and (isGkAttr and 0 or -48) or (isGkAttr and -45 or -8) end
    local v = quality + off + rng(-5, 5)
    if plus[k] then v = v + 12 + rng(0, 4) end
    if minus[k] then v = v - 14 - rng(0, 4) end
    a[k] = C.clamp(math.floor(v + 0.5), 10, 99)
  end
  a.weakFoot = rng(1, 5)
  return a
end

return A
