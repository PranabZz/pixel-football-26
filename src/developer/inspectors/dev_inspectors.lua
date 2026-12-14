-- src/developer/dev_inspectors.lua
-- Live inspection and temporary test-control modules for Developer Mode:
--   1. Player Inspector (live telemetry + temporary attribute overrides + Reset)
--   2. Ball Physics Lab (live telemetry + 8 real test kicks + visual debug data)
--   3. AI Debugger (state, target, scores, plain-English decision reasons, pause/force/role)
--   4. Game State Inspector (clock, phase, score, set-piece, offside, isolation status)

local Match = require("src.gameplay.match.match")
local MathUtils = require("src.utilities.math_utils")
local Formatting = require("src.utilities.formatting")
local DevState = require("src.developer.dashboard.dev_state")

local DevInspectors = {}

-- All 13 editable player test attributes for the Player Inspector.
DevInspectors.EDITABLE_ATTRIBUTES = {
  { key = "speed",         label = "Speed",         attrKey = "pace",         min = 30, max = 99 },
  { key = "acceleration",  label = "Acceleration",  attrKey = "accel",        min = 30, max = 99 },
  { key = "shooting",      label = "Shooting",      attrKey = "shotPower",    min = 30, max = 99 },
  { key = "finishing",     label = "Finishing",     attrKey = "finishing",    min = 30, max = 99 },
  { key = "passing",       label = "Passing",       attrKey = "shortPass",    min = 30, max = 99 },
  { key = "ballControl",   label = "Ball Control",  attrKey = "control",      min = 30, max = 99 },
  { key = "tackling",      label = "Tackling",      attrKey = "tackle",       min = 30, max = 99 },
  { key = "interceptions", label = "Interceptions", attrKey = "intercept",    min = 30, max = 99 },
  { key = "heading",       label = "Heading",       attrKey = "heading",      min = 30, max = 99 },
  { key = "jumping",       label = "Jumping",       attrKey = "jumping",      min = 30, max = 99 },
  { key = "strength",      label = "Strength",      attrKey = "strength",     min = 30, max = 99 },
  { key = "curve",         label = "Curve",         attrKey = "curve",        min = 30, max = 99 },
  { key = "stamina",       label = "Stamina",       isStamina = true,         min = 0,  max = 100 },
}

-- All 8 Ball Physics Lab test actions.
DevInspectors.BALL_ACTIONS = {
  { id = "normal_shot",  label = "Normal Shot",    desc = "Standard driven strike toward target angle." },
  { id = "chip_shot",    label = "Chip Shot",      desc = "High lofted chip with backspin over keeper." },
  { id = "low_driven",   label = "Low Driven",     desc = "Fast, flat skimming shot with minimal lift." },
  { id = "curved_shot",  label = "Curved Shot",    desc = "Strong Magnus lateral bend around a wall." },
  { id = "lob_pass",     label = "Lob Pass",       desc = "Lofted aerial pass into space." },
  { id = "through_ball", label = "Through Ball",   desc = "Weighted ground pass leading a runner." },
  { id = "header",       label = "Header",         desc = "Aerial downward header from head height." },
  { id = "bicycle_kick", label = "Bicycle Kick",   desc = "Overhead acrobatic strike from mid-air." },
}

-- ============================================================================
-- 1. PLAYER INSPECTOR
-- ============================================================================

--- Read live telemetry for a player entity without mutating gameplay state.
--- @param match table Active Match instance.
--- @param player table Player entity.
--- @param devState table Developer Mode state.
--- @return table snapshot
function DevInspectors.inspectPlayer(match, player, devState)
  if not match or not player then return nil end
  local speed = MathUtils.vectorLength(player.vx or 0, player.vy or 0)
  local facingRad = MathUtils.angleBetween(0, 0, player.fx or 1, player.fy or 0)
  local hasBall = (match.ball and match.ball.owner == player)
  local hasOverrides = (devState and devState.playerOverrides[player] ~= nil) or false

  return {
    name = player.name or ("Player #" .. tostring(player.num or "?")),
    team = player.team,
    teamName = (match.teams and match.teams[player.team] and match.teams[player.team].name) or ("Team " .. tostring(player.team)),
    position = player.pos or player.role or "MID",
    role = player.role or "MID",
    x = player.x or 0,
    y = player.y or 0,
    vx = player.vx or 0,
    vy = player.vy or 0,
    speed = speed,
    facingDeg = MathUtils.radiansToDegrees(facingRad),
    stamina = math.floor(((player.stamina or 1) * 100) + 0.5),
    action = player.anim or player.state or "idle",
    aiState = player.aiState or (player.devAIPaused and "PAUSED (DEV)" or "active"),
    hasPossession = hasBall,
    isTemporaryModified = hasOverrides,
    attributes = player.attr or {},
  }
end

--- Apply a temporary attribute override to a player (never mutates permanent team data).
--- @param devState table Developer Mode state.
--- @param player table Player entity.
--- @param attrKey string Key inside player.attr, or "stamina".
--- @param newValue number New temporary value.
function DevInspectors.setTemporaryPlayerAttribute(devState, player, attrKey, newValue)
  if not devState or not player then return end
  local record = devState.playerOverrides[player]
  if not record then
    record = { originalAttr = {}, originalStamina = player.stamina or 1.0, overrides = {} }
    if player.attr then
      for k, v in pairs(player.attr) do record.originalAttr[k] = v end
    end
    devState.playerOverrides[player] = record
  end

  if attrKey == "stamina" then
    player.stamina = MathUtils.clamp(newValue / 100, 0, 1)
    record.overrides.stamina = newValue
  else
    player.attr = player.attr or {}
    local clamped = MathUtils.clamp(newValue, 1, 99)
    player.attr[attrKey] = clamped
    record.overrides[attrKey] = clamped
  end
end

-- ============================================================================
-- 2. BALL PHYSICS LAB
-- ============================================================================

--- Read live ball telemetry and predicted landing point.
--- @param match table Active Match instance.
--- @param devState table Developer Mode state.
--- @return table snapshot
function DevInspectors.inspectBall(match, devState)
  if not match or not match.ball then return nil end
  local b = match.ball
  local horizSpeed = MathUtils.vectorLength(b.vx or 0, b.vy or 0)
  local vertSpeed = math.abs(b.vz or 0)
  local gravity = (devState and devState.physics and devState.physics.gravity) or 520
  local landX, landY, flightTime = MathUtils.predictLandingPoint(
    b.x or 0, b.y or 0, b.z or 0, b.vx or 0, b.vy or 0, b.vz or 0, gravity
  )

  return {
    x = b.x or 0,
    y = b.y or 0,
    z = b.z or 0,
    vx = b.vx or 0,
    vy = b.vy or 0,
    vz = b.vz or 0,
    horizontalSpeed = horizSpeed,
    verticalSpeed = vertSpeed,
    spin = b.spin or 0,
    state = (b.z or 0) > 1 and "airborne" or (horizSpeed > 8 and "rolling" or "stationary"),
    possession = b.owner and (b.owner.name or ("Team " .. tostring(b.owner.team))) or "Loose",
    lastTouch = b.lastTouch and (b.lastTouch.name or ("Team " .. tostring(b.lastTouch.team))) or "None",
    collision = b.lastCollision or "None",
    predictedLandX = landX,
    predictedLandY = landY,
    flightTime = flightTime,
  }
end

--- Execute one of the 8 real Ball Physics Lab test kicks on the active Match ball.
--- @param match table Active Match instance.
--- @param devState table Developer Mode state.
--- @param actionId string One of DevInspectors.BALL_ACTIONS[].id
function DevInspectors.triggerBallAction(match, devState, actionId)
  if not match or not match.ball or not devState then return end
  local b = match.ball
  local p = devState.physics
  local rad = math.rad(p.directionDeg or 0)
  local dirX, dirY = math.cos(rad), math.sin(rad)
  local power = MathUtils.clamp(p.shotPower or 0.78, 0.1, 1.0)
  local elev = MathUtils.clamp(p.launchElevation or 0.25, 0.0, 1.0)

  b.owner = nil
  b.z = 0
  b.spin = p.spin or 0
  devState.ballTrail = {}

  if actionId == "normal_shot" then
    local spd = 340 + power * 240
    b.vx, b.vy, b.vz = dirX * spd, dirY * spd, 45 + elev * 150
    b.spin = (p.curve or 0) * 2.0
  elseif actionId == "chip_shot" then
    local spd = 210 + power * 140
    b.vx, b.vy, b.vz = dirX * spd, dirY * spd, 185 + elev * 110
    b.spin = -1.2
  elseif actionId == "low_driven" then
    local spd = 420 + power * 220
    b.vx, b.vy, b.vz = dirX * spd, dirY * spd, 14 + elev * 24
    b.spin = (p.curve or 0) * 1.2
  elseif actionId == "curved_shot" then
    local spd = 330 + power * 210
    local curveSign = (p.curve and p.curve ~= 0) and p.curve or 0.85
    b.vx, b.vy, b.vz = dirX * spd, dirY * spd, 75 + elev * 110
    b.spin = curveSign * 5.2
  elseif actionId == "lob_pass" then
    local spd = 190 + power * 150
    b.vx, b.vy, b.vz = dirX * spd, dirY * spd, 175 + elev * 95
  elseif actionId == "through_ball" then
    local spd = 250 + power * 190
    b.vx, b.vy, b.vz = dirX * spd, dirY * spd, 10
  elseif actionId == "header" then
    b.z = 26
    local spd = 280 + power * 170
    b.vx, b.vy, b.vz = dirX * spd, dirY * spd, -35 + elev * 75
  elseif actionId == "bicycle_kick" then
    b.z = 28
    local spd = 360 + power * 210
    b.vx, b.vy, b.vz = dirX * spd, dirY * spd, 85 + elev * 90
    b.spin = 2.5
  end

  devState.lastBallAction = actionId
end

-- ============================================================================
-- 3. AI DEBUGGER
-- ============================================================================

--- Inspect an AI player and produce human-readable decision reasoning and scores.
--- @param match table Active Match instance.
--- @param player table AI-controlled player entity.
--- @param devState table Developer Mode state.
--- @return table report
function DevInspectors.inspectAI(match, player, devState)
  if not match or not player then return nil end
  local b = match.ball
  local distBall = MathUtils.distance2D(player.x, player.y, b.x, b.y)
  local atkGoalX = (player.team == 1) and Match.W or 0
  local distGoal = MathUtils.distance2D(player.x, player.y, atkGoalX, Match.H * 0.5)

  local nearbyTeammates, nearbyOpponents = 0, 0
  local bestPassTeammate = nil
  local bestPassScore = -1

  for i = 1, #match.players do
    local other = match.players[i]
    if other ~= player then
      local d = MathUtils.distance2D(player.x, player.y, other.x, other.y)
      if other.team == player.team then
        if d < 180 then nearbyTeammates = nearbyTeammates + 1 end
        local otherGoalDist = MathUtils.distance2D(other.x, other.y, atkGoalX, Match.H * 0.5)
        local forwardGain = (distGoal - otherGoalDist) / 200
        local passScore = MathUtils.clamp(0.45 + forwardGain * 0.35 - (d / 600) * 0.25, 0, 1)
        if passScore > bestPassScore and d > 35 and d < 360 then
          bestPassScore = passScore
          bestPassTeammate = other
        end
      else
        if d < 140 then nearbyOpponents = nearbyOpponents + 1 end
      end
    end
  end

  -- Shooting score: higher when close to goal and under low pressure
  local shootScore = MathUtils.clamp(1.0 - (distGoal / 340) - nearbyOpponents * 0.12, 0, 1)
  local clearScore = MathUtils.clamp((nearbyOpponents * 0.35) + (distGoal > 750 and 0.35 or 0), 0, 1)

  -- Plain-English decision explanation
  local hasBall = (b.owner == player)
  local intendedAction, reason
  if player.devAIPaused then
    intendedAction = "PAUSED"
    reason = "AI paused manually in Developer Mode."
  elseif player.devForcedAction then
    intendedAction = "FORCED: " .. player.devForcedAction
    reason = "Temporary forced test action from AI Debugger."
  elseif hasBall then
    if shootScore >= 0.55 then
      intendedAction = "Shoot"
      reason = string.format("Shooting because player is in a favourable scoring position (score %.2f, %.0fpx from goal).", shootScore, distGoal)
    elseif clearScore >= 0.65 then
      intendedAction = "Clear"
      reason = string.format("Clearing because player is under pressure (%d nearby opponents, deep in own half).", nearbyOpponents)
    elseif bestPassTeammate and bestPassScore >= 0.50 then
      intendedAction = "Pass"
      reason = string.format("Passing because teammate %s has a better forward position (pass score %.2f).", bestPassTeammate.name or "teammate", bestPassScore)
    else
      intendedAction = "Dribble"
      reason = "Advancing with the ball into open space while evaluating passing lanes."
    end
  else
    if distBall < 120 then
      intendedAction = "Press / Track Ball"
      reason = string.format("Closing down the ball carrier (%.0fpx away) to win possession.", distBall)
    elseif b.owner and b.owner.team == player.team then
      intendedAction = "Support Run"
      reason = "Moving into space to receive a pass or through ball."
    else
      intendedAction = "Defensive Shape"
      reason = string.format("Holding %s tactical zone and tracking nearby attacking threats (%d opponents).", player.role or "MID", nearbyOpponents)
    end
  end

  local targetX = player.tx or b.x
  local targetY = player.ty or b.y
  return {
    name = player.name or ("Player #" .. tostring(player.num or "?")),
    team = player.team,
    tacticalRole = player.role or "MID",
    aiState = player.devAIPaused and "PAUSED" or (player.aiState or intendedAction),
    intendedAction = intendedAction,
    reason = reason,
    targetX = targetX,
    targetY = targetY,
    distanceToTarget = MathUtils.distance2D(player.x, player.y, targetX, targetY),
    distanceToBall = distBall,
    nearbyTeammates = nearbyTeammates,
    nearbyOpponents = nearbyOpponents,
    scores = {
      shoot = shootScore,
      pass = math.max(0, bestPassScore),
      clear = clearScore,
    },
    isPaused = player.devAIPaused == true,
    forcedAction = player.devForcedAction,
  }
end

--- Temporarily pause or resume an AI player without corrupting the AI state machine.
function DevInspectors.setAIPaused(devState, player, paused)
  if not devState or not player then return end
  devState.aiOverrides[player] = devState.aiOverrides[player] or { originalRole = player.role }
  devState.aiOverrides[player].paused = paused
  player.devAIPaused = paused and true or nil
end

--- Temporarily force an AI action for testing (cleared on Reset AI State).
function DevInspectors.forceAIAction(devState, player, actionName)
  if not devState or not player then return end
  devState.aiOverrides[player] = devState.aiOverrides[player] or { originalRole = player.role }
  devState.aiOverrides[player].forcedAction = actionName
  player.devForcedAction = actionName
end

--- Temporarily change an AI player's tactical role (DEF / MID / FWD).
function DevInspectors.setAIRole(devState, player, newRole)
  if not devState or not player then return end
  devState.aiOverrides[player] = devState.aiOverrides[player] or { originalRole = player.role }
  devState.aiOverrides[player].role = newRole
  player.role = newRole
end

-- ============================================================================
-- 4. GAME STATE INSPECTOR
-- ============================================================================

--- Produce a concise snapshot of the live Match / Game State.
function DevInspectors.inspectGameState(match, devState)
  if not match then
    return {
      status = "No active match",
      isIsolatedDevScenario = true,
    }
  end
  return {
    phase = match.phase or "unknown",
    clock = Formatting.formatClock(match.clock or 0),
    half = match.half or 1,
    score = string.format("%d - %d", (match.score and match.score[1]) or 0, (match.score and match.score[2]) or 0),
    scenarioId = match.devScenarioId or "live",
    isIsolatedDevScenario = match.isDevScenario == true,
    activePlayers = match.players and #match.players or 0,
    setPiece = (match.setPiece and match.setPiece.kind) or "None",
    weather = match.weather or "sunny",
    stadium = match.stadium or "arena",
    offsideActive = match.offsideSnap ~= nil,
  }
end

return DevInspectors
