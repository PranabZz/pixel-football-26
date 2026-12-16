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

-- Values only run once match:powerBlocked passed, so the specialist is on the pitch, READY and meets the
-- power's own conditions (e.g. has the ball). They judge whether NOW is a meaningful moment.

-- Power Shot: worth it when the specialist has a real chance (xG) the extra pace and accuracy improve.
function VALUE.power_shot(match, team, slot, p)
  local xg = AI.shotXG(match, p.x, p.y, team)
  local e = C.effectiveness(slot.def, slot.level)
  return clamp(xg * (0.75 + 0.6 * e), 0, 1), ("xG %.2f eff %.2f"):format(xg, e)
end

-- Phantom Curve: a decent angle but a crowded lane is where bending around the wall pays off.
function VALUE.phantom_curve(match, team, slot, p)
  local xg = AI.shotXG(match, p.x, p.y, team)
  local _, ed = match:nearestEnemy(p)
  local crowd = clamp((70 - ed) / 50, 0, 1)
  local e = C.effectiveness(slot.def, slot.level)
  return clamp(xg * (0.7 + 0.5 * e) + crowd * 0.18, 0, 1), ("xG %.2f crowd %.2f"):format(xg, crowd)
end

-- Thunder Pass: a forward team-mate in space far enough ahead to turn a pass into an attack.
function VALUE.thunder_pass(match, team, slot, p)
  local q = match:bestPassTarget(p, true, slot.def.reach)
  if not q then return 0, "no target" end
  local atk = match:atkDir(team)
  local gain = (q.x - p.x) * atk
  local _, space = match:nearestEnemy(q)
  local toGoal = math.abs(match:oppGoalX(team) - q.x)
  local v = clamp(gain / 260, 0, 1) * 0.45 + clamp(space / 80, 0, 1) * 0.3 + clamp((560 - toGoal) / 400, 0, 1) * 0.35
  return clamp(v, 0, 1), ("gain %d space %d"):format(gain, space)
end

-- Freeze Field: opponents attacking near our goal and close to the specialist; more of them = better.
function VALUE.freeze_field(match, team, slot, p)
  local o = match.ball.owner
  if not o or o.team == team then return 0, "no opponent ball" end
  local danger = clamp((520 - math.abs(match:ownGoalX(team) - o.x)) / 360, 0, 1)
  local near = math.sqrt((o.x - p.x) ^ 2 + (o.y - p.y) ^ 2)
  local press = clamp((160 - near) / 120, 0, 1)
  return clamp(danger * 0.6 + press * 0.45, 0, 1), ("danger %.2f press %.2f"):format(danger, press)
end

-- Returns chosenId|nil, debug list { {id, value, threshold, blocked, note} }.
function AI.choosePower(match, team, diffKey, persona, roll)
  local skill = C.AI_SKILL[diffKey] or C.AI_SKILL.normal
  local weights = C.PERSONALITIES[persona] or C.PERSONALITIES.champions
  local diff = match.score[team] - match.score[3 - team]
  local minute = match:minute()
  local best, bestMargin, debug = nil, 0, {}
  for _, slot in ipairs((match.powers and match.powers[team]) or {}) do
    local rec = { id = slot.id, role = slot.role, value = 0, threshold = skill.threshold }
    rec.blocked = match:powerBlocked(team, slot.id)
    if not rec.blocked and VALUE[slot.id] then
      local v, note = VALUE[slot.id](match, team, slot, match:specialistPlayer(team, slot))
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
