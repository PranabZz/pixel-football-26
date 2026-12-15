-- ground_roll.lua — How far a ball rolls on grass, and the launch speed needed to roll a given distance.
-- Model: linear (k) + constant (c) drag while rolling. Pure maths, no gameplay decisions.
local Roll = {}

Roll.K, Roll.C = 1.45, 12

-- Distance travelled until rest from speed v.
function Roll.travel(v)
  local k, c = Roll.K, Roll.C
  return v / k - c / (k * k) * math.log(1 + k * v / c)
end

-- Launch speed whose roll-out equals `distance` (bisection, 18 steps, 110..700 px/s).
function Roll.speedFor(distance)
  local lo, hi = 110, 700
  for _ = 1, 18 do
    local mid = (lo + hi) * 0.5
    if Roll.travel(mid) < distance then lo = mid else hi = mid end
  end
  return hi
end

return Roll
