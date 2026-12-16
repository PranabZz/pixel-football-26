-- powers/effects/phantom_curve.lua — PHANTOM CURVE: the attack specialist bends a shot wide of the
-- defenders and back towards the far post. The swing is a scripted curve; for the last stretch the ball is
-- handed back to normal physics (keeper, frame, blocks), so it can always be saved. Numbers in catalog.lua.
local C = require("src.gameplay.abilities.powers.catalog")
local Pitch = require("src.gameplay.match.pitch")
local Vec = require("src.physics.vectors.vector2d")
local clamp = require("src.physics.interpolation.interpolation").clamp
local PowerShot = require("src.gameplay.abilities.powers.effects.power_shot")

local E = {}
local RELEASE_U = 0.80   -- share of the curve that is scripted; the rest is free flight

function E.blocked(match, team, slot, p)
  if not PowerShot.shooter(match, team, p) then return "SPECIALIST NEEDS THE BALL" end
  local gx = match:oppGoalX(team)
  if Vec.length(gx - p.x, Pitch.H / 2 - p.y) > slot.def.range then return "TOO FAR FROM GOAL" end
  return nil
end

function E.activate(match, team, slot, p)
  p = PowerShot.shooter(match, team, p)
  if not p then return nil end
  local def, W, H = slot.def, Pitch.W, Pitch.H
  local e = C.effectiveness(def, slot.level)
  local gx, atk = match:oppGoalX(team), match:atkDir(team)
  local side = (p.y < H / 2) and 1 or -1                       -- far post from the shooter
  local ty = H / 2 + side * (Pitch.GOAL_HALF - 10) + (math.random() * 2 - 1) * C.scale(def.aimError, e)
  local dx, dy, distGoal = Vec.normalize(gx - p.x, ty - p.y)
  local perpX, perpY = -dy, dx
  local testY = (p.y + ty) * 0.5 + perpY * 140
  local curveDir = (testY < 34 or testY > H - 34) and -1 or 1  -- swing towards the open side of the pitch
  local bow = distGoal * C.scale(def.bow, e)
  local x0, y0 = p.x + dx * 8, p.y + dy * 8
  local x2 = gx + atk * 4
  local x1 = clamp(x0 + (x2 - x0) * 0.44 + perpX * curveDir * bow, 28, W - 28)
  local y1 = clamp(y0 + (ty - y0) * 0.44 + perpY * curveDir * bow, 26, H - 26)
  local ldx, ldy = Vec.normalize(x1 - x0, y1 - y0)
  local dur = clamp(distGoal / 300, 0.8, 1.6) * C.scale(def.flight, e) / 1.3

  p.dirx, p.diry = ldx, ldy
  p.state, p.t, p.struck, p.kickAnim = "kick", 0, true, "lob"
  p.noPickup = 0.55
  local b = match.ball
  b.owner, b.lastTouch, b.passFrom = nil, p, nil
  b.x, b.y, b.z = x0, y0, 8
  b.vx, b.vy, b.vz, b.spin = ldx * 420, ldy * 420, 110, curveDir * 6.5
  b.powerShot, b.powerKickGoal, b.powerKickTeam = false, false, team
  b.specialShot = "spinner"
  b.spinnerCurve = { x0 = x0, y0 = y0, z0 = 8, x1 = x1, y1 = y1, x2 = x2, y2 = ty, z2 = Pitch.GOAL_H - 8,
    peakZ = math.max(Pitch.GOAL_H + 10, 42), t = 0, dur = dur, dir = curveDir, releaseU = RELEASE_U }
  b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil
  match.stats[team].shots = match.stats[team].shots + 1
  match.powerKickCinematic, match.powerKicker, match.specialShotKind = 0.90, p, "spinner"
  match.powerKickAudio = "spinner"
  match:say((team == 1 and "PHANTOM CURVE! LV %d" or "OPPONENT PHANTOM CURVE! LV %d"):format(slot.level), 1.8)
  return { shooter = p, scoreAt = match.score[team] }
end

E.resolve = PowerShot.resolve

return E
