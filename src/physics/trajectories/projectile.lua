-- src/physics/trajectories/projectile.lua
-- Responsibility: Shared 3D ballistic projectile & Magnus-curve mathematics.
-- Owns: Flight time, landing prediction, and Magnus lateral acceleration formula.
-- Does NOT own: Ball state, shot selection, or rendering.
-- Dependencies: src/physics/vectors/vector2d.lua

local Vector2D = require("src.physics.vectors.vector2d")

local Projectile = {}

--- Predict the 2D landing point and flight time of a ballistic projectile
--- under constant downward gravity (px/s^2).
--- Formula: t = (vz + sqrt(vz^2 + 2 * g * z)) / g
--- @param x number Starting X (px).
--- @param y number Starting Y (px).
--- @param z number Starting height above ground (px).
--- @param vx number Horizontal X velocity (px/s).
--- @param vy number Horizontal Y velocity (px/s).
--- @param vz number Vertical velocity (px/s).
--- @param gravity number Downward gravitational acceleration (px/s^2, positive).
--- @return number landX, number landY, number flightTime
function Projectile.predictLanding(x, y, z, vx, vy, vz, gravity)
  local g = math.max(1, gravity or 520)
  local height = math.max(0, z or 0)
  local discriminant = vz * vz + 2 * g * height
  local flightTime = (vz + math.sqrt(math.max(0, discriminant))) / g
  if flightTime < 0 then flightTime = 0 end
  return x + vx * flightTime, y + vy * flightTime, flightTime
end

--- Compute lateral Magnus acceleration (ax, ay) perpendicular to horizontal velocity.
--- Formula: a_magnus = perp(v_hat) * spin * speed * magnusCoeff
--- Units: px/s^2.
--- @param vx number Horizontal X velocity (px/s).
--- @param vy number Horizontal Y velocity (px/s).
--- @param spin number Spin rate (positive curves left, negative curves right).
--- @param magnusCoeff number Aerodynamic lift coefficient (default 0.32).
--- @return number ax, number ay
function Projectile.magnusAcceleration(vx, vy, spin, magnusCoeff)
  if not spin or math.abs(spin) < 1e-4 then return 0, 0 end
  local speed = Vector2D.length(vx, vy)
  if speed < 1e-3 then return 0, 0 end
  local px, py = Vector2D.perpendicular(vx, vy)
  local mag = spin * speed * (magnusCoeff or 0.32)
  return px * mag, py * mag
end

return Projectile
