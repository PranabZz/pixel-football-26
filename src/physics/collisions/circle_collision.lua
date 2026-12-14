-- src/physics/collisions/circle_collision.lua
-- Responsibility: Reusable 2D circle-to-circle collision and reflection geometry.
-- Owns: Overlap checks and elastic bounce reflection off circular posts/actors.
-- Dependencies: src/physics/distance/distance.lua, src/physics/vectors/vector2d.lua

local Distance = require("src.physics.distance.distance")
local Vector2D = require("src.physics.vectors.vector2d")

local CircleCollision = {}

--- Check whether two 2D circles overlap.
function CircleCollision.overlaps(x1, y1, r1, x2, y2, r2)
  local sumR = r1 + r2
  return Distance.squared2D(x1, y1, x2, y2) <= (sumR * sumR)
end

--- Reflect a 2D velocity vector (vx, vy) off a surface normal (nx, ny)
--- with restitution coefficient e in [0, 1].
--- Formula: v' = v - (1 + e) * (v · n) * n
function CircleCollision.reflectVelocity(vx, vy, nx, ny, restitution)
  local ux, uy = Vector2D.normalize(nx, ny)
  local vn = Vector2D.dot(vx, vy, ux, uy)
  if vn >= 0 then return vx, vy end
  local factor = (1 + (restitution or 0.72)) * vn
  return vx - factor * ux, vy - factor * uy
end

return CircleCollision
