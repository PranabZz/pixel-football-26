-- title_ui.lua — The title screen of an arcade football game (not a dashboard):
--   * night-stadium scene (src/ui/scene.lua) with floodlights, crowd flashes and drifting slabs
--   * logo top-left, a big mode list on the left (no cards): a lime slab slides to the chosen mode,
--     a pixel ball is the cursor, the chosen mode shows one short line of description
--   * the hero player large on the right, over a mode-coloured slab and a giant mode number
--   * secondary items (Power Lab, Progression, Profile, Settings, Dev) as a slim text row at the bottom
-- main.lua owns selection + actions (Title.ITEMS order and ids are the contract).
local T      = require("src.ui.theme")
local Typo   = require("src.ui.typography")
local UI     = require("src.ui.components")
local Anim   = require("src.ui.anim")
local Scene  = require("src.ui.scene")
local MenuUI = require("src.ui.menu_ui")

local Title = {}
local P = T.pal
local lg = love and love.graphics

Title.ITEMS = {
  { id = "ko",          lbl = "KICK-OFF",     sub = "Pick two nations and play a quick match." },
  { id = "wc",          lbl = "WORLD CUP",    sub = "Groups, knockouts and one trophy." },
  { id = "lg",          lbl = "WORLD LEAGUE", sub = "A full home-and-away season." },
  { id = "cc",          lbl = "CLUB CAREER",  sub = "Build a club up from Division 2." },
  { id = "pvp",         lbl = "LOCAL PVP",    sub = "1v1 against a friend on the same Wi-Fi." },
  { id = "powers",      lbl = "POWER LAB" },
  { id = "progression", lbl = "PROGRESSION" },
  { id = "profile",     lbl = "PROFILE" },
  { id = "tr",          lbl = "TRAINING",     sub = "Lessons, drills and skill games." },
  { id = "set",         lbl = "SETTINGS" },
  { id = "dev",         lbl = "DEV" },
}
Title.CARDS = 9
Title.MAIN = { 1, 2, 3, 4, 5, 9 }          -- big list, top to bottom
Title.SECOND = { 6, 7, 8, 10, 11 }         -- bottom text row, left to right

local function indexOf(list, v) for i, x in ipairs(list) do if x == v then return i end end end

-- Keyboard: up/down walk the big list (down from the last mode drops into the bottom row);
-- left/right walk the bottom row, up from it returns to the list.
function Title.move(sel, key)
  local m, s = indexOf(Title.MAIN, sel), indexOf(Title.SECOND, sel)
  if m then
    if key == "up" then return Title.MAIN[m - 1] or Title.MAIN[#Title.MAIN] end
    if key == "down" then return Title.MAIN[m + 1] or Title.SECOND[1] end
    if key == "right" then return Title.SECOND[1] end
  elseif s then
    if key == "left" then return Title.SECOND[s - 1] or sel end
    if key == "right" then return Title.SECOND[s + 1] or sel end
    if key == "up" then return Title.MAIN[#Title.MAIN] end
  end
  return sel
end

local STATUS = { wc = "wcSave", lg = "lgSave", cc = "ccSave" }
local LIST_X, LIST_Y, ROW = 64, 214, 64

local function slab(x, y, w, h, lean, col, a)
  if not lg then return end
  UI.set(col, a)
  lg.polygon("fill", UI.snap(x + lean), UI.snap(y), UI.snap(x + w + lean), UI.snap(y), UI.snap(x + w), UI.snap(y + h), UI.snap(x), UI.snap(y + h))
end

-- info: wcSave/lgSave/ccSave, accountLv, accountPct, powersUnlocked, powersTotal, trainPct
function Title.draw(sel, info, onActivate)
  info = info or {}
  Anim.enterScreen("title", 0.5)
  local t = Anim.time()
  local it = Title.ITEMS[sel] or Title.ITEMS[1]
  local accent = T.mode[it.id] or UI.ACCENT
  UI.background("title", accent)

  -- hero side: mode-coloured slab, giant mode number, the player
  local heroIn = Anim.stagger(3, 0.08, 0.6)
  local hx = UI.snap(1280 - heroIn * 540)
  local mi = indexOf(Title.MAIN, sel)
  slab(hx + 20, 120, 520, 520, 90, accent, 0.16)
  slab(hx + 70, 150, 420, 470, 70, accent, 0.10)
  if mi and lg then
    lg.push(); lg.translate(hx + 60, 140); lg.scale(3, 3)
    Typo.draw(("%02d"):format(mi), 0, 0, "display", P.white, { alpha = 0.07 })
    lg.pop()
  end
  Scene.drawHero(hx + 70, 196, t, 1, nil, 8)

  -- logo
  local lo = Anim.stagger(1, 0, 0.45)
  local ly = UI.snap(40 - (1 - lo) * 90)
  Typo.draw("PIXEL", LIST_X, ly, "display", P.white, { shadow = true })
  Typo.draw("FOOTBALL", LIST_X, ly + 50, "display", UI.ACCENT, { shadow = true })
  local fw = Typo.width("FOOTBALL", "display")
  slab(LIST_X + fw + 18, ly + 54, 74, 40, 12, P.white, 1)
  Typo.draw("26", LIST_X + fw + 24, ly + 60, "h1", P.charcoal, { align = "center", w = 70 })

  -- big mode list (a dark lean slab behind it keeps the copy readable over the crowd)
  slab(-700, 196, 1300, 400, 110, P.charcoal, 0.5)
  local slabY = Anim.damp("title_slab_y", LIST_Y + ((mi or 1) - 1) * ROW, 18)
  local mainFocus = mi ~= nil
  local selW = Typo.width(it.lbl, "h1")
  if mainFocus then
    local pressed = MenuUI.pressedId == ("t_main" .. sel) and MenuUI.pressT > 0
    local w = Anim.damp("title_slab_w", selW + 96, 18)
    slab(LIST_X - 24 + (pressed and 6 or 0), slabY - 10, w, 52, 14, UI.ACCENT, 1)
    UI.cursor(LIST_X - 58 + math.floor(math.sin(t * 7) * 1.5 + 0.5) * 2, slabY + 2, nil, 4)
  end
  for i, idx in ipairs(Title.MAIN) do
    local item = Title.ITEMS[idx]
    local e = Anim.stagger(3 + i, 0.06, 0.32)
    local x, y = UI.snap(LIST_X - (1 - e) * 220), LIST_Y + (i - 1) * ROW
    local on = idx == sel
    Typo.draw(item.lbl, x, y, "h1", on and P.charcoal or P.cream, { alpha = on and 1 or (0.62 * e) })
    if STATUS[item.id] and info[STATUS[item.id]] then
      UI.chip("CONTINUE", x + Typo.width(item.lbl, "h1") + (on and 92 or 20), y + 6, P.success)
    elseif item.id == "tr" and info.trainPct then
      UI.chip(info.trainPct .. "%", x + Typo.width(item.lbl, "h1") + (on and 92 or 20), y + 6, P.borderBlue)
    end
    MenuUI.register("t_main" .. idx, LIST_X - 30, y - 10, 560, ROW - 4, function() onActivate(idx) end)
  end
  if mainFocus and it.sub then
    Typo.draw(it.sub, LIST_X, LIST_Y + #Title.MAIN * ROW + 10, "body", P.cream)
  end

  -- account level, top right
  local rx = UI.W - 56
  Typo.draw("LV " .. (info.accountLv or 1), rx - 200, 50, "numLg", P.white, { shadow = true })
  UI.xpBar("t_acc", rx - 104, 62, 104, 8, info.accountPct or 0)

  -- secondary row
  local sx, sy = LIST_X, 650
  for i, idx in ipairs(Title.SECOND) do
    local item = Title.ITEMS[idx]
    local lbl = item.lbl
    if item.id == "powers" and info.powersUnlocked then lbl = lbl .. "  " .. info.powersUnlocked .. "/" .. (info.powersTotal or 20) end
    local w = Typo.width(lbl, "h3")
    local on = idx == sel or MenuUI.hoverId == ("t_sec" .. idx)
    local e = Anim.stagger(10 + i, 0.05, 0.3)
    local y = UI.snap(sy + (1 - e) * 60)
    Typo.draw(lbl, sx, y, "h3", on and UI.ACCENT or P.mutedBlue, { shadow = true })
    if on and lg then UI.set(UI.ACCENT); lg.rectangle("fill", sx, y + 22, UI.snap(w), 4) end
    MenuUI.register("t_sec" .. idx, sx - 8, sy - 12, w + 16, 44, function() onActivate(idx) end)
    sx = sx + UI.snap(w) + 44
  end
  if not UI.mobile() then
    Typo.draw("ARROWS MOVE   ENTER OPEN   ESC QUIT", UI.W - 56 - 420, 696, "micro", P.mutedBlue, { align = "right", w = 420 })
  end
end

Title.drawMobile = Title.draw

return Title
