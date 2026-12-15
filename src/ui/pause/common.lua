-- Shared pieces for the pause menu panels: hit areas (mouse/touch/drag), buttons, rows, bars, ratings.
-- Coordinates are UI-canvas pixels (426x240).
local Pix     = require("src.ui.pixfont")
local Th      = require("src.ui.theme")
local Catalog = require("src.gameplay.players.attributes.catalog")

local C = {}
C.col = Th.col
C.UW, C.UH = Th.UW, Th.UH
C.hits = {}   -- rebuilt every draw: { x, y, w, h, fn, drag }

function C.lg() return love.graphics end
function C.reset() C.hits = {} end

-- fn(ux, uy) on press; drag = { move(ux, uy), release(ux, uy) } for draggable things
function C.hit(x, y, w, h, fn, drag)
  C.hits[#C.hits + 1] = { x = x, y = y, w = w, h = h, fn = fn, drag = drag }
end

-- Topmost hit under the point (later = on top). Small touch slack around each area.
function C.hitAt(ux, uy)
  for i = #C.hits, 1, -1 do
    local h = C.hits[i]
    if ux >= h.x - 2 and ux <= h.x + h.w + 2 and uy >= h.y - 2 and uy <= h.y + h.h + 2 then return h end
  end
end

function C.set(c, a) C.lg().setColor(c[1], c[2], c[3], (a or 1) * (c[4] or 1)) end
function C.rect(x, y, w, h) C.lg().rectangle("fill", math.floor(x), math.floor(y), math.floor(w), math.floor(h)) end
function C.text(s, x, y, col, align, w, sc) Pix.print(s, x, y, sc or 1, col or C.col.text, align, w) end
function C.fit(s, w) return Pix.fit(s or "", w, 1, 1) end

-- Button. kind: "primary" (green) | "danger" (red) | nil. Returns nothing; registers the hit.
function C.button(x, y, w, h, label, fn, opts)
  opts = opts or {}
  local col = C.col
  local fill = opts.disabled and col.surface or (opts.kind == "primary" and col.green) or (opts.kind == "danger" and col.red)
    or (opts.on and col.hover) or col.raised
  local border = opts.focus and col.gold or (opts.on and col.lineHi or col.line)
  Pix.box(x, y, w, h, fill, border)
  local tc = opts.disabled and col.muted or (opts.focus and col.gold or col.text)
  Pix.print(C.fit(label, w - 6), x, y + math.floor((h - 7) / 2), 1, tc, "center", w)
  if fn and not opts.disabled then C.hit(x, y, w, h, fn) end
end

-- Stamina / value bar 0..1 with traffic-light colour.
function C.bar(x, y, w, h, v)
  v = math.max(0, math.min(1, v or 0))
  C.set(C.col.base); C.rect(x, y, w, h)
  local c = (v < 0.3) and C.col.redHi or ((v < 0.5) and Th.hex("#F0A33A") or C.col.greenHi)
  C.set(c); C.rect(x, y, math.max(1, w * v), h)
end

function C.ovr(p, role)
  if p and p.attrs then return Catalog.overall(role or p.role or "MID", p.attrs) end
  return 60
end
C.ratingCol = Th.rating

-- Surname, capped for narrow columns.
function C.short(name, n)
  local s = ((name or ""):match("%S+$") or ""):upper()
  if n and #s > n then s = s:sub(1, n) end
  return s
end

return C
