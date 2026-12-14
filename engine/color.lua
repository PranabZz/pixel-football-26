-- Colour helpers. A "ramp" is {base, dark, light}: this is what gives the 2D/3D shaded look.
local C = {}
local function clamp(v) return math.max(0, math.min(1, v)) end

function C.hex(h)
  h = (h:gsub("^#", ""))
  return { tonumber(h:sub(1,2),16)/255, tonumber(h:sub(3,4),16)/255, tonumber(h:sub(5,6),16)/255, 1 }
end
function C.shade(c, f) return { clamp(c[1]*f), clamp(c[2]*f), clamp(c[3]*f), 1 } end
function C.mix(a, b, t)
  return { a[1]+(b[1]-a[1])*t, a[2]+(b[2]-a[2])*t, a[3]+(b[3]-a[3])*t, 1 }
end
-- one hex colour -> base + auto shadow (cool-shifted) + auto highlight
function C.ramp(hex)
  local b = C.hex(hex)
  return { base = b,
           dark = C.mix(C.shade(b, 0.70), {0.10,0.05,0.30,1}, 0.15),
           light = C.mix(b, {1,1,1,1}, 0.22) }
end
return C
