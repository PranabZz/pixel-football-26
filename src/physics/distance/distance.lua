-- src/physics/distance/distance.lua
-- Responsibility: Reusable 2D/3D Euclidean distance calculations.
-- Owns: Distance and squared-distance formulas.
-- Does NOT own: Gameplay range checks or AI target selection.
-- Dependencies: None (pure Lua).

local Distance = {}

--- Euclidean 2D distance between (x1, y1) and (x2, y2).
--- Formula: d = sqrt((x2 - x1)^2 + (y2 - y1)^2), units: pitch pixels.
function Distance.between2D(x1, y1, x2, y2)
  local dx = x2 - x1
  local dy = y2 - y1
  return math.sqrt(dx * dx + dy * dy)
end

--- Squared 2D distance (avoids sqrt in tight inner loops).
function Distance.squared2D(x1, y1, x2, y2)
  local dx = x2 - x1
  local dy = y2 - y1
  return dx * dx + dy * dy
end

--- Euclidean 3D distance including height Z (pitch pixels).
function Distance.between3D(x1, y1, z1, x2, y2, z2)
  local dx, dy, dz = x2 - x1, y2 - y1, (z2 or 0) - (z1 or 0)
  return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- Distance from point P to segment AB, and the clamped projection t in [0, 1].
function Distance.pointToSegment(px, py, ax, ay, bx, by)
  local abx, aby = bx - ax, by - ay
  local ab2 = abx * abx + aby * aby
  if ab2 < 1e-6 then local ex, ey = px - ax, py - ay; return math.sqrt(ex * ex + ey * ey), 0 end
  local t = math.max(0, math.min(1, ((px - ax) * abx + (py - ay) * aby) / ab2))
  local dx, dy = px - (ax + abx * t), py - (ay + aby * t)
  return math.sqrt(dx * dx + dy * dy), t
end

return Distance
