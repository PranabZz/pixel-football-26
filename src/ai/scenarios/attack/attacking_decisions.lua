-- src/ai/scenarios/attack/attacking_decisions.lua
-- Responsibility: Attacking AI scenario decisions (shoot, pass, through-ball, dribble, support run).
-- Owns: Evaluating attacking options and returning an action recommendation.
-- Does NOT own: Executing kicks or moving the ball (delegated to src/gameplay/ball/*).
-- Dependencies: src/physics/distance/distance.lua, src/physics/interpolation/interpolation.lua

local Distance      = require("src.physics.distance.distance")
local Interpolation = require("src.physics.interpolation.interpolation")

local AttackingDecisions = {}

--- Evaluate the best attacking action for a player whose team has possession.
--- @param match table Active Match instance.
--- @param player table AI-controlled player entity.
--- @return table decision { action, score, reason }
function AttackingDecisions.evaluate(match, player)
  local goalX = (player.team == 1) and (match.W or 1120) or 0
  local goalY = (match.H or 700) * 0.5
  local distToGoal = Distance.between2D(player.x, player.y, goalX, goalY)

  if match.ball and match.ball.owner == player then
    local shootScore = Interpolation.clamp(1.0 - (distToGoal / 340), 0, 1)
    if shootScore >= 0.55 then
      return { action = "shoot", score = shootScore, reason = "In favourable scoring range." }
    end
    return { action = "pass_or_dribble", score = 0.60, reason = "Progressing attack and scanning passing lanes." }
  end

  return { action = "support_run", score = 0.55, reason = "Making a forward support run into open space." }
end

return AttackingDecisions
