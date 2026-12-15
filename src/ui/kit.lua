-- kit.lua — Reusable menu components on the 426x240 UI canvas (tokens in theme.lua, rules in docs/UI_DESIGN.md).
-- Every interactive component registers its hit rect with MenuUI, so mouse, keyboard focus and touch share one path.
local Pix    = require("src.ui.pixfont")
local MenuUI = require("src.ui.menu_ui")
local T      = require("src.ui.theme")

local Kit = {}
local C = T.col
local UW, UH = T.UW, T.UH
local lg = love and love.graphics

-- Drawing no-ops without LÖVE so layouts (hit rects) can be tested headless.
local function set(c, a) if lg then lg.setColor(c[1], c[2], c[3], a or c[4] or 1) end end
local function rect(x, y, w, h) if lg then lg.rectangle("fill", math.floor(x), math.floor(y), math.floor(w), math.floor(h)) end end
local function outline(x, y, w, h) if lg then lg.rectangle("line", math.floor(x) + 0.5, math.floor(y) + 0.5, math.floor(w) - 1, math.floor(h) - 1) end end
Kit.set, Kit.rect, Kit.outline = set, rect, outline

function Kit.mobile() return MenuUI.isMobile() end

-- Text helpers: scale 1 body (7px), scale 2 titles. Shadowed, never outlined (outline = arcade/hero only).
function Kit.text(s, x, y, col, align, w, sc)
  if not lg then return end
  Pix.print(s, x, y, sc or 1, col or C.text, align, w)
end
function Kit.fit(s, w, sc) return Pix.fit(s or "", w, sc or 1, 1) end

---------------------------------------------------------------- backgrounds
-- "menu": stadium key art with a left scrim (main menu only). Default: calm dark surface with faint pitch lines.
function Kit.background(kind)
  set(C.base); rect(0, 0, UW, UH)
  if kind == "menu" then
    local Brand = require("src.ui.brand")
    if Brand.drawCover("main_menu", 0, 0, UW, UH, { scrim = "left", dark = 0.80, alignX = 0.70 }) then return end
  end
  -- faint pitch markings: halfway line, centre circle, penalty boxes (3.5% white)
  lg.setLineStyle("rough"); lg.setLineWidth(1)
  set(C.text, 0.035)
  local cx, cy = UW / 2, UH / 2 + 8
  lg.line(cx + 0.5, 0, cx + 0.5, UH)
  lg.circle("line", cx, cy, 34)
  lg.rectangle("line", -1.5, cy - 56.5, 52, 113)
  lg.rectangle("line", UW - 50.5, cy - 56.5, 52, 113)
  -- top vignette so headers read on any screen
  for i = 0, 7 do set(C.base, 0.10 * (8 - i) / 8); rect(0, i * 5, UW, 5) end
end

---------------------------------------------------------------- header
-- eyebrow: small context line ("KICK-OFF  ·  STEP 1 OF 3"); right: optional context text (top-right).
function Kit.header(eyebrow, title, right)
  local m = T.margin
  if eyebrow then Kit.text(eyebrow, m, 7, C.gold) end
  Kit.text(Kit.fit(title, UW - 2 * m - (right and 120 or 0), 2), m, 16, C.text, nil, nil, 2)
  if right then Kit.text(Kit.fit(right, 116), UW - m - 116, 7, C.text2, "right", 116) end
  set(C.line); rect(m, T.headerH - 1, UW - 2 * m, 1)
end

---------------------------------------------------------------- panels
-- opts: label (small caps title inside the top-left), focus (gold outline), fill, line
function Kit.panel(x, y, w, h, opts)
  opts = opts or {}
  set(opts.fill or C.surface, opts.alpha); rect(x, y, w, h)
  set(opts.focus and C.gold or (opts.line or C.line)); lg.setLineWidth(1); outline(x, y, w, h)
  if opts.label then Kit.text(opts.label, x + 6, y + 5, opts.focus and C.gold or C.text2) end
end

---------------------------------------------------------------- buttons
-- style: "default" | "primary" | "back" | "ghost". opts.focused draws keyboard focus; opts.enabled=false disables.
function Kit.button(id, x, y, w, h, label, action, opts)
  opts = opts or {}
  local enabled = opts.enabled ~= false
  local pressed = MenuUI.pressedId == id and MenuUI.pressT > 0
  local style = opts.style or "default"
  local fill, line, txt = C.raised, C.line, C.text
  if not enabled then fill, line, txt = C.surface, C.line, C.muted
  elseif style == "primary" then fill, line, txt = pressed and C.greenHi or C.green, C.greenHi, C.text
  elseif style == "back" then fill, line, txt = pressed and C.hover or C.surface, C.lineHi, C.text2
  elseif style == "ghost" then fill, line, txt = pressed and C.hover or { 0, 0, 0, 0 }, opts.focused and C.gold or { 0, 0, 0, 0 }, C.text2
  elseif pressed then fill = C.hover end
  if opts.focused and enabled then line = C.gold; if style == "default" then fill = pressed and C.hover or C.hover end end
  if fill[4] ~= 0 then set(fill); rect(x, y, w, h) end
  if line[4] ~= 0 then set(line); outline(x, y, w, h) end
  local sc = opts.scale or 1
  local s = Kit.fit(label, w - 8, sc)
  Kit.text(s, x + 4, y + math.floor((h - 7 * sc) / 2), (opts.focused and enabled and style ~= "primary") and C.gold or txt, "center", w - 8, sc)
  if action then MenuUI.register(id, x, y, w, h, action, enabled) end
end

---------------------------------------------------------------- tabs (underline style)
function Kit.tabs(idPrefix, labels, sel, x, y, w, h, onPick)
  local n = #labels
  local tw = math.floor(w / n)
  for i, lbl in ipairs(labels) do
    local tx = x + (i - 1) * tw
    local act = i == sel
    Kit.text(Kit.fit(lbl, tw - 4), tx, y + math.floor((h - 7) / 2), act and C.text or C.text2, "center", tw)
    if act then set(C.gold); rect(tx + 4, y + h - 2, tw - 8, 2) end
    if onPick then MenuUI.register(idPrefix .. i, tx, y, tw, h, function() onPick(i) end) end
  end
  set(C.line); rect(x, y + h, w, 1)
end

---------------------------------------------------------------- stepper row:  LABEL ............  <  VALUE  >
-- labelW: width reserved for the label (labels should be <= 8 chars at the default 54px).
function Kit.stepper(id, x, y, w, h, label, value, focused, onLeft, onRight, onFocus, labelW)
  labelW = labelW or 54
  if focused then set(C.hover); rect(x, y, w, h); set(C.gold); rect(x, y, 2, h) end
  local ty = y + math.floor((h - 7) / 2)
  Kit.text(Kit.fit(label, labelW - 2), x + 8, ty, focused and C.text or C.text2)
  local aw = math.max(12, h)
  local lx = x + 8 + labelW
  local vw = x + w - aw - (lx + aw)
  Kit.text("<", lx, ty, focused and C.gold or C.muted, "center", aw)
  Kit.text(Kit.fit(value, vw - 2), lx + aw, ty, focused and C.gold or C.text, "center", vw)
  Kit.text(">", x + w - aw, ty, focused and C.gold or C.muted, "center", aw)
  if onFocus then MenuUI.register(id .. "_row", x, y, w, h, onFocus) end
  if onLeft then MenuUI.register(id .. "_l", lx, y, aw + math.floor(vw / 2), h, onLeft) end
  if onRight then MenuUI.register(id .. "_r", lx + aw + math.floor(vw / 2), y, x + w - (lx + aw + math.floor(vw / 2)), h, onRight) end
end

---------------------------------------------------------------- data display
function Kit.badge(x, y, v, big)
  local w, h = big and 28 or 20, big and 20 or 11
  local c = T.rating(v)
  set(C.base); rect(x, y, w, h)
  set(c); outline(x, y, w, h)
  Kit.text(tostring(v or "-"), x, y + (big and 3 or 2), c, "center", w, big and 2 or 1)
end

function Kit.statBar(x, y, w, label, v, lw)
  lw = lw or 60
  Kit.text(Kit.fit(label:upper(), lw - 4), x, y, C.text2)
  local bx, bw = x + lw, w - lw - 22
  set(C.base); rect(bx, y + 2, bw, 4)
  local c = T.rating(v)
  set(c); rect(bx, y + 2, math.floor(bw * math.max(0, math.min(99, v or 0)) / 99), 4)
  Kit.text(tostring(v or 0), bx + bw + 2, y, c, "right", 20)
end

-- Head-to-head bars: a value left, b value right, the stronger side highlighted.
function Kit.compareRow(x, y, w, label, a, b)
  local mid = x + math.floor(w / 2)
  Kit.text(label, mid - 20, y, C.muted, "center", 40)
  local hw = math.floor(w / 2) - 34
  local fa, fb = math.floor(hw * (a or 0) / 99), math.floor(hw * (b or 0) / 99)
  set(C.base); rect(mid - 22 - hw, y + 2, hw, 4); rect(mid + 22, y + 2, hw, 4)
  set(a >= b and T.rating(a) or C.muted); rect(mid - 22 - fa, y + 2, fa, 4)
  set(b >= a and T.rating(b) or C.muted); rect(mid + 22, y + 2, fb, 4)
  Kit.text(tostring(a), x, y, a >= b and C.text or C.text2, "left", 20)
  Kit.text(tostring(b), x + w - 20, y, b >= a and C.text or C.text2, "right", 20)
end

---------------------------------------------------------------- footer
-- hints: { {"ENTER","OPEN"}, {"ESC","BACK"} } (desktop only, max ~4).
-- back / primary: { label, action } — rendered as buttons on both layouts (mouse + touch).
function Kit.footer(hints, back, primary, mid)
  local mobile = Kit.mobile()
  local h = mobile and 26 or T.footerH
  local y = UH - h
  set(C.base, 0.94); rect(0, y, UW, h)
  set(C.line); rect(0, y, UW, 1)
  local bh = mobile and 20 or 14
  local by = y + math.floor((h - bh) / 2) + 1
  local leftX = T.margin
  if back then
    local bw = mobile and 86 or 56
    Kit.button("ft_back", leftX, by, bw, bh, back[1], back[2], { style = "back" })
    leftX = leftX + bw + 8
  end
  local rightX = UW - T.margin
  if primary then
    local pw = mobile and 120 or math.max(72, Pix.width(primary[1], 1) + 16)
    rightX = rightX - pw
    Kit.button("ft_primary", rightX, by, pw, bh, primary[1], primary[2], { style = "primary", enabled = primary[3] ~= false })
    rightX = rightX - 8
  end
  if mid and mobile then
    local mw = 96
    Kit.button("ft_mid", math.floor((leftX + rightX - mw) / 2), by, mw, bh, mid[1], mid[2])
  end
  if hints and not mobile then
    local x = leftX
    for _, hnt in ipairs(hints) do
      local kw = Pix.width(hnt[1], 1) + 6
      local lw = Pix.width(hnt[2], 1)
      if x + kw + lw + 4 > rightX then break end
      set(C.raised); rect(x, by + 2, kw, 11); set(C.lineHi); outline(x, by + 2, kw, 11)
      Kit.text(hnt[1], x, by + 4, C.text, "center", kw)
      Kit.text(hnt[2], x + kw + 4, by + 4, C.text2)
      x = x + kw + lw + 12
    end
  end
  return y
end

-- Bottom edge of usable content for the current layout.
function Kit.contentBottom() return UH - (Kit.mobile() and 26 or T.footerH) - 4 end

return Kit
