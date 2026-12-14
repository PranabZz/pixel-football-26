-- src/physics/angles/angles.lua
-- Responsibility: Reusable angle calculations and radian/degree conversions.
-- Owns: Bearing angle, angular difference, and unit conversions.
-- Does NOT own: Aiming input or AI target evaluation.
-- Dependencies: None (pure Lua).

local Angles = {}

--- Bearing angle in radians from (fromX, fromY) to (toX, toY), in [-pi, pi].
function Angles.between(fromX, fromY, toX, toY)
  local dy = toY - fromY
  local dx = toX - fromX
  if math.atan2 then return math.atan2(dy, dx) end
  return math.atan(dy, dx)
end

--- Convert radians to degrees.
function Angles.toDegrees(radians)
  return radians * (180 / math.pi)
end

--- Convert degrees to radians.
function Angles.toRadians(degrees)
  return degrees * (math.pi / 180)
end

--- Shortest signed angular difference (target - current) wrapped to [-pi, pi].
function Angles.shortestDelta(currentRad, targetRad)
  local diff = (targetRad - currentRad) % (2 * math.pi)
  if diff > math.pi then diff = diff - 2 * math.pi end
  return diff
end

return Angles
