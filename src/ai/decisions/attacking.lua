-- ai/decisions/attacking.lua — On-ball attacking movement: dribble direction.
-- Installed into the shared AI table (src/ai/core/player_ai.lua); call through AI.<name>.

local Vec = require("src.physics.vectors.vector2d")
local norm = Vec.normalize

local AttackingAI = {}

function AttackingAI.install(AI)

--------------------------------------------------------------------------------
-- 5. DYNAMIC POSITIONING + ROLE CONTROLLER + UTILITY DEFENSIVE/ATTACKING AI
--------------------------------------------------------------------------------
function AI.dribbleVector(match, p)
  local gx = match:oppGoalX(p.team)
  local ux, uy = norm(gx - p.x, match.H / 2 - p.y)
  for _, opp in ipairs(match.players) do
    if not opp.dismissed and opp.team ~= p.team then
      local dx, dy, d = norm(p.x - opp.x, p.y - opp.y)
      if d > 1 and d < 76 then
        local w = ((1 - d / 76) ^ 2) * 1.65
        ux, uy = ux + dx * w, uy + dy * w
      end
    end
  end
  if p.y < 42 then uy = uy + 0.65 end
  if p.y > match.H - 42 then uy = uy - 0.65 end
  local nx, ny = norm(ux, uy)
  return nx, ny
end

end

return AttackingAI
