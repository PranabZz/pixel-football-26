-- src/physics/vectors/vector2d.lua
-- Responsibility: Reusable 2D vector mathematics (length, normalization, dot/perp).
-- Owns: Pure 2D vector operations.
-- Does NOT own: Gameplay rules, player movement decisions, or rendering.
-- Dependencies: None (pure Lua).
-- Called by: src/physics/*, src/gameplay/ball/*, src/ai/*, src/developer/*.

local Vector2D = {}

--- Compute the Euclidean magnitude (length) of a 2D vector (vx, vy).
--- Formula: |v| = sqrt(vx^2 + vy^2)
--- @param vx number Horizontal component (px or px/s).
--- @param vy number Vertical component (px or px/s).
--- @return number length >= 0.
function Vector2D.length(vx, vy)
  return math.sqrt(vx * vx + vy * vy)
end

--- Normalize a 2D vector (vx, vy) to unit length (|u| = 1).
--- Returns (0, 0, 0) when length < 1e-6 to avoid division by zero.
--- @param vx number Horizontal component.
--- @param vy number Vertical component.
--- @return number ux Unit X component.
--- @return number uy Unit Y component.
--- @return number length Original magnitude.
function Vector2D.normalize(vx, vy)
  local len = math.sqrt(vx * vx + vy * vy)
  if len < 1e-6 then return 0, 0, 0 end
  return vx / len, vy / len, len
end

--- Distance between two entities with .x / .y fields.
function Vector2D.distance(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return math.sqrt(dx * dx + dy * dy)
end

--- Compute the dot product of two 2D vectors: a · b = ax*bx + ay*by.
--- @return number Scalar projection product.
function Vector2D.dot(ax, ay, bx, by)
  return ax * bx + ay * by
end

--- Compute the left-hand perpendicular unit vector (-uy, ux) for lateral forces
--- such as Magnus spin curve perpendicular to velocity.
--- @return number px, number py
function Vector2D.perpendicular(vx, vy)
  local ux, uy = Vector2D.normalize(vx, vy)
  return -uy, ux
end

return Vector2D
