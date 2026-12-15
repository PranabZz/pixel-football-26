-- kit_select_ui.lua — Pre-match kit selection: both teams side by side on real player sprites
-- (outfield + goalkeeper), arrows to cycle HOME / AWAY / THIRD and keeper kits, live clash warnings,
-- AUTO recommendation. Pure view: main.lua owns the selection (src/data/kits.lua) and passes callbacks.
-- o = { a, b, sel, row, conflicts, actorFor(team, kit, isGK), onRow(row), onChange(row, dir),
--       onAuto(), onConfirm(), onBack(), eyebrow }
local Kit     = require("src.ui.kit")
local T       = require("src.ui.theme")
local MenuUI  = require("src.ui.menu_ui")
local Nations = require("src.data.nations")
local Kits    = require("src.data.kits")
local Color   = require("engine.color")

local UI = {}
local C = T.col
local UW = T.UW
local lg = love and love.graphics

local function swatches(kit, x, y)
  for i, key in ipairs({ "jersey", "jersey2", "shorts", "socks" }) do
    lg.setColor(Color.hex(kit[key] or kit.jersey))
    lg.rectangle("fill", x, y + (i - 1) * 9, 7, 7)
    lg.setColor(0, 0, 0, 0.6); lg.rectangle("line", x + 0.5, y + (i - 1) * 9 + 0.5, 6, 6)
  end
end

-- One kit slot: sprite on a small plinth, colour swatches, < LABEL > cycler.
local function slot(o, row, team, kit, isGK, label, x, y, w, h)
  local focused = o.row == row
  local mobile = Kit.mobile()
  local bh = mobile and 20 or 14
  if focused then Kit.set(C.hover); Kit.rect(x, y, w, h - bh - 2) end
  local cx, feet = x + math.floor(w / 2) - 4, y + h - bh - 8
  lg.setColor(0, 0, 0, 0.35); lg.ellipse("fill", cx, feet, 14, 3)
  local actor = o.actorFor and o.actorFor(team, kit, isGK)
  lg.setColor(1, 1, 1, 1)
  if actor then actor:draw("idle", (love.timer and love.timer.getTime() or 0), cx, feet, 2, "front") end
  swatches(kit, x + w - 11, y + 6)
  Kit.text(isGK and "KEEPER" or "OUTFIELD", x + 4, y + 4, C.text2)
  -- cycler
  local by = y + h - bh
  local aw = mobile and 22 or 16
  Kit.button("ks_l" .. row, x, by, aw, bh, "<", function() o.onRow(row); o.onChange(row, -1) end, { focused = focused })
  Kit.button("ks_r" .. row, x + w - aw, by, aw, bh, ">", function() o.onRow(row); o.onChange(row, 1) end, { focused = focused })
  Kit.set(focused and C.gold or C.line); Kit.outline(x + aw + 2, by, w - 2 * aw - 4, bh)
  Kit.text(Kit.fit(label, w - 2 * aw - 8), x + aw + 2, by + math.floor((bh - 7) / 2), focused and C.gold or C.text, "center", w - 2 * aw - 4)
  MenuUI.register("ks_slot" .. row, x, y, w, h - bh - 2, function() o.onRow(row) end)
end

local function teamPanel(o, team, isUser, x, y, w, h)
  local tagCol = isUser and C.gold or C.redHi
  Kit.panel(x, y, w, h, { line = tagCol })
  Nations.drawFlag(team, x + 6, y + 5, 15, 10)
  Kit.text(Kit.fit((team.name or ""):upper(), w - 70), x + 26, y + 7, C.text)
  local tag = isUser and "YOUR TEAM" or "OPPONENT"
  Kit.text(tag, x + w - 6 - 60, y + 7, tagCol, "right", 60)
  local sel = o.sel
  local fieldKit = isUser and sel.home or sel.away
  local fieldIdx = isUser and sel.homeIndex or sel.awayIndex
  local gkKit = isUser and sel.gkHome or sel.gkAway
  local sw = math.floor((w - 18) / 2)
  local sy, sh = y + 20, h - 24
  slot(o, isUser and 1 or 2, team, fieldKit, false, Kits.OUTFIELD_LABELS[fieldIdx], x + 6, sy, sw, sh)
  slot(o, isUser and 3 or 4, team, gkKit, true, gkKit.label or "KEEPER", x + 12 + sw, sy, sw, sh)
end

function UI.draw(o)
  Kit.background()
  Kit.header(o.eyebrow or "MATCH SETUP", "KIT SELECTION")
  local mobile = Kit.mobile()
  local bh = mobile and 20 or 14
  Kit.button("ks_auto", UW - T.margin - 78, 10, 78, bh, "AUTO KITS", o.onAuto, { style = "accent" })
  if not o.sel then return end
  local m = T.margin
  local bottom = Kit.contentBottom()
  local statusH = 24
  local y = T.headerH + 4
  local pw = math.floor((UW - 2 * m - 8) / 2)
  local ph = bottom - y - statusH - 4
  teamPanel(o, o.a, true, m, y, pw, ph)
  teamPanel(o, o.b, false, m + pw + 8, y, pw, ph)
  -- status: clashes (red) or all clear (green) + referee kit
  local sy = bottom - statusH
  local bad = o.conflicts and #o.conflicts > 0
  Kit.panel(m, sy, UW - 2 * m, statusH, { line = bad and C.redHi or C.green })
  if bad then
    Kit.text("CLASH: " .. o.conflicts[1] .. (#o.conflicts > 1 and ("  (+" .. (#o.conflicts - 1) .. " MORE)") or ""), m + 6, sy + 4, C.redHi)
    Kit.text("CHANGE A KIT OR TAP AUTO KITS", m + 6, sy + 14, C.text2)
  else
    Kit.text(o.sel.adjusted and "AUTO-PICKED TO AVOID A CLASH" or "NO COLOUR CLASHES", m + 6, sy + 4, C.greenHi)
    Kit.text("SHIRTS, SHORTS, SOCKS AND KEEPERS CHECKED", m + 6, sy + 14, C.text2)
  end
  local ref = o.sel.referee
  if ref then
    Kit.text("REFEREE " .. (ref.label or ""), UW - m - 120, sy + 9, C.text2, "right", 100)
    lg.setColor(Color.hex(ref.jersey)); lg.rectangle("fill", UW - m - 16, sy + 7, 8, 10)
  end
  Kit.footer({ { "ARROWS", "ROW / KIT" }, { "A", "AUTO" }, { "ENTER", "CONFIRM" } },
    { "BACK", o.onBack }, { "CONFIRM KITS", o.onConfirm, not bad })
end

return UI
