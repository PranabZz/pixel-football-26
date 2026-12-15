-- powers/effects/power_shot.lua — POWER SHOT: a real, saveable rising strike from the carrier.
-- Uses the normal ball (same physics, goal frame, keeper and defender blocks); only launch speed, aim
-- spread and height scale with level. Never forces a goal. Numbers live in catalog.lua.
local C = require("src.gameplay.abilities.powers.catalog")
local Pitch = require("src.gameplay.match.pitch")
local Vec = require("src.physics.vectors.vector2d")
local clamp = require("src.physics.interpolation.interpolation").clamp

local E = {}
local GRAVITY = 560   -- launch maths only (the ball's own physics does the flight)

local function carrier(match, team)
  local p = match.ball.owner
  if p and p.team == team and p.role ~= "GK" and not p.dismissed then return p end
end

function E.blocked(match, team, slot)
  local p = carrier(match, team)
  if not p then return "KEEP POSSESSION TO USE" end
  local def = slot.def
  if (match.powerBuild[team] or 0) < def.buildPasses then
    return ("BUILD-UP %d/%d PASSES"):format(match.powerBuild[team] or 0, def.buildPasses)
  end
  local gx = match:oppGoalX(team)
  if Vec.length(gx - p.x, Pitch.H / 2 - p.y) > def.range then return "TOO FAR FROM GOAL" end
  return nil
end

function E.activate(match, team, slot)
  local p = carrier(match, team)
  if not p then return nil end
  local def = slot.def
  local e = C.effectiveness(def, slot.level)
  local H = Pitch.H
  local gx = match:oppGoalX(team)
  -- Aim at the corner away from the keeper; spread shrinks with level.
  local keeper
  for _, q in ipairs(match.players) do
    if q.team ~= team and q.role == "GK" and not q.dismissed then keeper = q end
  end
  local side = (keeper and keeper.y > H / 2) and -1 or 1
  if not keeper then side = (p.y < H / 2) and 1 or -1 end
  -- Aim just inside the far post (post + ball radius ~ 8 px); the keeper must dive for it.
  local ty = H / 2 + side * (Pitch.GOAL_HALF - 12)
  local dx, dy, distGoal = Vec.normalize(gx - p.x, ty - p.y)
  local err = (math.random() * 2 - 1) * C.scale(def.aimError, e)
  local c, s = math.cos(err), math.sin(err)
  dx, dy = dx * c - dy * s, dx * s + dy * c
  local spd = C.scale(def.speed, e)
  local tz = C.scale(def.lift, e)
  local x0, y0, z0 = p.x + dx * 8, p.y + dy * 8, 8
  local flightT = clamp(distGoal / spd, 0.25, 1.45)
  -- A driven shot: apex never far above the bar (no looping lob that dips under it).
  local maxVz = math.sqrt(2 * GRAVITY * (Pitch.GOAL_H + 6 - z0))
  local vz = clamp((tz - z0 + 0.5 * GRAVITY * flightT * flightT) / flightT, 30, maxVz)

  p.dirx, p.diry = dx, dy
  p.state, p.t, p.struck, p.kickAnim = "kick", 0, true, "kick"
  p.noPickup = 0.55
  local b = match.ball
  b.owner, b.lastTouch, b.passFrom = nil, p, nil
  b.x, b.y, b.z = x0, y0, z0
  b.vx, b.vy, b.vz, b.spin = dx * spd, dy * spd, vz, 0
  b.powerShot, b.powerKickGoal, b.powerKickTeam = true, false, team
  b.specialShot, b.spinnerCurve = "power", nil
  b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil
  match.stats[team].shots = match.stats[team].shots + 1
  match.powerKickCinematic, match.powerKicker, match.specialShotKind = 0.85, p, "power"
  match.powerKickAudio = "power"
  match:say((team == 1 and "POWER SHOT! LV %d" or "OPPONENT POWER SHOT! LV %d"):format(slot.level), 1.8)
  return { shooter = p, scoreAt = match.score[team] }
end

-- goal / onTarget (keeper stopped it) / blocked (outfield block) / missed.
function E.resolve(match, team, live)
  if match.score[team] > live.scoreAt then return "goal" end
  local b = match.ball
  local toucher = b.owner or b.lastTouch
  if toucher and toucher.team ~= team then return (toucher.role == "GK") and "onTarget" or "blocked" end
  if b.owner or match.phase ~= "play" or live.t > 4 then return "missed" end
  return nil
end

return E
