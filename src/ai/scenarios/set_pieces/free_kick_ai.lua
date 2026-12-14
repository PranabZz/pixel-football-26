-- src/ai/scenarios/set_pieces/free_kick_ai.lua
-- Responsibility: Free-kick AI scenario decisions (direct shot vs cross vs short layoff).
-- Owns: Tactical choice for AI free-kick takers based on distance and angle to goal.
-- Does NOT own: Free-kick ball setup/execution (src/gameplay/set_pieces/free_kicks/free_kick.lua).
-- Dependencies: src/physics/distance/distance.lua

local Distance = require("src.physics.distance.distance")

local FreeKickAI = {}

--- Choose an AI free-kick plan based on ball coordinates relative to goal.
function FreeKickAI.evaluate(match, attackingTeam)
  local goalX = (attackingTeam == 1) and (match.W or 1120) or 0
  local goalY = (match.H or 700) * 0.5
  local dist = Distance.between2D(match.ball.x, match.ball.y, goalX, goalY)
  local wideOffset = math.abs(match.ball.y - goalY)

  if dist <= 310 and wideOffset <= 150 then
    return { action = "direct_shot", reason = "Central shooting range — attempt curved strike over wall." }
  elseif wideOffset > 150 and dist <= 420 then
    return { action = "cross", reason = "Wide angle — deliver inswinging cross into box threats." }
  else
    return { action = "short_pass", reason = "Long range — play short to retain possession." }
  end
end

return FreeKickAI
