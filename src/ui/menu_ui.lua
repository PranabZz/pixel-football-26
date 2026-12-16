-- game/menu_ui.lua — Shared Mobile-First Touch Button Registry & Consistent Navigation Bar (426x240 UI canvas).
-- Keeps desktop keyboard hints intact when Touch.enabled == false; replaces keyboard prompts with
-- large, predictable touch buttons (< BACK, CONFIRM >, steppers, cards) when Touch.enabled == true.
local Pix   = require("src.ui.pixfont")
local Touch = require("src.input.mobile.touch")

local MenuUI = {
  buttons = {},   -- { id, x, y, w, h, action, enabled }
  pressedId = nil,
  pressT = 0,
  hoverId = nil,
  hdMode = false, -- true when current frame is rendered in 1280x720 HD UI space
}

local UW, UH = 426, 240

function MenuUI.isMobile()
  return Touch.enabled == true
end

function MenuUI.begin(hd)
  MenuUI.buttons = {}
  MenuUI.hdMode = (hd == true)
end

function MenuUI.hover(ux, uy)
  local b = MenuUI.hitTest(ux, uy)
  MenuUI.hoverId = b and b.id or nil
  return MenuUI.hoverId
end

function MenuUI.register(id, x, y, w, h, action, enabled)
  MenuUI.buttons[#MenuUI.buttons + 1] = {
    id = id, x = x, y = y, w = w, h = h,
    action = action, enabled = (enabled ~= false),
  }
end

-- Button: drawn by the design system (src/ui/kit.lua). Kept for older screens; style "accent" = default.
function MenuUI.button(id, x, y, w, h, label, action, opts)
  opts = opts or {}
  local style = (opts.style == "primary" or opts.style == "back") and opts.style or "default"
  require("src.ui.kit").button(id, x, y, w, h, label, action,
    { style = style, focused = opts.active, enabled = opts.enabled, scale = opts.scale })
end

-- "UP/DN:SECTION  L/R:PICK" -> { {"UP/DN","SECTION"}, {"L/R","PICK"} }
local function parseHints(s)
  local out = {}
  for part in (s or ""):gmatch("[^%s][^:]-:[^%s]+[^ ]*") do
    local k, v = part:match("^(.-):(.*)$")
    if k and v and k ~= "" then out[#out + 1] = { k, v } end
  end
  return out
end
MenuUI.parseHints = parseHints

-- Bottom bar (design-system footer): desktop shows key caps + clickable back/confirm; mobile shows big buttons.
function MenuUI.navBar(desktopHint, backLabel, backAction, confirmLabel, confirmAction, midLabel, midAction)
  require("src.ui.kit").footer(parseHints(desktopHint),
    backLabel and backAction and { backLabel, backAction } or nil,
    confirmLabel and confirmAction and { confirmLabel, confirmAction } or nil,
    midLabel and midAction and { midLabel, midAction } or nil)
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
