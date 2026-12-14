-- game/attributes.lua — Position-based individual player attributes & calibrated football gameplay formulas.
-- Pure Lua (zero love.* dependencies). Used identically by Player Mode, Manager Mode, World Cup & League.
local Attr = {}

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

-- Generate a complete, position-appropriate individual attribute table (40..98)
-- Position sets the baseline profile; team tier + individual seed jitter create distinct players.
function Attr.generate(role, rating, seed, slot)
  local r = rating or { spd = 3, sht = 3, def = 3 }
  local spdR, shtR, defR = r.spd or 3, r.sht or 3, r.def or 3
  local function jit(off, amp)
    local a = amp or 7
    return ((seed * 23 + slot * 37 + off * 17) % (a * 2 + 1)) - a
  end

  local a = {}
  if role == "GK" then
    a.finishing       = clamp(28 + jit(1, 5), 22, 42)
    a.longShots       = clamp(30 + jit(2, 5), 22, 45)
    a.shooting        = clamp(30 + jit(3, 5), 24, 45)
    a.passing         = clamp(62 + spdR * 4 + jit(4, 6), 55, 90)
    a.throughAccuracy = clamp(50 + spdR * 3 + jit(5, 6), 42, 76)
    a.ballControl     = clamp(60 + spdR * 3 + jit(6, 5), 52, 84)
    a.dribbling       = clamp(46 + spdR * 2 + jit(7, 5), 38, 66)
    a.tackling        = clamp(52 + defR * 3 + jit(8, 5), 44, 72)
    a.interceptions   = clamp(68 + defR * 4 + jit(9, 5), 60, 92)
    a.defPositioning  = clamp(72 + defR * 4 + jit(10, 5), 64, 95)
    a.heading         = clamp(54 + defR * 2 + jit(11, 5), 44, 72)
    a.volleys         = clamp(30 + jit(12, 4), 24, 42)
    a.jumping         = clamp(70 + defR * 4 + jit(13, 5), 62, 95)
    a.strength        = clamp(68 + defR * 3 + jit(14, 5), 60, 90)
    a.speed           = clamp(58 + spdR * 3 + jit(15, 5), 50, 78)
    a.acceleration    = clamp(60 + spdR * 3 + jit(16, 5), 52, 80)
    a.staminaStat     = clamp(72 + jit(17, 6), 62, 90)
    a.composure       = clamp(68 + defR * 4 + jit(18, 5), 60, 92)
    a.weakFoot        = clamp(2 + (seed + slot) % 3, 1, 5)
  elseif role == "DEF" then
    -- Defender: elite tackling, interceptions, positioning, heading & strength; poor shooting!
    a.finishing       = clamp(36 + shtR * 3 + jit(1, 6), 28, 56)
    a.longShots       = clamp(34 + shtR * 3 + jit(2, 7), 26, 58)
    a.shooting        = clamp(math.floor((a.finishing + a.longShots) / 2), 28, 58)
    a.passing         = clamp(52 + spdR * 3 + jit(4, 6), 46, 74)
    a.throughAccuracy = clamp(48 + spdR * 2 + jit(5, 6), 40, 68)
    a.ballControl     = clamp(60 + spdR * 3 + jit(6, 5), 52, 80)
    a.dribbling       = clamp(54 + spdR * 3 + jit(7, 5), 46, 74)
    a.tackling        = clamp(72 + defR * 4 + jit(8, 5), 66, 96)
    a.interceptions   = clamp(70 + defR * 4 + jit(9, 5), 64, 95)
    a.defPositioning  = clamp(72 + defR * 4 + jit(10, 5), 66, 96)
    a.heading         = clamp(70 + defR * 4 + jit(11, 5), 64, 94)
    a.volleys         = clamp(34 + shtR * 2 + jit(12, 5), 26, 52)
    a.jumping         = clamp(70 + defR * 4 + jit(13, 5), 62, 94)
    a.strength        = clamp(72 + defR * 4 + jit(14, 5), 64, 95)
    a.speed           = clamp(66 + spdR * 4 + jit(15, 5), 58, 90)
    a.acceleration    = clamp(66 + spdR * 4 + jit(16, 5), 58, 90)
    a.staminaStat     = clamp(72 + defR * 3 + jit(17, 5), 64, 94)
    a.composure       = clamp(66 + defR * 3 + jit(18, 5), 58, 88)
    a.weakFoot        = clamp(2 + (seed + slot) % 3, 1, 5)
  elseif role == "MID" then
    -- Midfielder: elite passing, through balls, control & long-range shooting; poor close-in box finishing!
    a.finishing       = clamp(40 + shtR * 3 + jit(1, 6), 32, 60)
    a.longShots       = clamp(68 + shtR * 5 + jit(2, 5), 62, 95)
    a.shooting        = clamp(math.floor(a.finishing * 0.35 + a.longShots * 0.65), 48, 86)
    a.passing         = clamp(72 + spdR * 4 + jit(4, 5), 66, 96)
    a.throughAccuracy = clamp(72 + spdR * 4 + jit(5, 5), 66, 96)
    a.ballControl     = clamp(72 + spdR * 4 + jit(6, 5), 66, 95)
    a.dribbling       = clamp(68 + spdR * 4 + jit(7, 5), 60, 92)
    a.tackling        = clamp(64 + defR * 4 + jit(8, 5), 56, 88)
    a.interceptions   = clamp(66 + defR * 4 + jit(9, 5), 58, 90)
    a.defPositioning  = clamp(66 + defR * 4 + jit(10, 5), 58, 88)
    a.heading         = clamp(54 + defR * 2 + jit(11, 5), 46, 74)
    a.volleys         = clamp(54 + shtR * 3 + jit(12, 5), 46, 76)
    a.jumping         = clamp(62 + spdR * 2 + jit(13, 5), 54, 82)
    a.strength        = clamp(64 + defR * 3 + jit(14, 5), 56, 84)
    a.speed           = clamp(68 + spdR * 4 + jit(15, 5), 60, 92)
    a.acceleration    = clamp(70 + spdR * 4 + jit(16, 5), 62, 93)
    a.staminaStat     = clamp(74 + spdR * 4 + jit(17, 5), 68, 96)
    a.composure       = clamp(70 + spdR * 4 + jit(18, 5), 62, 94)
    a.weakFoot        = clamp(3 + (seed + slot) % 3, 2, 5)
  else -- FWD / ST
    -- Striker: elite finishing, long shots, heading, volleys & composure; poor tackling & modest passing!
    a.finishing       = clamp(74 + shtR * 4 + jit(1, 5), 68, 97)
    a.longShots       = clamp(68 + shtR * 4 + jit(2, 5), 62, 94)
    a.shooting        = clamp(math.floor(a.finishing * 0.65 + a.longShots * 0.35), 66, 96)
    a.passing         = clamp(54 + spdR * 3 + jit(4, 6), 46, 76)
    a.throughAccuracy = clamp(48 + spdR * 3 + jit(5, 6), 40, 72)
    a.ballControl     = clamp(70 + shtR * 3 + jit(6, 5), 62, 92)
    a.dribbling       = clamp(70 + spdR * 4 + jit(7, 5), 62, 94)
    a.tackling        = clamp(36 + defR * 2 + jit(8, 5), 28, 56)
    a.interceptions   = clamp(38 + defR * 2 + jit(9, 5), 30, 58)
    a.defPositioning  = clamp(38 + defR * 2 + jit(10, 5), 30, 56)
    a.heading         = clamp(70 + shtR * 4 + jit(11, 5), 62, 95)
    a.volleys         = clamp(72 + shtR * 4 + jit(12, 5), 64, 96)
    a.jumping         = clamp(70 + shtR * 4 + jit(13, 5), 62, 94)
    a.strength        = clamp(66 + shtR * 3 + jit(14, 5), 58, 90)
    a.speed           = clamp(72 + spdR * 4 + jit(15, 5), 64, 96)
    a.acceleration    = clamp(72 + spdR * 4 + jit(16, 5), 64, 96)
    a.staminaStat     = clamp(68 + spdR * 3 + jit(17, 5), 60, 90)
    a.composure       = clamp(72 + shtR * 4 + jit(18, 5), 64, 96)
    a.weakFoot        = clamp(3 + (seed + slot) % 3, 2, 5)
  end
  return a
end

-- Calibrated base target scoring quality (0.04 .. 0.94) for a shot based on:
-- position baseline (DEF/MID/FWD), inside vs outside penalty box, individual attributes,
-- distance, angle, defensive pressure, balance, weak foot & composure.
-- Does NOT force automatic goals — translates into real shot accuracy, corner placement & strike speed!
function Attr.shotProfile(p, inBox, dGoal, angleOff, pressured, balance, weakFootShot)
  local a = p.attrs or Attr.generate(p.role or "MID", nil, p.slot or 5, p.slot or 5)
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
  local refStat = (role == "DEF" and (inBox and 50 or 50))
    or (role == "MID" and (inBox and 54 or 82))
    or (inBox and 88 or 80)
  local statDelta = (keyStat - refStat) / 60 -- +/- ~0.35 for big individual outliers
  local compMul = 0.88 + ((a.composure or 70) - 50) * 0.004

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
  local spdMul   = 0.86 + quality * 0.30
  return quality, angErr, cornerBi, spdMul
end

-- Passing angular error & speed quality based on individual passing/throughAccuracy & pressure
function Attr.passProfile(p, isThrough, pressured)
  local a = p.attrs or Attr.generate(p.role or "MID", nil, p.slot or 5, p.slot or 5)
  local stat = isThrough and (a.throughAccuracy or 65) or (a.passing or 65)
  local comp = a.composure or 70
  -- 0.015 rad (elite MID 92+) up to 0.14 rad (poor DEF/ST under pressure)
  local baseErr = clamp((98 - stat) * 0.0022, 0.012, 0.14)
  if pressured then
    local pressMul = (p.role == "DEF") and 1.65 or ((p.role == "FWD") and 1.45 or 1.20)
    baseErr = baseErr * pressMul * clamp(1.25 - comp / 120, 0.70, 1.20)
  end
  local weightMul = clamp(0.95 + (stat - 55) * 0.0028, 0.94, 1.06)
  return baseErr, weightMul
end

-- Defensive tackle reach & clean-win quality (DEF >> MID >> FWD)
function Attr.defenseProfile(p)
  local a = p.attrs or Attr.generate(p.role or "MID", nil, p.slot or 5, p.slot or 5)
  local tkl = a.tackling or 60
  local intc = a.interceptions or 60
  local pos = a.defPositioning or 60
  local reachMul = clamp(0.76 + (tkl - 40) * 0.0048, 0.74, 1.02)
  local cleanProb = clamp(0.42 + (tkl + pos - 80) * 0.006, 0.35, 0.96)
  local interceptMul = clamp(0.75 + (intc - 40) * 0.0075, 0.72, 1.20)
  return reachMul, cleanProb, interceptMul
end

-- Aerial header & bicycle kick capability (FWD >> DEF for bicycle; FWD & DEF strong for headers)
function Attr.aerialProfile(p)
  local a = p.attrs or Attr.generate(p.role or "MID", nil, p.slot or 5, p.slot or 5)
  local head = a.heading or 60
  local jmp  = a.jumping or 60
  local str  = a.strength or 60
  local vol  = a.volleys or 50
  local fin  = a.finishing or 50
  local reachBonus = clamp((jmp - 60) * 0.18, -3, 6.5)
  local headErr = clamp((98 - head) * 0.0048, 0.04, 0.28)
  local headPower = 230 + head * 0.85 + str * 0.35
  local canBicycle = (p.role == "FWD" and vol >= 62 and fin >= 64) or (vol >= 78 and fin >= 76)
  local bicycleChance = canBicycle and clamp((vol + fin - 120) * 0.009, 0.18, 0.72) or 0
  return reachBonus, headErr, headPower, canBicycle, bicycleChance
end

return Attr
