-- ai/decisions/match_awareness.lua — Reading the game: possession context, transitions, and adapting to the opponent's habits.
-- Installed into the shared AI table (src/ai/core/player_ai.lua); call through AI.<name>.

local clamp = require("src.physics.interpolation.interpolation").clamp

local MatchAwarenessAI = {}

function MatchAwarenessAI.install(AI)

--------------------------------------------------------------------------------
-- 2. OPPONENT ADAPTATION SYSTEM (observable patterns only, decays over time)
--------------------------------------------------------------------------------
local function ensureAdapt(match, team)
  match.adapt = match.adapt or {}
  if not match.adapt[team] then
    match.adapt[team] = { leftWing = 0, rightWing = 0, throughBalls = 0, longShots = 0, cutInside = 0 }
  end
  return match.adapt[team]
end

-- Record an observable opponent attacking pattern so `defTeam` adapts realistically
function AI.recordPattern(match, defTeam, kind, amount)
  local a = ensureAdapt(match, defTeam)
  if a[kind] ~= nil then
    a[kind] = clamp(a[kind] + (amount or 0.35), 0, 1.0)
  end
end

function AI.decayAdaptation(match, dt)
  if not match.adapt then return end
  for _, a in pairs(match.adapt) do
    for k, v in pairs(a) do
      a[k] = math.max(0, v - dt * 0.022) -- gentle ~45s decay so adaptation never permanently locks strategies
    end
  end
end

-- Updates TacticalMatchContext for both teams:
--   - Possession phase & transition timers (attack -> defense recovery, defense -> attack spread)
--   - Coordinated Defensive Line X (GK-aware: NEVER retreats into 6-yard box!)
--   - Observable opponent wing/backpass tracking
function AI.updateContext(match, dt)
  AI.decayAdaptation(match, dt)
  local b = match.ball
  local W, H = match.W, match.H
  match.tactCtx = match.tactCtx or {}

  -- Track ball backward movement (when opponent passes backwards -> defenders step up!)
  local prevBx = match._prevBallX or b.x
  local ballDx = (b.x - prevBx) / math.max(1e-3, dt)
  match._prevBallX = b.x

  local possTeam = (b.owner and b.owner.team) or (b.lastTouch and b.lastTouch.team) or 0
  if possTeam ~= (match._lastPossTeam or 0) and possTeam ~= 0 then
    match._lastPossTeam = possTeam
    match._transT = 2.2 -- 2.2s tactical transition window!
  end
  match._transT = math.max(0, (match._transT or 0) - dt)

  -- Observe wing pressure for Opponent Adaptation
  if b.owner then
    local defTeam = 3 - b.owner.team
    local atk = match:atkDir(b.owner.team)
    local inOppHalf = (atk > 0 and b.x > W * 0.56) or (atk < 0 and b.x < W * 0.44)
    if inOppHalf then
      if b.y < H * 0.24 then AI.recordPattern(match, defTeam, "leftWing", dt * 0.14)
      elseif b.y > H * 0.76 then AI.recordPattern(match, defTeam, "rightWing", dt * 0.14) end
    end
  end

  for team = 1, 2 do
    local graph = AI.computeShapeGraph(match, team)
    local atk = match:atkDir(team)
    local ownX = match:ownGoalX(team)
    local tac = match:tacticOf(team)
    local adapt = ensureAdapt(match, team)
    local hasBall = (possTeam == team)

    -- Compute coordinated Defensive Line X relative to ball, tactic, and GK protection floor!
    local ballProg = (atk > 0) and (b.x / W) or (1 - b.x / W) -- 0 = own goal, 1 = opp goal
    local baseDepth = 0.08 + tac.defLine * 0.26 - adapt.throughBalls * 0.055
    local desiredProg = baseDepth + ballProg * (hasBall and 0.48 or 0.46)
    -- When opponent passes backwards (ball moving away from our goal), defenders step up!
    local oppBackPass = (not hasBall) and ((atk > 0 and ballDx > 45) or (atk < 0 and ballDx < -45))
    if oppBackPass then desiredProg = desiredProg + 0.05 end
    desiredProg = clamp(desiredProg, 0.08, hasBall and 0.56 or 0.46)

    -- STRICT GK-AWARE FLOOR: Defenders NEVER retreat inside the 6-yard box / crowd the GK!
    local gk = match:get(team, 1)
    local gkBuffer = 68 -- minimum distance ahead of own goal line
    local lineX
    if atk > 0 then
      lineX = math.max(ownX + gkBuffer, gk and (gk.x + 44) or gkBuffer, desiredProg * W)
    else
      lineX = math.min(ownX - gkBuffer, gk and (gk.x - 44) or (W - gkBuffer), (1 - desiredProg) * W)
    end

    match.tactCtx[team] = {
      hasBall = hasBall,
      inTransition = (match._transT or 0) > 0,
      defLineX = lineX,
      oppOffsideX = AI.offsideLineX(match, 3 - team),
      ballProg = ballProg,
      oppBackPass = oppBackPass,
      adapt = adapt,
      graph = graph,
    }
  end
end

end

return MatchAwarenessAI
