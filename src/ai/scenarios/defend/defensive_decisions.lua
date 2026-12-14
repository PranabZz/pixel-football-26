-- src/ai/scenarios/defend/defensive_decisions.lua
-- Responsibility: Defensive AI scenario decisions (press, mark, intercept, hold shape).
-- Owns: Choosing defensive assignments when the opponent holds possession.
-- Does NOT own: Tackle collision physics (delegated to src/gameplay/match/match.lua).
-- Dependencies: src/physics/distance/distance.lua

local Distance = require("src.physics.distance.distance")

local DefensiveDecisions = {}

--- Evaluate the best defensive action for an AI player out of possession.
function DefensiveDecisions.evaluate(match, player)
  local distBall = Distance.between2D(player.x, player.y, match.ball.x, match.ball.y)
  if distBall < 120 then
    return { action = "press", score = 0.85, reason = "Closest defender closing down ball carrier." }
  end
  return { action = "hold_shape", score = 0.60, reason = "Holding defensive zone and tracking runners." }
end

return DefensiveDecisions
