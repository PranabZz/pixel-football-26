-- ai/decisions/defending.lua — Pressing and tackling decisions: when to challenge the carrier.
-- Installed into the shared AI table (src/ai/core/player_ai.lua); call through AI.<name>.

local Attr = require("src.gameplay.players.attributes.attributes")
local Str = require("src.ai.core.strengths")
local clamp = require("src.physics.interpolation.interpolation").clamp
local Vec = require("src.physics.vectors.vector2d")
local dist = Vec.distance

local DefendingAI = {}

function DefendingAI.install(AI)

-- Risk-aware defensive tackle utility (don't lunge recklessly if last defender without cover!)
function AI.shouldChallenge(match, p, o, df, tac, dt)
  local d = dist(p, o)
  if d > 36 or p.slideCool > 0 or (p.beatenT or 0) > 0 then return nil end
  -- A clean skill move in progress: poor readers hold off (no blind lunges); good ones may time it.
  if o.skill and o.skill.clean and math.random() > Attr.readSkill(p) * 0.6 then return nil end
  -- Check if we have defensive cover behind us
  local atk = match:atkDir(p.team)
  local hasCover = false
  for slot = 2, 11 do
    local mate = match:get(p.team, slot)
    if mate and mate ~= p and dist(mate, p) < 120 then
      if (atk > 0 and mate.x < p.x - 10) or (atk < 0 and mate.x > p.x + 10) then
        hasCover = true; break
      end
    end
  end
  local riskMul = hasCover and 1.15 or 0.62 -- more patient when last defender without cover!
  local iq = df.iq or 1.0
  local attrs = p.attrs
  local tklStat = (attrs and attrs.tackling) or (50 + (p.def or 2) * 8)
  local defRoleMul = (p.role == "DEF" and 1.04) or (p.role == "MID" and 0.95) or (tklStat >= 65 and 0.85 or 0.55)
  local statMul = clamp(0.75 + (tklStat - 40) * 0.007, 0.70, 1.08)
    * (0.88 + Str.skill(attrs and attrs.aggression) * 0.24) -- aggressive players commit sooner
  if d < 23 then
    if math.random() < dt * (1.6 + 0.35 * p.def) * tac.tackleAgg * df.tackle * riskMul * iq * defRoleMul * statMul then
      return "stand"
    end
  elseif d < 35 and hasCover then
    if math.random() < dt * (0.55 + 0.18 * p.def) * tac.tackleAgg * df.tackle * iq * defRoleMul * statMul then
      return "slide"
    end
  end
  return nil
end

end

return DefendingAI
