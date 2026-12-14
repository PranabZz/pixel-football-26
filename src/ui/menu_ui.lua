-- game/menu_ui.lua — Shared Mobile-First Touch Button Registry & Consistent Navigation Bar (426x240 UI canvas).
-- Keeps desktop keyboard hints intact when Touch.enabled == false; replaces keyboard prompts with
-- large, predictable touch buttons (< BACK, CONFIRM >, steppers, cards) when Touch.enabled == true.
local Pix   = require("src.ui.pixfont")
local Touch = require("src.input.mobile.touch")

local MenuUI = {
  buttons = {},   -- { id, x, y, w, h, action, enabled }
  pressedId = nil,
  pressT = 0,
}

local UW, UH = 426, 240

function MenuUI.isMobile()
  return Touch.enabled == true
end

function MenuUI.begin()
  MenuUI.buttons = {}
end

function MenuUI.register(id, x, y, w, h, action, enabled)
  MenuUI.buttons[#MenuUI.buttons + 1] = {
    id = id, x = x, y = y, w = w, h = h,
    action = action, enabled = (enabled ~= false),
  }
end

-- Draw a crisp touch-friendly 16-bit button and register its exact hit rect
function MenuUI.button(id, x, y, w, h, label, action, opts)
  opts = opts or {}
  local enabled = (opts.enabled ~= false)
  local active = opts.active or false
  local pressed = (MenuUI.pressedId == id and MenuUI.pressT > 0)
  local style = opts.style or "default" -- "primary" | "back" | "accent" | "default"
  local fill, bdr, txtCol
  if not enabled then
    fill, bdr, txtCol = { 0.08, 0.10, 0.14, 0.85 }, { 0.20, 0.24, 0.32, 1 }, { 0.45, 0.50, 0.58, 1 }
  elseif pressed then
    fill, bdr, txtCol = { 0.22, 0.56, 0.82, 1 }, { 1, 0.96, 0.40, 1 }, { 1, 1, 1, 1 }
  elseif style == "primary" then
    fill, bdr, txtCol = { 0.10, 0.52, 0.26, 1 }, { 0.45, 1.00, 0.62, 1 }, { 1, 0.98, 0.72, 1 }
  elseif style == "back" then
    fill, bdr, txtCol = { 0.44, 0.12, 0.16, 1 }, { 0.96, 0.42, 0.46, 1 }, { 1, 0.94, 0.94, 1 }
  elseif style == "accent" then
    fill, bdr, txtCol = { 0.12, 0.36, 0.62, 1 }, { 0.45, 0.90, 1.00, 1 }, { 1, 0.96, 0.42, 1 }
  else
    fill = active and { 0.14, 0.34, 0.56, 1 } or { 0.07, 0.12, 0.20, 0.96 }
    bdr  = active and { 1, 0.92, 0.22, 1 } or { 0.30, 0.48, 0.70, 1 }
    txtCol = active and { 1, 0.95, 0.32, 1 } or { 0.92, 0.96, 1, 1 }
  end
  if love and love.graphics then
    Pix.box(x, y, w, h, fill, bdr)
    local sc = opts.scale or 1
    local fitted = Pix.fit(label or "", w - 8, sc, 1)
    local ty = y + math.floor((h - 7 * sc) / 2)
    Pix.print(fitted, x + 4, ty, sc, txtCol, "center", w - 8, true)
  end
  if action then MenuUI.register(id, x, y, w, h, action, enabled) end
end

-- Consistent Bottom Navigation Bar:
-- Mobile (Touch.enabled): Large predictable < BACK (bottom-left) + CONFIRM / PLAY > (bottom-right) + optional center action!
-- Desktop (not Touch.enabled): Preserves clean keyboard shortcut footer text.
function MenuUI.navBar(desktopHint, backLabel, backAction, confirmLabel, confirmAction, midLabel, midAction)
  if MenuUI.isMobile() then
    local bh = 22
    local by = UH - bh - 2
    if love and love.graphics then
      Pix.box(0, UH - bh - 4, UW, bh + 4, { 0.03, 0.06, 0.11, 0.96 }, nil)
    end
    if backLabel and backAction then
      MenuUI.button("nav_back", 6, by, 84, bh, backLabel, backAction, { style = "back" })
    end
    if midLabel and midAction then
      MenuUI.button("nav_mid", math.floor(UW / 2 - 64), by, 128, bh, midLabel, midAction, { style = "accent" })
    end
    if confirmLabel and confirmAction then
      MenuUI.button("nav_confirm", UW - 122, by, 116, bh, confirmLabel, confirmAction, { style = "primary" })
    end
  else
    if love and love.graphics then
      Pix.box(0, UH - 18, UW, 18, { 0.04, 0.07, 0.13, 1 }, nil)
      Pix.print(Pix.fit(desktopHint or "", UW - 8, 1, 1), 4, UH - 12, 1, { 1, 0.92, 0.25, 1 }, "center", UW - 8)
    end
  end
end

function MenuUI.update(dt)
  if MenuUI.pressT > 0 then
    MenuUI.pressT = math.max(0, MenuUI.pressT - (dt or 0))
    if MenuUI.pressT == 0 then MenuUI.pressedId = nil end
  end
end

-- Hit-test registered buttons (topmost first) with a slight 2px touch forgiveness margin
function MenuUI.hitTest(ux, uy)
  for i = #MenuUI.buttons, 1, -1 do
    local b = MenuUI.buttons[i]
    if b.enabled and ux >= b.x - 2 and ux <= b.x + b.w + 2 and uy >= b.y - 2 and uy <= b.y + b.h + 2 then
      return b
    end
  end
  return nil
end

function MenuUI.tap(ux, uy)
  local b = MenuUI.hitTest(ux, uy)
  if b and b.action then
    MenuUI.pressedId = b.id
    MenuUI.pressT = 0.14
    b.action()
    return true, b.id
  end
  return false, nil
end

return MenuUI
