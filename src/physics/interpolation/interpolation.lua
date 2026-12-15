-- src/physics/interpolation/interpolation.lua
-- Responsibility: Clamping and linear interpolation helpers.
-- Owns: clamp, lerp, inverseLerp.
-- Dependencies: None (pure Lua).

local Interpolation = {}

--- Clamp value into [minValue, maxValue].
function Interpolation.clamp(value, minValue, maxValue)
  return math.max(minValue, math.min(maxValue, value))
end

--- Linear interpolation: startValue + (endValue - startValue) * t.
function Interpolation.lerp(startValue, endValue, t)
  return startValue + (endValue - startValue) * t
end

return Interpolation
