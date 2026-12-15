-- ai/decisions/powers.lua — When should an AI team use one of its equipped powers?
-- Decides only: returns a power id (or nil) plus a debug record. The match executes it through the same
-- match:usePower(team, id) a human uses, with the same cooldowns, uses and conditions.
-- Difficulty changes decision quality (thinking rate, threshold, mistakes, saving the last use);
-- personality changes preference weights. Neither changes power strength.
local C = require("src.gameplay.abilities.powers.catalog")
local clamp = require("src.physics.interpolation.interpolation").clamp

local PowersAI = {}

function PowersAI.install(AI)

-- Situation value (0..1) of using `slot` now, per power. Unknown powers score 0 (never used).
local VALUE = {}

-- Power Shot: worth it when the carrier has a real chance (xG) the extra pace and accuracy improve.
function VALUE.power_shot(match, team, slot)
  local p = match.ball.owner
  local xg = AI.shotXG(match, p.x, p.y, team)
  local e = C.effectiveness(slot.def, slot.level)
  return clamp(xg * (0.75 + 0.6 * e), 0, 1), ("xG %.2f eff %.2f"):format(xg, e)
end

-- Returns chosenId|nil, debug list { {id, value, threshold, blocked, note} }.
function AI.choosePower(match, team, diffKey, persona, roll)
  local skill = C.AI_SKILL[diffKey] or C.AI_SKILL.normal
  local weights = C.PERSONALITIES[persona] or C.PERSONALITIES.champions
  local diff = match.score[team] - match.score[3 - team]
  local minute = match:minute()
  local best, bestMargin, debug = nil, 0, {}
  for _, slot in ipairs((match.powers and match.powers[team]) or {}) do
    local rec = { id = slot.id, value = 0, threshold = skill.threshold }
    rec.blocked = match:powerBlocked(team, slot.id)
    if not rec.blocked and VALUE[slot.id] then
      local v, note = VALUE[slot.id](match, team, slot)
      rec.value, rec.note = v * (weights[slot.def.category] or 1), note
      local th = skill.threshold
      if diff < 0 and minute >= 70 then th = th * 0.8 end         -- chasing the game late: take chances
      if diff >= 2 then th = th * 1.2 end                          -- comfortably ahead: keep powers back
      local left = slot.def.maxUses and (slot.def.maxUses - slot.uses) or 99
      if skill.saveLastUse and left == 1 and diff >= 0 and minute < 75 then th = th + 0.1 end
      rec.threshold = th
      local margin = rec.value - th
      if (roll or math.random)() < skill.mistake then margin = -margin end  -- misjudged chance
      if margin > bestMargin then best, bestMargin = slot.id, margin end
    end
    debug[#debug + 1] = rec
  end
  return best, debug
end

end

return PowersAI
