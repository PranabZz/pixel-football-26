-- typography.lua — The menu font: one 5x7 pixel alphabet (src/ui/pixfont.lua GLYPHS) baked in code into
-- two faces — regular and bold — at whole-pixel scales only (14 / 28 / 42 units tall).
-- Menus are drawn in 1280x720 logical units onto a 640x360 pixel canvas (main.lua M.drawHdUI), so one
-- font pixel = 2 logical units at scale 1. Every role is upper case: short, sporty copy.
local Pix = require("src.ui.pixfont")

local Typo = {}
local lg = love and love.graphics
local cache = {}

-- role -> face, px (logical units per font pixel: 2 = 1 canvas pixel), lineH (logical units)
Typo.STYLES = {
  display = { face = "bold",    px = 6, lineH = 50 },  -- hero titles, result banners
  h1      = { face = "bold",    px = 4, lineH = 34 },  -- screen titles
  h2      = { face = "bold",    px = 2, lineH = 18 },  -- card titles, team names
  h3      = { face = "bold",    px = 2, lineH = 18 },  -- button labels, row values
  body    = { face = "regular", px = 2, lineH = 20 },  -- descriptions
  bodySm  = { face = "regular", px = 2, lineH = 18 },
  label   = { face = "regular", px = 2, lineH = 16 },  -- eyebrows, tabs, table heads, row labels
  micro   = { face = "regular", px = 2, lineH = 16 },  -- key hints, tags
  numXl   = { face = "bold",    px = 6, lineH = 46 },  -- scorelines, hero ratings
  numLg   = { face = "bold",    px = 4, lineH = 32 },  -- stat callouts, levels
  numMd   = { face = "bold",    px = 2, lineH = 18 },  -- table numbers, rating chips
  numSm   = { face = "bold",    px = 2, lineH = 16 },
}
for _, st in pairs(Typo.STYLES) do st.upper, st.size = true, st.px * 7 end
-- Body copy is sentence case (readable supporting text); titles, labels and numbers stay upper case.
Typo.STYLES.body.upper, Typo.STYLES.bodySm.upper = false, false

local ORDER = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-:/.!<>^()#'+*%,[]?&=_\";@abcdefghijklmnopqrstuvwxyz"

-- Glyph bitmap rows for one face: list of strings of "0"/"1".
local function faceRows(g, face)
  local w = #g[1]
  local rows = {}
  for r = 1, 7 do
    local src = g[r]
    if face == "regular" then rows[r] = src
    else
      local out = {}
      for x = 1, w + 1 do   -- bold: OR with itself shifted right 1
        local a = src:sub(x, x) == "1"
        local b = x > 1 and src:sub(x - 1, x - 1) == "1"
        out[x] = (a or b) and "1" or "0"
      end
      rows[r] = table.concat(out)
    end
  end
  return rows
end

local function sanitize(s, keepCase)
  s = tostring(s or "")
  if not keepCase then s = s:upper() end
  s = s:gsub("\194\183", "-"):gsub("\226\128[\147\148]", "-")
  return (s:gsub("[^\32-\126]", ""))
end
Typo.sanitize = sanitize

-- Builds an ImageFont for face x px: glyph cells separated by a magenta column (LÖVE's ImageFont format).
local function build(face, px)
  local G = Pix.GLYPHS
  local cells, total = {}, 1
  for i = 1, #ORDER do
    local ch = ORDER:sub(i, i)
    local g = (ch == " ") and { "000", "000", "000", "000", "000", "000", "000" } or G[ch]
    local rows = faceRows(g, ch == " " and "regular" or face)
    cells[i] = rows
    total = total + #rows[1] * px + 1
  end
  local id = love.image.newImageData(total, 7 * px)
  local x = 0
  local function sep() for y = 0, 7 * px - 1 do id:setPixel(x, y, 1, 0, 1, 1) end; x = x + 1 end
  sep()
  for _, rows in ipairs(cells) do
    local w = #rows[1]
    for r = 1, 7 do
      for c = 1, w do
        if rows[r]:sub(c, c) == "1" then
          for dy = 0, px - 1 do for dx = 0, px - 1 do id:setPixel(x + (c - 1) * px + dx, (r - 1) * px + dy, 1, 1, 1, 1) end end
        end
      end
    end
    x = x + w * px
    sep()
  end
  local f = lg.newImageFont(id, ORDER, px)   -- 1 font pixel between letters
  f:setFilter("nearest", "nearest")
  f:setLineHeight(1)
  return f
end

function Typo.font(role)
  local st = Typo.STYLES[role] or Typo.STYLES.body
  if not lg then return nil, st end
  local key = st.face .. st.px
  if not cache[key] then cache[key] = build(st.face, st.px) end
  return cache[key], st
end

function Typo.lineHeight(role) return (Typo.STYLES[role] or Typo.STYLES.body).lineH end

local ADV = { regular = 6, bold = 7 }   -- headless width estimate (font pixels per glyph)
local function san(text, role) return sanitize(text, not (Typo.STYLES[role] or Typo.STYLES.body).upper) end

function Typo.width(text, role)
  local s = san(text, role)
  local f, st = Typo.font(role)
  if f then return f:getWidth(s) end
  return #s * ADV[st.face] * st.px
end

function Typo.fit(text, maxW, role)
  local s = san(text, role)
  if not maxW or maxW <= 0 or Typo.width(s, role) <= maxW then return s end
  local lo, hi = 0, #s
  while lo < hi do
    local mid = math.ceil((lo + hi) / 2)
    if Typo.width(s:sub(1, mid) .. "...", role) <= maxW then lo = mid else hi = mid - 1 end
  end
  return s:sub(1, lo) .. "..."
end

local function snap(v) return math.floor(v / 2 + 0.5) * 2 end   -- land on the canvas pixel grid

-- opts: { align, w, fit, alpha, shadow (true = 1 px dark drop shadow, for text over photos) }
function Typo.draw(text, x, y, role, col, opts)
  if not lg then return end
  opts = opts or {}
  local f = Typo.font(role)
  local s = san(text, role)
  if opts.fit and opts.w then s = Typo.fit(s, opts.w, role) end
  local a = (opts.alpha or 1) * ((col and col[4]) or 1)
  local ax, ay, w, align = snap(x), snap(y), opts.w and snap(opts.w), opts.align or "left"
  lg.setFont(f)
  local function out(dx, dy)
    if w then lg.printf(s, ax + dx, ay + dy, w, align) else lg.print(s, ax + dx, ay + dy) end
  end
  if opts.shadow == true then lg.setColor(0.02, 0.03, 0.06, 0.8 * a); out(2, 2) end
  if col then lg.setColor(col[1], col[2], col[3], a) else lg.setColor(1, 1, 1, a) end
  out(0, 0)
end

-- Wrapped paragraph; returns the height used. opts: { maxLines, align, lineH, alpha, shadow }
function Typo.wrap(text, x, y, w, role, col, opts)
  opts = opts or {}
  local f, st = Typo.font(role)
  local s = san(text, role)
  local lines
  if f then local _; _, lines = f:getWrap(s, math.max(16, math.floor(w))) else lines = { s } end
  local maxL = math.min(opts.maxLines or #lines, #lines)
  local lh = opts.lineH or st.lineH
  for i = 1, maxL do
    local line = lines[i]
    if i == maxL and #lines > maxL then line = Typo.fit(line .. "...", w, role) end
    Typo.draw(line, x, y + (i - 1) * lh, role, col, { w = w, align = opts.align, alpha = opts.alpha, shadow = opts.shadow })
  end
  return maxL * lh
end

return Typo
