--- Football Shooting & Ballistics System.
---
--- Cleanly separates shot aiming, power-to-velocity/elevation mapping, aerodynamic curve spin,
--- and chip-shot ballistics into readable, documented stages.
---
--- Supported shot modes:
---   1. `"normal"` : Power-scaled ground-to-lofted shot. Low power (<= 0.25) stays flat on the grass;
---                   medium-to-high power lifts smoothly up toward crossbar height (GOAL_H = 30).
---   2. `"low"`    : Fast, ground-hugging driven rocket (vz = 0) ideal for beating keepers low.
---   3. `"curve"`  : Finesse shot launched slightly outward with continuous Magnus sidespin
---                   (bending back toward the far post) scaled by shooting, passing, composure & weak foot.
---   4. `"chip"`   : Delicate lofted lob effective inside/near the box against an advancing goalkeeper.
---                   Capped in effective range (~210-245 world units) so midfield chips fall short.

local Attr = require("src.gameplay.players.attributes.attributes")
local BallPhysics = require("src.physics.ball.ball_physics")

local Shooting = {}

--- Named gameplay & ballistics constants (world units & world units / second).
Shooting.LOW_POWER_FLAT_THRESHOLD = 0.25  -- Shots at or below 25% power stay flat on the grass (vz = 0).
Shooting.PRESSURE_RADIUS          = 34    -- Opponent distance (world units) considered close defensive pressure.
Shooting.MAX_CHIP_RANGE_BASE      = 205   -- Base maximum horizontal reach of a chip shot (world units).
Shooting.MAX_CHIP_RANGE_PER_SHT   = 7.5   -- Extra chip reach per point of player shooting skill (1..5.5).
Shooting.CHIP_AIR_DRAG_COMP       = 0.072 -- Slight speed compensation for airborne drag during lob flight.
Shooting.HUMAN_ERROR_SCALE        = 0.78  -- Slight precision assist for human-controlled shots vs AI difficulty.
Shooting.WEAK_FOOT_CURVE_PENALTY  = 0.72  -- Weak-foot shots generate 72% of strong-foot curve spin.

local clamp = require("src.physics.interpolation.interpolation").clamp
local Vec = require("src.physics.vectors.vector2d")
local vectorLength, normalize = Vec.length, Vec.normalize

--- Evaluates tactical shot context (box presence, distance, pressure, body balance, weak foot).
---
--- Body balance is computed as the dot product between the player's facing unit vector and the
--- unit vector toward the center of the opponent's goal, clamped to [0..1]:
---   balance = clamp(dirx * aimX + diry * aimY, 0, 1)
--- A player facing squarely toward goal has balance = 1.0; turning awkwardly lowers balance.
---
--- @param match table Active Match instance.
--- @param player table Shooting player.
--- @return table Shot context `{ attackDir, goalX, distToGoal, inBox, pressured, balance, weakFoot, quality, attrErr, cornerBias, speedMul }`.
function Shooting.evaluateContext(match, player)
  local attackDir = match:atkDir(player.team)
  local goalX     = match:oppGoalX(player.team)
  local halfH     = match.H * 0.5
  local distToGoal = vectorLength(goalX - player.x, halfH - player.y)

  local inBoxX = (attackDir > 0 and player.x > match.W - match.PEN_W)
              or (attackDir < 0 and player.x < match.PEN_W)
  local inBox = inBoxX and math.abs(player.y - halfH) <= match.PEN_HALF

  local _, nearestDist = match:nearestEnemy(player)
  local pressured = (nearestDist ~= nil and nearestDist < Shooting.PRESSURE_RADIUS)

  local angleOffCenter = math.abs(player.y - halfH)
  local aimX, aimY = normalize(goalX - player.x, halfH - player.y)
  local balance = clamp((player.dirx or attackDir) * aimX + (player.diry or 0) * aimY, 0, 1)
  local weakFoot = ((player.diry or 0) * attackDir < -0.35)

  local quality, attrErr, cornerBias, speedMul = Attr.shotProfile(
    player, inBox, distToGoal, angleOffCenter, pressured, balance, weakFoot
  )

  return {
    attackDir  = attackDir,
    goalX      = goalX,
    distToGoal = distToGoal,
    inBox      = inBox,
    pressured  = pressured,
    balance    = balance,
    weakFoot   = weakFoot,
    quality    = quality,
    attrErr    = attrErr,
    cornerBias = cornerBias,
    speedMul   = speedMul,
  }
end

--- Computes the target launch angle (radians) including optional corner-assist and attribute dispersion.
---
--- When `assist` is enabled and the shooter is facing generally forward, the aim gently favors
--- the corner opposite the goalkeeper's current y-position, scaled by `cornerBias` from the
--- shooter's finishing/composure attributes.
---
--- @param match table Active Match instance.
--- @param player table Shooting player.
--- @param ctx table Context returned by `Shooting.evaluateContext`.
--- @param power number Normalized shot charge in [0..1].
--- @param assist boolean Whether corner-assist aiming is active.
--- @return number Launch angle in radians.
function Shooting.calculateShotAngle(match, player, ctx, power, assist)
  local dx, dy = player.dirx, player.diry
  local isHuman = (match.humans > 0 and player == match.ctrl)
  local halfH = match.H * 0.5

  if assist and (player.dirx * ctx.attackDir > 0.15 or match.humans == 0 or player ~= match.ctrl) then
    local keeper = match:get(3 - player.team, 1)
    local targetSide = (keeper.y > halfH) and -1 or 1
    if math.abs(keeper.y - halfH) < 6 then
      targetSide = (math.random() < 0.5) and -1 or 1
    end
    local targetY = halfH + targetSide * (match.GOAL_HALF - 7) * (0.35 + ctx.cornerBias * 0.52)
    dx, dy = normalize(ctx.goalX - player.x, targetY - player.y)
  end

  local diff = match:diffFor(player.team)
  local errScale = isHuman and Shooting.HUMAN_ERROR_SCALE or diff.shotErr
  local spread = (math.random() - 0.5) * ctx.attrErr * (0.65 + power * 0.55) * errScale
  return math.atan2(dy, dx) + spread
end

--- Computes horizontal speed, vertical lift velocity (`vz`), curve spin, and angle adjustment
--- for `"normal"`, `"low"`, and `"curve"` shots.
---
--- Trajectory formulas:
---   - `"low"`   : speed = (415 + 225 * power) * speedMul * shotSpeed,  vz = 0
---   - `"curve"` : speed = (315 + 215 * power) * speedMul * shotSpeed,  vz = 75 + 125 * power,
---                 initial aim opens outward by (0.14 + 0.08 * curveSkill) rad so Magnus spin
---                 bends the ball sharply back toward the far post!
---   - `"normal"`: speed = (305 + 235 * power) * speedMul * shotSpeed,
---                 vz = 0 when power <= 0.25, else 235 * ((power - 0.25) / 0.75)^0.92 * balanceFactor.
---
--- @param match table Active Match instance.
--- @param player table Shooting player.
--- @param ctx table Shot context from `Shooting.evaluateContext`.
--- @param power number Normalized power in [0..1].
--- @param mode string|nil Shot mode: `"low"`, `"curve"`, or `"normal"`/nil.
--- @param baseAngle number Base aim angle in radians.
--- @return number speed Horizontal launch speed (world units / s).
--- @return number vz Initial upward vertical velocity (world units / s).
--- @return number curveSpin Magnus sidespin value (0 for non-curved shots).
--- @return number finalAngle Adjusted launch angle in radians.
function Shooting.calculateTrajectory(match, player, ctx, power, mode, baseAngle)
  local shotSpeedMul = match.BALANCE.shotSpeed
  local speed, vz, curveSpin = 0, 0, 0
  local finalAngle = baseAngle

  if mode == "low" then
    -- Low driven shot: fast rocket skimming along the grass.
    speed = (415 + 225 * power) * ctx.speedMul * shotSpeedMul
    vz = 0
  elseif mode == "curve" then
    -- Curved finesse shot: outward launch angle + continuous Magnus sidespin.
    speed = (315 + 215 * power) * ctx.speedMul * shotSpeedMul
    vz = 75 + 125 * power
    local attrs = player.attrs
    local curveSkill = attrs
      and ((attrs.curve or 65) * 0.70 + (attrs.shooting or 65) * 0.15 + (attrs.composure or 65) * 0.15) / 100
      or 0.70
    local weakFootFactor = ctx.weakFoot and Shooting.WEAK_FOOT_CURVE_PENALTY or 1.0
    local curveDir = (player.y < match.H * 0.5) and -1 or 1
    -- Spin: better curlers put more (and more repeatable) bend on it; weak foot generates less.
    local consistency = (1 - curveSkill) * 0.7
    curveSpin = curveDir * (0.9 + 1.4 * curveSkill) * weakFootFactor * (1 + (math.random() - 0.5) * consistency)
    -- Launch outward by the angle the bend will win back over this distance, so the ball wraps onto the
    -- aimed spot. Good curlers judge it well; poor ones misjudge it (too much / too little).
    local gx = (match:atkDir(player.team) > 0) and match.W or 0
    local d = math.max(60, math.sqrt((gx - player.x) ^ 2 + (match.H * 0.5 - player.y) ^ 2))
    finalAngle = baseAngle - curveDir * Shooting.curveCompensation(math.abs(curveSpin), speed, vz, d)
      * (1 + (math.random() - 0.5) * (1 - curveSkill) * 0.8)
  else
    -- Normal physics-based shot: flat at low charge, lofted smoothly as charge increases.
    speed = (305 + 235 * power) * ctx.speedMul * shotSpeedMul
    if power <= Shooting.LOW_POWER_FLAT_THRESHOLD then
      vz = 0
    else
      local liftNorm = (power - Shooting.LOW_POWER_FLAT_THRESHOLD) / (1 - Shooting.LOW_POWER_FLAT_THRESHOLD)
      vz = (235 * (liftNorm ^ 0.92)) * (0.90 + ctx.balance * 0.10) * (0.95 + math.random() * 0.10)
    end
  end

  if ctx.pressured then
    speed = speed * (0.88 + math.random() * 0.12)
  end

  return speed, vz, curveSpin, finalAngle
end

--- Outward launch angle (radians) that a curl of |spin| wins back over distance d: sideways drift while
--- airborne (Magnus only acts in the air) plus the straight run on the gained heading after it lands.
function Shooting.curveCompensation(spin, speed, vz, d)
  local tFlight = d / math.max(1, speed)
  local tAir = math.min(tFlight, 2 * vz / BallPhysics.GRAVITY)
  local decay = math.max(0.4, 1 - BallPhysics.SPIN_DECAY_RATE * tAir * 0.5)
  local a = BallPhysics.magnusAccel(spin, speed) * decay
  local lateral = 0.5 * a * tAir * tAir + a * tAir * (tFlight - tAir)
  return math.min(0.25, math.atan(lateral / d))
end

--- How suitable a curled shot is right now (0..1): the curler's skill, a shooting distance where bend
--- pays off, an angle to bend around the keeper and time on the ball. Used by the AI's shot choice.
function Shooting.curveSuitability(match, player, distToGoal, pressureDist)
  local a = player.attrs or {}
  local skill = ((a.curve or 60) * 0.7 + (a.shooting or 60) * 0.15 + (a.composure or 60) * 0.15) / 100
  local distFit = (distToGoal < 140) and 0.15 or ((distToGoal <= 330) and 1 or 0.45)
  local off = math.abs(player.y - match.H * 0.5)
  local angleFit = (off < 25) and 0.55 or ((off <= 170) and 1 or 0.6)
  local calm = (pressureDist and pressureDist < 32) and 0.35 or ((pressureDist and pressureDist < 55) and 0.7 or 1)
  return clamp((skill - 0.35) / 0.55, 0, 1) * distFit * angleFit * calm
end

--- Executes a normal, low driven, or curved shot for `player`.
---
--- @param match table Active Match instance.
--- @param player table Player taking the shot.
--- @param power number Normalized shot charge in [0..1].
--- @param assist boolean Whether corner-assist aiming is enabled.
--- @param mode string|nil `"low"`, `"curve"`, or `"normal"`/nil.
--- @return boolean True if the kick animation/launch started.
function Shooting.executeShot(match, player, power, assist, mode)
  match.lastShotMode = mode or "normal"
  match.lastShotBy   = player
  match.lastShotSeq  = (match.lastShotSeq or 0) + 1

  power = clamp(power or 0.5, 0, 1)
  local ctx = Shooting.evaluateContext(match, player)
  player.lastShotQuality = ctx.quality

  local baseAngle = Shooting.calculateShotAngle(match, player, ctx, power, assist)
  local speed, vz, curveSpin, finalAngle = Shooting.calculateTrajectory(match, player, ctx, power, mode, baseAngle)

  player.lastShotMode = (mode == "low" or mode == "curve") and mode or "normal"
  local started = match:startKick(player, math.cos(finalAngle), math.sin(finalAngle), speed, vz, "kick", false)
  if started and player.kick and curveSpin ~= 0 then
    player.kick.spin = curveSpin
  end
  return started
end

--- Executes a delicate lofted chip shot (effective inside/near the box vs an advancing GK).
---
--- Ballistic derivation (neglecting small drag error via CHIP_AIR_DRAG_COMP):
---   Given clamped horizontal flight distance `distFly` and flight duration `T`:
---     horizontalSpeed = (distFly / T) * (1 + CHIP_AIR_DRAG_COMP * T) * loftPassBalance
---     verticalSpeed   = (zGoal + 0.5 * GRAVITY * T^2) / T
---   Because `distFly` is capped at `MAX_CHIP_RANGE_BASE + sht * MAX_CHIP_RANGE_PER_SHT`
---   (~210-245 world units), attempting a chip from midfield drops well short of the goal.
---
--- @param match table Active Match instance.
--- @param player table Player performing the chip.
--- @param targetY number|nil Optional exact Y target on the goal line (used in deterministic tests).
--- @return boolean True if the chip kick started.
function Shooting.executeChipShot(match, player, targetY)
  match.lastShotMode = "chip"
  match.lastShotBy   = player
  match.lastShotSeq  = (match.lastShotSeq or 0) + 1

  local halfH = match.H * 0.5
  local goalX = match:oppGoalX(player.team)
  local ty    = targetY or (halfH + (math.random() - 0.5) * (match.GOAL_HALF * 1.15))
  local dx, dy, distToGoal = normalize(goalX - player.x, ty - player.y)

  -- Realistic finesse reach cap: prevents midfield chips from reaching the goal.
  local maxChipDist = Shooting.MAX_CHIP_RANGE_BASE + clamp(player.sht or 3, 1, 5.5) * Shooting.MAX_CHIP_RANGE_PER_SHT
  local overRange   = math.max(0, distToGoal - maxChipDist)
  local distFly     = clamp(distToGoal - 8, 42, maxChipDist)

  if not targetY then
    local ctx = Shooting.evaluateContext(match, player)
    local roleErr = (player.role == "DEF" and 1.65) or (player.role == "MID" and 1.12) or 0.92
    local distErr = 1 + clamp((distToGoal - 140) / 140, 0, 1.4) * 0.95
    local ang = math.atan2(dy, dx) + (math.random() - 0.5) * ctx.attrErr * 1.45 * roleErr * distErr
    dx, dy = math.cos(ang), math.sin(ang)
  end

  local flightTime = clamp(distFly / 195, 0.56, 0.92)
  local speed = (distFly / flightTime) * (1 + Shooting.CHIP_AIR_DRAG_COMP * flightTime) * match.BALANCE.loftPass
  local zGoal = targetY and (11 + math.random() * 4)
    or (12 + math.random() * 14 + (overRange > 0 and 10 or 0) + (player.role == "DEF" and 9 or 0))
  local vz = (zGoal + 0.5 * BallPhysics.GRAVITY * flightTime * flightTime) / flightTime

  return match:startKick(player, dx, dy, speed, vz, "lob", false)
end

return Shooting
