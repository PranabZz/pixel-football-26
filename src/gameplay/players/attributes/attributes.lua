-- attributes.lua — The ONLY place attributes become gameplay numbers (shot error, pass error,
-- tackle reach, keeper reactions, header reach...). match.lua and the AI call these functions,
-- so human- and AI-controlled players share exactly the same formulas.
-- Pure Lua (zero love.* dependencies). Attribute list: catalog.lua. Values come from src/data/db.
local Attr = {}

local clamp = require("src.physics.interpolation.interpolation").clamp

-- Fallback attribute table for a player with no database record (dev labs, synthetic
-- players). Uses the same generator as the seed so there is one source of attribute logic.
function Attr.generate(role, _rating, seed, slot)
  local Arch = require("src.gameplay.players.attributes.archetypes")
  return Arch.generate(role or "MID", 70, nil, Arch.rng((seed or 1) * 31 + (slot or 1)))
end

local function attrsOf(p) return p.attrs or Attr.generate(p.role or "MID", nil, p.slot or 5, p.slot or 5) end
Attr.attrsOf = attrsOf

-- All formulas below are calibrated so a league-average starter (see tests "attr-dist")
-- behaves like the pre-database game; attributes then push individuals up or down.

-- Movement: acceleration scales how fast a player reaches top speed (sprint speed itself is
-- p.spd, derived from `speed`); stamina scales how fast sprinting drains the energy bar.
function Attr.movement(p)
  local a = attrsOf(p)
  local accelMul = clamp(0.75 + (a.acceleration or 70) / 300, 0.80, 1.08)
  local drainMul = clamp(1.30 - (a.staminaStat or 75) / 250, 0.90, 1.18)
  return accelMul, drainMul
end

-- Skill moves (step over, feint, roll, drag back, turn, knock-on): dribbling, ball control, first
-- touch, balance and acceleration. Everyone can try every move; better players fail less, move
-- faster through the animation and fool defenders for longer.
function Attr.skillMove(p)
  local a = attrsOf(p)
  local s = ((a.dribbling or 70) * 0.35 + (a.ballControl or 70) * 0.25 + (a.firstTouch or 70) * 0.15
    + (a.balance or 70) * 0.15 + (a.acceleration or 70) * 0.10) / 99
  s = clamp(s, 0.2, 1)
  return {
    skill = s,
    success = clamp(0.50 + 0.45 * s, 0.55, 0.96),  -- chance the touch stays under control
    pace = 0.82 + 0.30 * s,                         -- animation speed / recovery (higher = quicker)
    deceive = 0.35 + 0.65 * s,                      -- how long a fooled defender stays wrong-footed
  }
end

-- Defender reading a skill move: interceptions, def. positioning, decisions, balance.
function Attr.readSkill(p)
  local a = attrsOf(p)
  return clamp(((a.interceptions or 60) * 0.35 + (a.defPositioning or 60) * 0.30 + (a.decisions or 60) * 0.20
    + (a.balance or 60) * 0.15) / 99, 0.15, 1)
end

-- Goalkeeper: reflexes -> reaction delay, diving -> dive speed/reach, handling -> max ball
-- speed caught instead of parried, gkOneOnOne -> how far he comes to close a lone attacker,
-- gkPositioning -> how well he narrows the angle.
function Attr.keeperProfile(p)
  local a = attrsOf(p)
  local function lvl(v) return clamp(((v or 70) - 38) / 9, 1, 6.5) end -- 74 -> 4.0 (old p.def scale)
  return {
    reactBonus = 0.015 * lvl(a.reflexes),
    diveSpeedBonus = 10 * lvl(a.diving),
    catchBonus = 10 * lvl(a.handling),
    rushDepth = clamp(((a.gkOneOnOne or 70) - 50) * 0.9, 0, 40),
    angleMul = clamp(0.26 + (a.gkPositioning or 75) * 0.0011, 0.30, 0.38),
  }
end

-- Calibrated base target scoring quality (0.04 .. 0.94) for a shot based on:
-- position baseline (DEF/MID/FWD), inside vs outside penalty box, individual attributes,
-- distance, angle, defensive pressure, balance, weak foot & composure.
-- Does NOT force automatic goals — translates into real shot accuracy, corner placement & strike speed!
function Attr.shotProfile(p, inBox, dGoal, angleOff, pressured, balance, weakFootShot)
  local a = attrsOf(p)
  local role = p.role or "MID"

  -- 1) Position + Zone baseline calibration (favourable open look)
  local baseProb
  if role == "DEF" or role == "GK" then
    baseProb = inBox and 0.14 or 0.05      -- DEF: ~5% outside box, poor inside box
  elseif role == "MID" then
    baseProb = inBox and 0.05 or 0.60      -- MID: ~60% outside box, ~5% inside box
  else -- FWD / ST
    baseProb = inBox and 0.80 or 0.60      -- ST: ~80% inside box, ~60% outside box
  end

  -- 2) Individual attribute adjustment (lets high-stat outliers shine & low-stat players miss!)
  local keyStat = inBox and (a.finishing or 65) or (a.longShots or 65)
  -- Under pressure in the box, "finishing under pressure" replaces part of plain finishing.
  if pressured and inBox then keyStat = keyStat * 0.5 + (a.pressureFinishing or keyStat) * 0.5 end
  -- References sit a little below the league-average starter for that role & zone, matching
  -- the pre-database calibration (goal rate checked by tests "sim" + scratch sims).
  local refStat = (role == "DEF" and (inBox and 39 or 47))
    or (role == "MID" and (inBox and 55 or 62))
    or (inBox and 76 or 62)
  -- Attribute effect scales with the room the role baseline leaves: a long-range specialist
  -- DEF (baseline 5%) can climb a lot, an elite striker in the box (baseline 80%) only a
  -- little, so strong players are reliable but never automatic. Soft-saturating in d.
  local d = (keyStat - refStat) / 22
  local sat = d / (1 + math.abs(d))
  local statDelta = (sat > 0) and ((1 - baseProb) * 0.6 * sat) or (baseProb * 0.6 * sat)
  local compMul = 0.90 + ((a.composure or 70) - 50) * 0.004

  -- 3) Contextual football modifiers (angle, distance, pressure, balance, weak foot)
  local anglePen = clamp((angleOff - 55) / 170, 0, 1) * 0.24
  local distPen  = (not inBox) and (clamp((dGoal - 190) / 260, 0, 1) * 0.26) or 0
  local pressPen = pressured and (0.18 * (1.25 - ((a.composure or 70) / 110))) or 0
  local balPen   = (1 - clamp(balance or 1, 0, 1)) * 0.16
  local wfPen    = weakFootShot and ((5 - (a.weakFoot or 3)) * 0.04) or 0

  local quality = clamp((baseProb + statDelta) * compMul - anglePen - distPen - pressPen - balPen - wfPen, 0.03, 0.92)

  -- Map quality into real physics outputs:
  -- High quality (0.60..0.90) -> razor-sharp angular error (hits corners!), crisp ball velocity
  -- Low quality  (0.05..0.18) -> wide angular spread (misses wide/high or weak central shot)
  local angErr   = clamp(0.34 * ((1 - quality) ^ 1.85) + 0.022, 0.022, 0.38)
  local cornerBi = clamp(0.20 + (quality ^ 0.80) * 0.78, 0.20, 0.94)
  -- Shot power attribute sets raw ball speed on top of execution quality.
  local spdMul   = (0.86 + quality * 0.30) * clamp(0.94 + ((a.shooting or 70) - 70) * 0.003, 0.88, 1.08)
  return quality, angErr, cornerBi, spdMul
end

-- Passing angular error & speed quality based on individual passing/throughAccuracy & pressure
-- isLong: lofted/long-distance pass -> longPassing instead of short passing.
function Attr.passProfile(p, isThrough, pressured, isLong)
  local a = attrsOf(p)
  local stat = isThrough and (a.throughAccuracy or 65) or (isLong and (a.longPassing or 65)) or (a.passing or 65)
  local comp = a.composure or 70
  -- ~0.012 rad (elite 92+) up to 0.14 rad (poor passer under pressure)
  local baseErr = clamp((94 - stat) * 0.0022, 0.010, 0.14)
  if pressured then
    local pressMul = (p.role == "DEF") and 1.65 or ((p.role == "FWD") and 1.45 or 1.20)
    baseErr = baseErr * pressMul * clamp(1.25 - comp / 120, 0.70, 1.20)
  end
  local weightMul = clamp(0.95 + (stat - 55) * 0.0028, 0.94, 1.06)
  return baseErr, weightMul
end

-- Crossing: angular error and how well the ball is weighted onto the target.
function Attr.crossProfile(p)
  local a = attrsOf(p)
  local c = a.crossing or 60
  return clamp((94 - c) * 0.0028, 0.012, 0.16), clamp(0.94 + (c - 60) * 0.0025, 0.92, 1.06)
end

-- Blocking: how much of the body a defender gets in front of a shot (scales body radius).
function Attr.blockMul(p)
  -- blocking 50 -> 1.00, 78 (avg DEF) -> 1.11: closes a 15px wall gap; weak blockers leave it open.
  return clamp(0.80 + (attrsOf(p).blocking or 60) * 0.004, 0.90, 1.20)
end

-- Defensive tackle reach & clean-win quality (DEF >> MID >> FWD)
function Attr.defenseProfile(p)
  local a = attrsOf(p)
  local tkl = a.tackling or 60
  local intc = a.interceptions or 60
  local pos = a.defPositioning or 60
  local reachMul = clamp(0.76 + (tkl - 36) * 0.0048, 0.74, 1.02)
  local cleanProb = clamp(0.42 + (tkl + pos - 80) * 0.006, 0.35, 0.96)
  local interceptMul = clamp(0.75 + (intc - 40) * 0.0075, 0.72, 1.20)
  return reachMul, cleanProb, interceptMul
end

-- Aerial duel & strike: jumping -> reach, heading accuracy -> direction error,
-- aerial finishing (attacking) / heading defence (clearing) + strength -> header power,
-- bicycle kick attribute -> whether and how often an overhead kick is attempted.
function Attr.aerialProfile(p, defending)
  local a = attrsOf(p)
  local head = a.heading or 60
  local jmp  = a.jumping or 60
  local str  = a.strength or 60
  local reachBonus = clamp((jmp - 52) * 0.18, -3, 7.5)
  local headErr = clamp((96 - head) * 0.0048, 0.03, 0.28)
  local powerStat = defending and (a.headingDefence or head) or (a.aerialFinishing or head)
  local headPower = 230 + powerStat * 0.85 + str * 0.35
  local bike = a.bicycle or 30
  local canBicycle = bike >= 60
  local bicycleChance = canBicycle and clamp((bike - 50) * 0.018, 0.15, 0.72) or 0
  return reachBonus, headErr, headPower, canBicycle, bicycleChance
end

return Attr
