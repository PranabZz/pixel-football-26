-- src/ai/scenarios/goalkeeper/goalkeeper_decisions.lua
-- Responsibility: Goalkeeper AI scenario decisions (position, dive, claim, distribute).
-- Owns: High-level goalkeeper tactical selection.
-- Dependencies: src/physics/distance/distance.lua

local Distance = require("src.physics.distance.distance")

local GoalkeeperDecisions = {}

--- Evaluate goalkeeper decision based on ball proximity and speed.
function GoalkeeperDecisions.evaluate(match, gk)
  if match.ball.owner == gk then
    return { action = "distribute", score = 0.90, reason = "Goalkeeper holds ball — distribute to open teammate." }
  end
  local distBall = Distance.between2D(gk.x, gk.y, match.ball.x, match.ball.y)
  if distBall < 150 then
    return { action = "intercept_or_dive", score = 0.85, reason = "Shot or threat inside penalty area — react to ball." }
  end
  return { action = "hold_goal_line", score = 0.70, reason = "Narrowing angle on the goal line." }
end

return GoalkeeperDecisions
