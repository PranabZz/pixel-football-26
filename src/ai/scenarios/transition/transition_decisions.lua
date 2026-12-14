-- src/ai/scenarios/transition/transition_decisions.lua
-- Responsibility: Transition AI scenario decisions (counter-attack vs defensive recovery).
-- Owns: Immediate post-turnover tactical behavior when the ball is loose or possession just changed.
-- Dependencies: src/physics/distance/distance.lua

local Distance = require("src.physics.distance.distance")

local TransitionDecisions = {}

--- Evaluate transition behavior during loose-ball or turnover moments.
function TransitionDecisions.evaluate(match, player)
  local distBall = Distance.between2D(player.x, player.y, match.ball.x, match.ball.y)
  if distBall < 140 then
    return { action = "contest_loose_ball", score = 0.88, reason = "Sprinting to win loose ball in transition." }
  end
  return { action = "recover_shape", score = 0.65, reason = "Transitioning back into compact team shape." }
end

return TransitionDecisions
