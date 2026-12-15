-- Curve shots: bounded bend at every range/power, skill makes a real but reasonable difference,
-- both sides of the pitch curl symmetrically, normal/driven shots are untouched. Uses src/developer/labs/curve_lab.lua.
return function(check)
  local Lab = require("src.developer.labs.curve_lab")
  local function avg(opts, n)
    local bend, on = 0, 0
    for i = 1, n do
      math.randomseed(i * 31 + opts.dist)
      local r = Lab.fire(opts)
      bend = bend + r.bend
      if r.onTarget then on = on + 1 end
    end
    return bend / n, on / n
  end
  local function attrs(v) return { curve = v, shooting = v, composure = v } end
  local maxBend = 0
  for _, d in ipairs({ 150, 260, 380 }) do
    for _, pw in ipairs({ 0.4, 0.75 }) do
      local b = avg({ dist = d, power = pw, attrs = attrs(95) }, 3)
      maxBend = math.max(maxBend, b)
    end
  end
  local lowB = avg({ dist = 260, power = 0.75, attrs = attrs(35) }, 4)
  local highB, highOn = avg({ dist = 260, power = 0.75, attrs = attrs(95) }, 4)
  local _, lowLongOn = avg({ dist = 380, power = 0.75, attrs = attrs(35) }, 6)
  local _, highLongOn = avg({ dist = 380, power = 0.75, attrs = attrs(95) }, 6)
  local leftB = avg({ dist = 260, power = 0.75, side = -60, attrs = attrs(80) }, 3)
  local rightB = avg({ dist = 260, power = 0.75, side = 60, attrs = attrs(80) }, 3)
  check("curve/bounded: no curve shot bends more than 80px (old model: up to 275px)", maxBend <= 80,
    ("max bend %.1f"):format(maxBend))
  check("curve/skill: elite curlers bend more and hit the target more from range than poor ones",
    highB > lowB and highB < lowB * 2 and highOn >= 0.75 and highLongOn > lowLongOn,
    ("bend %.1f vs %.1f  on260 %.2f  on380 %.2f vs %.2f"):format(highB, lowB, highOn, highLongOn, lowLongOn))
  check("curve/symmetry: shots from either side of the goal curl by a similar amount",
    math.abs(leftB - rightB) < 6, ("left %.1f right %.1f"):format(leftB, rightB))
  local nb = avg({ dist = 260, power = 0.75, mode = "low", attrs = attrs(95) }, 2)
  check("curve/others-unchanged: driven shots stay straight", nb < 3, ("driven bend %.1f"):format(nb))
end
