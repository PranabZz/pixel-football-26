-- Top-down tactical pitch for the pause menu: own goal at the bottom, attacking upward.
-- Formation fractions (x = depth from own goal 0..0.56, y = 0..1 across) map into a screen rect.
local Pix = require("src.ui.pixfont")
local C   = require("src.ui.pause.common")

local PV = {}
PV.DEPTH = 0.56   -- how much of the pitch is shown (own half + a little)

function PV.new(x, y, w, h) return { x = x, y = y, w = w, h = h } end

function PV.toScreen(v, fx, fy)
  return v.x + 8 + fy * (v.w - 16), v.y + v.h - 10 - (fx / PV.DEPTH) * (v.h - 20)
end

function PV.toFrac(v, sx, sy)
  return (v.y + v.h - 10 - sy) / (v.h - 20) * PV.DEPTH, (sx - v.x - 8) / (v.w - 16)
end

function PV.drawPitch(v)
  local lg = C.lg()
  C.set({ 0.10, 0.36, 0.20, 1 }); C.rect(v.x, v.y, v.w, v.h)
  for i = 0, 5 do   -- mowing stripes
    if i % 2 == 0 then C.set({ 0.12, 0.40, 0.23, 1 }); C.rect(v.x, v.y + i * v.h / 6, v.w, v.h / 6) end
  end
  lg.setColor(1, 1, 1, 0.55); lg.setLineWidth(1)
  local x0, y0, x1, y1 = v.x + 4, v.y + 3, v.x + v.w - 4, v.y + v.h - 4
  lg.rectangle("line", x0 + 0.5, y0 + 0.5, x1 - x0, y1 - y0)
  -- halfway line sits at depth 0.5
  local _, hy = PV.toScreen(v, 0.5, 0.5)
  lg.line(x0, math.floor(hy) + 0.5, x1, math.floor(hy) + 0.5)
  lg.circle("line", math.floor(v.x + v.w / 2) + 0.5, math.floor(hy) + 0.5, math.floor(v.w * 0.12))
  -- own penalty area and goal at the bottom
  local bw, bh = v.w * 0.52, v.h * 0.20
  lg.rectangle("line", math.floor(v.x + (v.w - bw) / 2) + 0.5, math.floor(y1 - bh) + 0.5, math.floor(bw), math.floor(bh))
  local gw = v.w * 0.18
  lg.rectangle("fill", math.floor(v.x + (v.w - gw) / 2), y1, math.floor(gw), 2)
end

-- token: { fx, fy, num, name, role, col, sel, hot, dim, ghost, captain }
function PV.drawToken(v, t)
  local lg = C.lg()
  local sx, sy = PV.toScreen(v, t.fx, t.fy)
  sx, sy = math.floor(sx), math.floor(sy)
  local r = 7
  if t.sel then lg.setColor(0.95, 0.76, 0.19, 1); lg.circle("fill", sx, sy, r + 2) end
  if t.hot then lg.setColor(0.27, 0.78, 0.49, 1); lg.circle("fill", sx, sy, r + 2) end
  local c = t.col or { 0.3, 0.5, 0.9, 1 }
  lg.setColor(c[1], c[2], c[3], t.ghost and 0.45 or 1)
  lg.circle("fill", sx, sy, r)
  lg.setColor(0, 0, 0, 0.45); lg.circle("line", sx + 0.5, sy + 0.5, r)
  Pix.print(tostring(t.num or ""), sx - 10, sy - 3, 1, t.textCol or { 1, 1, 1, 1 }, "center", 20, true)
  if t.name then
    Pix.print(C.short(t.name, 5), sx - 20, sy + r + 2, 1, t.dim and C.col.muted or { 1, 1, 1, 0.95 }, "center", 40, true)
  end
  if t.captain then Pix.print("C", sx + r, sy - r - 4, 1, { 0.95, 0.76, 0.19, 1 }, "left", nil, true) end -- captain
end

return PV
