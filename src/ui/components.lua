-- components.lua — The menu component library (1280x720 logical units, drawn onto a 640x360 pixel
-- canvas by main.lua M.drawHdUI: 2 logical units = 1 screen-pixel block).
--
-- One visual language, used by every menu screen:
--   * Containers: the notched rectangle (corner pixel cut), see-through so the mode's scene shows.
--   * Energy: angled slabs (title banners, the title-screen selection), never rounded corners.
--   * Every screen sits in its own animated world (src/ui/scene.lua); components slide in staggered.
--   * ONE accent (T.pal.arcadeLime) = focus, selection and the primary action. Nothing else is lime.
--   * Type from src/ui/typography.lua (pixel font, upper case).
-- Keep coordinates/sizes even so shapes land on the pixel grid.
local T      = require("src.ui.theme")
local Typo   = require("src.ui.typography")
local Anim   = require("src.ui.anim")
local Icons  = require("src.ui.icons")
local MenuUI = require("src.ui.menu_ui")
local Scene  = require("src.ui.scene")

local UI = {}
local P = T.pal
local C = T.col
local lg = love and love.graphics

UI.W, UI.H = T.W, T.H
UI.ACCENT = P.arcadeLime

local function set(c, a)
  if not lg then return end
  lg.setColor(c[1], c[2], c[3], (a or 1) * (c[4] or 1))
end
UI.set = set

local function snap(v) return math.floor(v / 2 + 0.5) * 2 end
UI.snap = snap

function UI.mobile() return MenuUI.isMobile() end

---------------------------------------------------------------- the pixel grid
-- Menus render to a canvas of (cw x ch) pixels, upscaled by whole number k. The 1280x720 logical area
-- sits centred inside it at half scale. Returns k, cw, ch, ox, oy (ox/oy in canvas pixels).
function UI.grid(sw, sh)
  local k = math.max(1, math.floor(math.min(sh / 360, sw / 640)))
  local cw, ch = math.floor(sw / k), math.floor(sh / k)
  return k, cw, ch, math.floor((cw - 640) / 2), math.floor((ch - 360) / 2)
end

-- Screen mapping of the logical area (used for hit tests): screen = ox + logical * s.
function UI.viewport(sw, sh)
  if not sw or not sh then
    if lg then sw, sh = lg.getDimensions() else sw, sh = UI.W, UI.H end
  end
  local k, _, _, ox, oy = UI.grid(sw, sh)
  return ox * k, oy * k, k / 2, UI.W, UI.H
end

function UI.toLogical(sx, sy)
  local ox, oy, s = UI.viewport()
  return (sx - ox) / s, (sy - oy) / s
end

-- Scissor in logical units (love's scissor is in target pixels, outside any transform).
function UI.scissor(x, y, w, h)
  if not lg then return end
  if not x then lg.setScissor(); return end
  local x1, y1 = lg.transformPoint(x, y)
  local x2, y2 = lg.transformPoint(x + w, y + h)
  lg.setScissor(math.floor(x1), math.floor(y1), math.max(0, math.ceil(x2 - x1)), math.max(0, math.ceil(y2 - y1)))
end

---------------------------------------------------------------- primitives
-- Notched rectangle: the only container shape. fill / border may be nil; bw = border width (units).
function UI.box(x, y, w, h, fill, border, bw, alpha)
  if not lg then return end
  x, y, w, h = snap(x), snap(y), snap(w), snap(h)
  local a = alpha or 1
  bw = bw or 2
  if border then
    set(border, a)
    lg.rectangle("fill", x + 2, y, w - 4, h)
    lg.rectangle("fill", x, y + 2, w, h - 4)
  end
  if fill and (fill[4] or 1) > 0.01 then
    local i = border and bw or 0
    set(fill, a)
    lg.rectangle("fill", x + i + 2, y + i, w - 2 * i - 4, h - 2 * i)
    lg.rectangle("fill", x + i, y + i + 2, w - 2 * i, h - 2 * i - 4)
  end
end

-- Back-compat name used by older screens (cut/shadow ignored: one shape, no shadows).
function UI.chamferBox(x, y, w, h, _, fill, border, opts)
  opts = opts or {}
  UI.box(x, y, w, h, fill, border, (opts.borderW and opts.borderW >= 3) and 4 or 2, opts.alpha)
end

-- 12x12 pixel football (the menu cursor). x, y = top-left in units.
local BALL = { "001100", "011110", "110011", "110011", "011110", "001100" }
function UI.cursor(x, y, col, px)
  if not lg then return end
  x, y = snap(x), snap(y)
  px = px or 2                                 -- units per art pixel (2 = 1 canvas pixel)
  for r = 1, 6 do
    local row = BALL[r]
    for c = 1, 6 do
      local ch = row:sub(c, c)
      if ch == "1" then set(col or P.white) else set(P.charcoal) end
      if not (ch == "0" and (r == 1 or r == 6 or c == 1 or c == 6)) then lg.rectangle("fill", x + (c - 1) * px, y + (r - 1) * px, px, px) end
    end
  end
end

function UI.hline(x, y, w, col, a) if lg then set(col or P.borderBlue, a); lg.rectangle("fill", snap(x), snap(y), snap(w), 2) end end

-- See-through surfaces so each mode's scene reads behind the content.
local GLASS = { P.deepNavy[1], P.deepNavy[2], P.deepNavy[3], 0.76 }
local GLASS_DARK = { P.deepNavy[1], P.deepNavy[2], P.deepNavy[3], 0.86 }
UI.GLASS = GLASS

---------------------------------------------------------------- background
-- Each mode has its own animated pixel world (src/ui/scene.lua). kind = scene id (title, worldcup,
-- league, career, pvp, lab, progression, setup, squad, settings, profile); accent tints moving layers.
function UI.background(kind, accent)
  if not lg then return end
  Scene.draw(kind, accent)
end

---------------------------------------------------------------- staggered entrance
-- Every component drawn on a screen gets the next slot; slot n slides in from the right after n*45 ms.
-- Purely visual (hit boxes stay put); idle after ~1 s so it costs nothing on a settled screen.
local slot = 0
function UI.beginFrame() slot = 0 end
local function enter()
  slot = slot + 1
  local e = Anim.stagger(slot, 0.045, 0.30)
  if e >= 1 or not lg then return false end
  lg.push(); lg.translate(snap((1 - e) * 56), 0)
  return true
end
local function leave(pushed) if pushed then lg.pop() end end
UI.enter, UI.leave = enter, leave

---------------------------------------------------------------- header
-- eyebrow (small, accent) + title (italic display). opts.rightPill = small status text top-right.
-- Returns the y where content starts.
function UI.header(eyebrow, title, opts)
  opts = opts or {}
  local pad = T.padX
  local acc = opts.accent or UI.ACCENT
  -- arcade title banner: a mode-coloured slab that bleeds off the left edge and sweeps in on entry
  local tt = Typo.fit(title, UI.W - pad * 2 - 520, "h1")
  local tw = Typo.width(tt, "h1")
  local e = Anim.stagger(1, 0, 0.35)
  local right = snap(-640 + (pad + tw + 48 + 640) * e)
  if lg then
    set(P.charcoal, 0.55)
    lg.polygon("fill", -640, 34, right + 34, 34, right + 14, 94, -640, 94)
    set(acc)
    lg.polygon("fill", -640, 28, right + 24, 28, right + 4, 86, -640, 86)
    set(P.white, 0.35); lg.rectangle("fill", -640, 28, right + 24 + 640, 2)
  end
  Typo.draw(tt, pad, 40, "h1", P.charcoal, { alpha = e })
  if eyebrow then
    Typo.draw(Typo.fit(eyebrow, UI.W - (pad + tw + 96) - 300, "label"), pad + tw + 84, 50, "label", acc, { shadow = true, alpha = e })
  end
  if opts.rightPill then
    local pw = snap(Typo.width(opts.rightPill, "label") + 32)
    local px = UI.W - pad - pw
    UI.box(px, 40, pw, 32, GLASS_DARK, acc)
    Typo.draw(opts.rightPill, px, 48, "label", P.cream, { align = "center", w = pw })
  end
  return T.hdHeaderH + 20
end

---------------------------------------------------------------- panel
-- variant: "standard" | "featured" (accent top strip) | "action" | "light" | "modal". All share the
-- same surface; variants only change the edge, so screens stay calm.
function UI.panel(x, y, w, h, opts)
  if not lg then return end
  opts = opts or {}
  local pushed = enter()
  local v = opts.variant or "standard"
  local fill = (v == "modal") and P.deepNavy or (opts.fill or GLASS)
  if fill == P.electricBlue or fill == P.arcadeLime or fill == P.cream or fill == P.arcadeOrange or fill == P.panelNavy then fill = GLASS end
  local border = opts.focus and UI.ACCENT or P.borderBlue
  UI.box(x, y, w, h, fill, border, opts.focus and 4 or 2, opts.alpha)
  local strip = opts.accent or ((v == "featured" or v == "action") and UI.ACCENT) or nil
  if strip and opts.spine ~= false then
    set(strip, opts.alpha)
    if opts.spine == "left" then lg.rectangle("fill", snap(x) + 2, snap(y) + 8, 4, snap(h) - 16)
    else lg.rectangle("fill", snap(x) + 8, snap(y) + 2, snap(w) - 16, 4) end
  end
  if opts.title then
    Typo.draw(opts.title, x + 20, y + 18, "label", opts.focus and UI.ACCENT or P.mutedBlue, { alpha = opts.alpha })
  end
  leave(pushed)
end

-- Top of the content area inside a titled panel.
function UI.panelBody(y) return y + 48 end

---------------------------------------------------------------- button
-- style: "primary" (accent fill) | "secondary"/"default" (surface) | "tertiary"/"ghost"/"back"
-- (outline) | "danger". Focus/hover: accent border + accent text. Pressed: sinks 2 units.
function UI.button(id, x, y, w, h, label, action, opts)
  opts = opts or {}
  local enabled = opts.enabled ~= false
  local hovered = enabled and MenuUI.hoverId == id
  local pressed = enabled and MenuUI.pressedId == id and MenuUI.pressT > 0
  local focus = enabled and (opts.focused or hovered)
  local style = opts.style or "default"

  if lg then
    local pushed = enter()
    local by = y + (pressed and 2 or 0)
    local fill, border, ink
    if not enabled then
      fill, border, ink = P.deepNavy, P.borderBlue, C.muted
    elseif style == "primary" then
      fill, border, ink = pressed and P.darkLime or UI.ACCENT, focus and P.white or nil, P.charcoal
    elseif style == "danger" then
      fill, border, ink = P.danger, focus and P.white or nil, P.white
    elseif style == "tertiary" or style == "ghost" or style == "back" then
      fill, border, ink = focus and C.raised or nil, focus and UI.ACCENT or P.borderBlue, focus and UI.ACCENT or P.cream
    else
      fill, border, ink = focus and C.cardHover or C.raised, focus and UI.ACCENT or P.borderBlue, focus and UI.ACCENT or P.white
    end
    UI.box(x, by, w, h, fill, border, focus and 4 or 2)
    if style == "primary" and enabled and not pressed then   -- 1-pixel bevel: darker bottom edge
      set(P.darkLime); lg.rectangle("fill", snap(x) + 2, snap(by + h) - 4, snap(w) - 4, 2)
    end
    local role = opts.role or "h3"
    local ty = by + math.floor((h - 14) / 2)
    if opts.icon and Icons.exists(opts.icon) and h >= 40 and w >= 120 then
      local tw = Typo.width(Typo.fit(label, w - 72, role), role)
      local ix = x + math.floor((w - (32 + 12 + tw)) / 2)
      Icons.draw(opts.icon, ix, by + math.floor((h - 32) / 2), 32, { tint = ink })
      Typo.draw(label, ix + 44, ty, role, ink, { fit = true, w = w - 72 })
    else
      Typo.draw(label, x + 8, ty, role, ink, { align = "center", w = w - 16, fit = true })
    end
    if focus and style ~= "primary" and enabled then                    -- pixel cursor: ball at the left edge
      local bob = math.floor(math.sin(Anim.time() * 8) * 1.5 + 0.5) * 2
      UI.cursor(x - 18 + bob, by + math.floor(h / 2) - 6)
    end
    leave(pushed)
  end
  if action then MenuUI.register(id, x, y, w, h, action, enabled) end
end

---------------------------------------------------------------- tabs
-- Text tabs on a hairline; the active tab is white with an accent underline.
function UI.tabs(idPrefix, items, sel, x, y, w, h, onPick, opts)
  opts = opts or {}
  local n = #items
  if n == 0 then return end
  local tw = math.floor(w / n)
  if lg then UI.hline(x, y + h - 2, w) end
  local tx0, tw0 = Anim.tabSlide(idPrefix, x + (math.max(1, math.min(n, sel or 1)) - 1) * tw, tw)
  if lg then set(opts.accent or UI.ACCENT); lg.rectangle("fill", snap(tx0) + 8, snap(y + h) - 6, snap(tw0) - 16, 6) end
  for i, it in ipairs(items) do
    local tx = x + (i - 1) * tw
    local lbl = type(it) == "table" and it.label or tostring(it)
    local hov = MenuUI.hoverId == (idPrefix .. i)
    local col = (i == sel) and P.white or (hov and P.cream or P.mutedBlue)
    Typo.draw(lbl, tx + 4, y + math.floor((h - 14) / 2) - 2, "label", col, { align = "center", w = tw - 8, fit = true })
    if onPick then MenuUI.register(idPrefix .. i, tx, y, tw, h, function() onPick(i) end) end
  end
end

---------------------------------------------------------------- stepper row
-- LABEL ............ <  VALUE  >   (focused row: accent border; value + arrows turn accent)
function UI.stepper(id, x, y, w, h, label, value, focused, onLeft, onRight, onFocus, opts)
  opts = opts or {}
  local hov = MenuUI.hoverId == (id .. "_row") or MenuUI.hoverId == (id .. "_l") or MenuUI.hoverId == (id .. "_r")
  local active = focused or hov
  UI.box(x, y, w, h, active and C.cardHover or P.panelNavy, active and UI.ACCENT or P.borderBlue, active and 4 or 2)
  local ty = y + math.floor((h - 14) / 2)
  local labelW = opts.labelW or math.floor(w * 0.42)
  Typo.draw(label, x + 20, ty, "label", active and P.white or P.mutedBlue, { fit = true, w = labelW - 24 })
  local cx, cw = x + labelW, w - labelW - 16
  local acc = active and UI.ACCENT or P.mutedBlue
  Typo.draw("<", cx, ty, "label", acc)
  Typo.draw(">", cx + cw - 12, ty, "label", acc)
  Typo.draw(value, cx + 20, ty, "h3", active and UI.ACCENT or P.white, { align = "center", w = cw - 40, fit = true })
  if onFocus then MenuUI.register(id .. "_row", x, y, w, h, onFocus) end
  local half = cx + math.floor(cw / 2)
  if onLeft then MenuUI.register(id .. "_l", cx - 8, y, half - cx + 8, h, onLeft) end
  if onRight then MenuUI.register(id .. "_r", half, y, x + w - half, h, onRight) end
end

---------------------------------------------------------------- bars, chips
function UI.xpBar(id, x, y, w, h, pct, opts)
  opts = opts or {}
  local v = Anim.bar(id, math.max(0, math.min(1, pct or 0)))
  if not lg then return end
  x, y, w, h = snap(x), snap(y), snap(w), math.max(4, snap(h))
  set(P.deepNavy); lg.rectangle("fill", x, y, w, h)
  local fw = snap(w * v)
  if fw > 0 then set(opts.color or UI.ACCENT); lg.rectangle("fill", x, y, fw, h) end
end

function UI.ratingBadge(x, y, v, size)
  size = snap(size or 40)
  local c = T.rating(v)
  if not lg then return end
  UI.box(x, y, size, size, c, nil)
  local role = size >= 56 and "numLg" or "numMd"
  local th = (role == "numLg") and 28 or 14
  Typo.draw(tostring(v or "-"), x, y + math.floor((size - th) / 2), role, P.charcoal, { align = "center", w = size })
end

function UI.statBar(id, x, y, w, label, v, opts)
  opts = opts or {}
  local lw, vw = opts.labelW or 120, 40
  local c = opts.color or T.rating(v)
  Typo.draw(label, x, y, "label", P.mutedBlue, { fit = true, w = lw - 8 })
  UI.xpBar("stat:" .. (id or label), x + lw, y + 4, w - lw - vw - 12, 6, (v or 0) / 99, { color = c })
  Typo.draw(tostring(v or 0), x + w - vw, y, "numSm", P.white, { align = "right", w = vw })
end

-- Small tag: TEXT inside a filled chip. col = chip colour (text is dark on light chips).
function UI.chip(text, x, y, col, opts)
  opts = opts or {}
  local w = snap(Typo.width(text, "label") + 16)
  local light = col and (col[1] + col[2] + col[3]) > 1.6
  UI.box(x, y, w, 24, opts.outline and nil or col, opts.outline and col or nil)
  Typo.draw(text, x, y + 6, "label", opts.outline and col or (light and P.charcoal or P.white), { align = "center", w = w })
  return w
end

---------------------------------------------------------------- tile
-- Menu tile (home screen, hubs): surface card, mode-colour strip on top, icon, title, subtitle and an
-- optional status chip. Focus = accent border + 2-unit lift.
-- opts: title, sub, icon, accent, status, statusCol, focused, big (featured tile)
function UI.tile(id, x, y, w, h, opts, action)
  opts = opts or {}
  local focus = opts.focused or MenuUI.hoverId == id
  local pressed = MenuUI.pressedId == id and MenuUI.pressT > 0
  local ty = y - (focus and not pressed and 2 or 0)
  local accent = opts.accent or P.mutedBlue
  if lg then
    local pushed = enter()
    UI.box(x, ty, w, h, focus and C.cardHover or GLASS, focus and UI.ACCENT or P.borderBlue, focus and 4 or 2)
    set(accent); lg.rectangle("fill", snap(x) + 8, snap(ty) + 2, snap(w) - 16, 4)
    local pad = opts.big and 32 or 20
    if opts.icon then Icons.draw(opts.icon, x + pad, ty + pad + 4, opts.big and 64 or 32, { tint = focus and UI.ACCENT or P.cream }) end
    local textY = opts.big and (ty + h - 120) or (ty + h - 52)
    Typo.draw(opts.title, x + pad, textY, opts.big and "h1" or "h3", focus and UI.ACCENT or P.white, { fit = true, w = w - pad * 2 })
    if opts.sub then
      Typo.draw(opts.sub, x + pad, textY + (opts.big and 40 or 22), "label", P.mutedBlue, { fit = true, w = w - pad * 2 })
    end
    if opts.status then
      local cw = snap(Typo.width(opts.status, "label") + 16)
      UI.chip(opts.status, x + w - cw - pad, ty + pad, opts.statusCol or P.success)
    end
    leave(pushed)
  end
  if action then MenuUI.register(id, x, y - 2, w, h + 2, action) end
end

---------------------------------------------------------------- footer
-- Back (left) · key hints (desktop) · optional mid · primary (right).
function UI.footer(hints, back, primary, mid)
  local mobile = UI.mobile()
  local fh = mobile and 76 or T.hdFooterH
  local y = UI.H - fh
  local pad = T.padX
  if lg then                                       -- no bar: buttons float over a stepped fade
    for i = 0, 3 do set(P.deepNavy, 0.16); lg.rectangle("fill", -640, y - 24 + i * 10, UI.W + 1280, fh + 400) end
  end
  local bh = mobile and 52 or 40
  local by = y + snap((fh - bh) / 2)
  local leftX = pad
  if back then
    local bw = mobile and 168 or 132
    UI.button("hd_ft_back", leftX, by, bw, bh, back[1], back[2], { style = "back" })
    leftX = leftX + bw + 24
  end
  local rightX = UI.W - pad
  if primary then
    local pw = math.max(mobile and 220 or 180, snap(Typo.width(primary[1], "h3") + 56))
    rightX = rightX - pw
    UI.button("hd_ft_primary", rightX, by, pw, bh, primary[1], primary[2], { style = "primary", enabled = primary[3] ~= false })
    rightX = rightX - 24
  end
  if mid then
    local mw = mobile and 180 or 160
    UI.button("hd_ft_mid", snap((leftX + rightX - mw) / 2), by, mw, bh, mid[1], mid[2], { style = "default" })
  end
  if hints and not mobile and not mid and lg then
    local hx = leftX
    for _, hnt in ipairs(hints) do
      local kw = snap(Typo.width(hnt[1], "micro") + 16)
      local lw = Typo.width(hnt[2], "micro")
      if hx + kw + lw + 32 > rightX then break end
      local ky = by + snap((bh - 24) / 2)
      UI.box(hx, ky, kw, 24, nil, P.borderBlue)
      Typo.draw(hnt[1], hx, ky + 6, "micro", P.cream, { align = "center", w = kw })
      Typo.draw(hnt[2], hx + kw + 8, ky + 6, "micro", P.mutedBlue)
      hx = hx + kw + lw + 32
    end
  end
  return y
end

function UI.contentBottom() return UI.H - (UI.mobile() and 76 or T.hdFooterH) - 20 end

return UI
