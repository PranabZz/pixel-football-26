-- title_ui.lua — Main menu: four game-mode cards over the stadium key art, Settings / Developer Mode secondary.
-- Items (ids): ko, wc, lg, tr (cards)  set, dev (top-right). main.lua owns selection + actions.
local Kit   = require("src.ui.kit")
local T     = require("src.ui.theme")
local Pix   = require("src.ui.pixfont")
local MenuUI = require("src.ui.menu_ui")

local UI = {}
local C = T.col
local UW, UH = T.UW, T.UH

UI.ITEMS = {
  { id = "ko",  lbl = "KICK-OFF",        sub = "Two nations, one match" },
  { id = "wc",  lbl = "WORLD CUP",       sub = "Groups, then knockouts" },
  { id = "lg",  lbl = "WORLD LEAGUE",    sub = "Home and away season" },
  { id = "tr",  lbl = "TRAINING",        sub = "Lessons and free roam" },
  { id = "set", lbl = "SETTINGS" },
  { id = "dev", lbl = "DEVELOPER" },
}
UI.CARDS = 4

-- Keyboard navigation over the layout: cards row (1..4) and top-right row (5,6).
function UI.move(sel, key)
  if sel <= UI.CARDS then
    if key == "left" then return (sel - 2) % UI.CARDS + 1 end
    if key == "right" then return sel % UI.CARDS + 1 end
    if key == "up" then return sel <= 2 and 5 or 6 end
    return sel
  end
  if key == "left" or key == "right" then return sel == 5 and 6 or 5 end
  if key == "down" then return sel == 5 and 1 or 4 end
  return sel
end

---------------------------------------------------------------- pixel icons (24x24, drawn in code)
local function px(c, x, y, w, h) Kit.set(c); Kit.rect(x, y, w, h) end

local ICON = {}
function ICON.ko(x, y)  Pix.ballIcon(x + 2, y + 2, 2) end
function ICON.wc(x, y, c)   -- trophy
  px(c, x + 6, y + 2, 12, 9); px(c, x + 3, y + 3, 3, 5); px(c, x + 18, y + 3, 3, 5)
  px(c, x + 8, y + 11, 8, 3); px(c, x + 10, y + 14, 4, 4); px(c, x + 7, y + 18, 10, 3)
  px(C.base, x + 8, y + 4, 2, 5)
end
function ICON.lg(x, y, c)   -- league table
  for i = 0, 4 do
    px(i == 0 and c or C.text2, x + 2, y + 3 + i * 4, 4, 2)
    px(i == 0 and c or C.muted, x + 8, y + 3 + i * 4, 14 - i, 2)
  end
end
function ICON.tr(x, y, c)   -- training cone + pole
  px(c, x + 9, y + 4, 6, 4); px(C.text, x + 8, y + 8, 8, 3); px(c, x + 7, y + 11, 10, 5)
  px(C.text, x + 6, y + 16, 12, 2); px(c, x + 4, y + 18, 16, 3)
end

---------------------------------------------------------------- draw
-- info: { wcSave, lgSave, wcLine, lgLine }, sel: focused item, onActivate(i): open item i.
local lift = { 0, 0, 0, 0 }

local function statusOf(it, info)
  if it.id == "wc" and info.wcSave then return info.wcLine or "CONTINUE" end
  if it.id == "lg" and info.lgSave then return info.lgLine or "CONTINUE" end
end

-- Touch layout: logo + big Settings / Developer on the left, a 2x2 grid of large mode cards on the right.
-- Every card is a single tap target (no hover, no focus-then-tap); each ends in a clear action bar.
function UI.drawMobile(sel, info, onActivate)
  Kit.background("menu")
  local Brand = require("src.ui.brand")
  local m, gap = T.margin, 6
  local lw = 150
  if not Brand.drawLogo("primary", m, 14, lw, 48, 0, 0.5) then Pix.arcadeTitle("PIXEL FOOTBALL", m, 24, 2, "left") end
  Kit.text("INTERNATIONAL FOOTBALL", m, 70, C.text2)
  local bh = 26
  Kit.button("t_set", m, UH - m - 2 * bh - gap, lw, bh, "SETTINGS", function() onActivate(5) end, { focused = sel == 5 })
  Kit.button("t_dev", m, UH - m - bh, lw, bh, "DEVELOPER MODE", function() onActivate(6) end, { focused = sel == 6, style = "back" })
  local gx = m + lw + 10
  local cw = math.floor((UW - m - gx - gap) / 2)
  local ch = math.floor((UH - 2 * m - gap) / 2)
  for i = 1, UI.CARDS do
    local it = UI.ITEMS[i]
    local x, y = gx + ((i - 1) % 2) * (cw + gap), m + math.floor((i - 1) / 2) * (ch + gap)
    local acc = T.mode[it.id]
    local focus = i == sel
    local pressed = MenuUI.pressedId == ("t_card" .. i) and MenuUI.pressT > 0
    Kit.set(pressed and C.hover or C.surface, 0.94); Kit.rect(x, y, cw, ch)
    Kit.set(acc); Kit.rect(x, y, cw, 3)
    Kit.set(focus and C.gold or C.line); Kit.outline(x, y, cw, ch)
    ICON[it.id](x + 8, y + 10, acc)
    Kit.text(Kit.fit(it.lbl, cw - 44), x + 38, y + 14, C.text)
    Pix.printWrapped(it.sub:upper(), x + 38, y + 25, 1, C.text2, "left", cw - 44, 2)
    local status = statusOf(it, info)
    local barH = 18
    Kit.set(status and C.green or acc, status and 0.9 or 0.85); Kit.rect(x + 6, y + ch - barH - 6, cw - 12, barH)
    Kit.text(status or (i == 1 and "PLAY NOW" or "OPEN"), x + 6, y + ch - barH - 6 + 6, C.base, "center", cw - 12)
    MenuUI.register("t_card" .. i, x, y, cw, ch, function() onActivate(i) end)
  end
end

function UI.draw(sel, info, onActivate)
  if Kit.mobile() then return UI.drawMobile(sel, info, onActivate) end
  local dt = love.timer.getDelta()
  Kit.background("menu")
  local Brand = require("src.ui.brand")
  if not Brand.drawLogo("primary", 12, 12, 190, 60, 0, 0.5) then
    Pix.arcadeTitle("PIXEL FOOTBALL", 12, 24, 2, "left")
  end

  -- secondary: settings / developer (top-right, deliberately smaller than the modes)
  local mobile = Kit.mobile()
  local bh = mobile and 20 or 14
  Kit.button("t_set", UW - 12 - 152, 12, 72, bh, "SETTINGS", function() onActivate(5) end, { focused = sel == 5 })
  Kit.button("t_dev", UW - 12 - 76, 12, 76, bh, "DEVELOPER", function() onActivate(6) end, { focused = sel == 6, style = "back" })

  -- mode cards
  local n, gap, m = UI.CARDS, 8, T.margin
  local cw = math.floor((UW - 2 * m - (n - 1) * gap) / n)
  local ch = mobile and 96 or 90
  local cy0 = (mobile and UH - 10 or UH - T.footerH - 8) - ch
  Kit.text("SELECT A MODE", m, cy0 - 14, C.text2)
  for i = 1, n do
    local it = UI.ITEMS[i]
    local focus = (i == sel)
    lift[i] = lift[i] + ((focus and 3 or 0) - lift[i]) * math.min(1, dt * 18)
    local x, y = m + (i - 1) * (cw + gap), cy0 - math.floor(lift[i] + 0.5)
    local acc = T.mode[it.id]
    Kit.set(focus and C.raised or C.surface, focus and 0.98 or 0.92); Kit.rect(x, y, cw, ch)
    Kit.set(acc); Kit.rect(x, y, cw, 2)
    Kit.set(focus and C.gold or C.line); Kit.outline(x, y, cw, ch)
    ICON[it.id](x + 8, y + 12, acc)
    Kit.text(Kit.fit(it.lbl, cw - 16), x + 8, y + 44, focus and C.gold or C.text)
    Pix.printWrapped(it.sub:upper(), x + 8, y + 55, 1, C.text2, "left", cw - 14, 2)
    -- status line: saved progress beats the generic call to action
    local status, sc = nil, C.muted
    if it.id == "wc" and info.wcSave then status, sc = info.wcLine or "CONTINUE", C.greenHi
    elseif it.id == "lg" and info.lgSave then status, sc = info.lgLine or "CONTINUE", C.greenHi end
    if status then
      Kit.set(C.green, 0.22); Kit.rect(x + 6, y + ch - 18, cw - 12, 12)
      Kit.text(Kit.fit(status, cw - 16), x + 8, y + ch - 15, sc)
    elseif focus then
      Kit.text(mobile and "TAP TO PLAY" or "ENTER TO PLAY", x + 8, y + ch - 15, C.gold)
    end
    MenuUI.register("t_card" .. i, x, cy0 - 3, cw, ch + 3, function() onActivate(i) end)
  end

  if not mobile then
    Kit.footer({ { "ARROWS", "SELECT" }, { "ENTER", "OPEN" }, { "ESC", "QUIT" } })
  end
end

return UI
