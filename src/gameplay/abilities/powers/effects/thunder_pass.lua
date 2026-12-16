-- powers/effects/thunder_pass.lua — THUNDER PASS: the midfield specialist drives a fast, low pass into the
-- best-placed team-mate ahead, leading the run. A real pass on the normal ball: it can be intercepted.
local C = require("src.gameplay.abilities.powers.catalog")
local Pitch = require("src.gameplay.match.pitch")
local Vec = require("src.physics.vectors.vector2d")
local clamp = require("src.physics.interpolation.interpolation").clamp

local E = {}

local function passer(match, team, p)
  if p and match.ball.owner == p and p.team == team and not p.dismissed then return p end
end

local function target(match, p, def)
  local q = match:bestPassTarget(p, true, def.reach)
  if q and (q.x - p.x) * match:atkDir(p.team) > 24 then return q end
end

function E.blocked(match, team, slot, p)
  if not passer(match, team, p) then return "SPECIALIST NEEDS THE BALL" end
  if not target(match, p, slot.def) then return "NO TEAM-MATE AHEAD" end
  return nil
end

function E.activate(match, team, slot, p)
  p = passer(match, team, p)
  local q = p and target(match, p, slot.def)
  if not q then return nil end
  local def = slot.def
  local e = C.effectiveness(def, slot.level)
  local spd = C.scale(def.speed, e)
  local lead = C.scale(def.lead, e)
  local tx = clamp(q.x + (q.vx or 0) * lead + match:atkDir(team) * 10, 8, Pitch.W - 8)
  local ty = clamp(q.y + (q.vy or 0) * lead, 8, Pitch.H - 8)
  local dx, dy = Vec.normalize(tx - p.x, ty - p.y)
  p.dirx, p.diry = dx, dy
  p.state, p.t, p.struck, p.kickAnim = "kick", 0, true, "pass"
  p.noPickup = 0.4
  local b = match.ball
  b.owner, b.lastTouch, b.passFrom = nil, p, p
  b.passTarget, b.passTargetX, b.passTargetY = q, tx, ty
  b.x, b.y, b.z = p.x + dx * 8, p.y + dy * 8, 2
  b.vx, b.vy, b.vz, b.spin = dx * spd, dy * spd, 40, 0
  b.powerShot, b.powerKickGoal, b.specialShot, b.spinnerCurve = false, false, nil, nil
  match.stats[team].passes = match.stats[team].passes + 1
  match:queueAudio("through", 0.9, p)
  match:say((team == 1 and "THUNDER PASS! LV %d" or "OPPONENT THUNDER PASS! LV %d"):format(slot.level), 1.6)
  return { target = q }
end

-- completed (a team-mate controls it) / intercepted (an opponent does, or it dies).
function E.resolve(match, team, live)
  local o = match.ball.owner
  if o and o ~= live.actor then return (o.team == team) and "completed" or "intercepted" end
  if match.phase ~= "play" or live.t > 3 then return "intercepted" end
  return nil
end

return E
