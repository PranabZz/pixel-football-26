-- powers/effects/freeze_field.lua — FREEZE FIELD: an icy pulse around the defence specialist slows every
-- opponent inside the radius for a few seconds (slows, never stops). Movement reads p.slowT / p.slowMul.
local C = require("src.gameplay.abilities.powers.catalog")
local Vec = require("src.physics.vectors.vector2d")

local E = {}

local function inRange(match, team, p, r)
  local out = {}
  for _, q in ipairs(match.players) do
    if q.team ~= team and not q.dismissed and q.role ~= "GK" and Vec.length(q.x - p.x, q.y - p.y) <= r then
      out[#out + 1] = q
    end
  end
  return out
end

function E.blocked(match, team, slot, p)
  local r = C.scale(slot.def.radius, C.effectiveness(slot.def, slot.level))
  if #inRange(match, team, p, r) == 0 then return "NO OPPONENT CLOSE" end
  return nil
end

function E.activate(match, team, slot, p)
  local def = slot.def
  local e = C.effectiveness(def, slot.level)
  local r, dur, mul = C.scale(def.radius, e), C.scale(def.duration, e), C.scale(def.slow, e)
  local hit = inRange(match, team, p, r)
  if #hit == 0 then return nil end
  for _, q in ipairs(hit) do q.slowT, q.slowMul = dur, mul end
  match.freezeFieldFx = { x = p.x, y = p.y, r = r, t = 0, dur = dur, team = team }
  match:queueAudio("freezer", 0.7, p); match:queueAudio("ice", 0.5, p)
  match:say((team == 1 and "FREEZE FIELD! LV %d" or "OPPONENT FREEZE FIELD! LV %d"):format(slot.level), 1.6)
  return { dur = dur, count = #hit }
end

-- regain (team wins the ball while they are slowed) / slowed (it ran out).
function E.resolve(match, team, live, dt)
  local o = match.ball.owner
  if o and o.team == team and live.t > 0.1 then return "regain" end
  if live.t >= live.dur then return "slowed" end
  return nil
end

return E
