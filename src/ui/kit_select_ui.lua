-- kit_select_ui.lua — Pre-match Kit Selection (1280x720 HD UI) with live baked player sprites,
-- colour swatches, clash validation, referee kit preview, and AUTO KITS.
local T       = require("src.ui.theme")
local Typo    = require("src.ui.typography")
local Anim    = require("src.ui.anim")
local Icons   = require("src.ui.icons")
local UI      = require("src.ui.components")
local MenuUI  = require("src.ui.menu_ui")
local Nations = require("src.data.nations")
local Kits    = require("src.data.kits")
local Color   = require("engine.color")

local KS = {}
local C = T.col
local lg = love and love.graphics

local function drawSwatches(kit, x, y)
  if not lg then return end
  for i, key in ipairs({ "jersey", "jersey2", "shorts", "socks" }) do
    local sy = y + (i - 1) * 24
    lg.setColor(Color.hex(kit[key] or kit.jersey))
    lg.rectangle("fill", x, sy, 18, 18, 4, 4)
    lg.setColor(0, 0, 0, 0.55)
    lg.rectangle("line", x + 0.5, sy + 0.5, 17, 17, 4, 4)
  end
  lg.setColor(1, 1, 1, 1)
end

local function drawSlot(o, row, team, kit, isGK, label, x, y, w, h)
  local focused = (o.row == row)
  local bh = UI.mobile() and 46 or 38
  local stageH = h - bh - 12

  UI.panel(x, y, w, stageH, {
    fill = focused and C.cardHover or C.surfaceGlass,
    border = focused and C.gold or C.line,
    focus = focused,
    radius = 12,
    spine = false,
  })

  Typo.draw(isGK and "GOALKEEPER" or "OUTFIELD", x + 14, y + 12, "micro", focused and C.goldHi or C.text2, { bold = true })

  -- Live player sprite on stadium plinth
  if lg then
    local cx = x + math.floor(w / 2) - 10
    local feet = y + stageH - 36
    UI.set(C.green, 0.16); lg.ellipse("fill", cx, feet + 4, 44, 12)
    UI.set(C.base, 0.55); lg.ellipse("fill", cx, feet + 2, 32, 8)
    local actor = o.actorFor and o.actorFor(team, kit, isGK)
    lg.setColor(1, 1, 1, 1)
    if actor then
      actor:draw("idle", Anim.time(), cx, feet, 4, "front")
    end
    drawSwatches(kit, x + w - 32, y + 16)
  end

  MenuUI.register("ks_slot" .. row, x, y, w, stageH, function() o.onRow(row) end)

  -- Kit cycler controls below sprite
  local by = y + stageH + 10
  local aw = UI.mobile() and 48 or 40
  UI.button("ks_l" .. row, x, by, aw, bh, "<", function() o.onRow(row); o.onChange(row, -1) end, { focused = focused })
  UI.button("ks_r" .. row, x + w - aw, by, aw, bh, ">", function() o.onRow(row); o.onChange(row, 1) end, { focused = focused })
  if lg then
    UI.set(C.base, 0.85); lg.rectangle("fill", x + aw + 6, by, w - 2 * aw - 12, bh, 8, 8)
    UI.set(focused and C.gold or C.line); lg.rectangle("line", x + aw + 6.5, by + 0.5, w - 2 * aw - 13, bh - 1, 8, 8)
  end
  Typo.draw(label, x + aw + 10, by + math.floor((bh - 16) / 2), "label", focused and C.goldHi or C.text, {
    align = "center", w = w - 2 * aw - 20, fit = true, bold = true,
  })
end

local function drawTeamPanel(o, team, isUser, x, y, w, h)
  local acc = isUser and C.gold or C.redHi
  UI.panel(x, y, w, h, { fill = C.card, border = acc, accent = acc, radius = 16 })

  if lg then Nations.drawFlag(team, x + 20, y + 18, 36, 24) end
  Typo.draw(team.name or "", x + 68, y + 17, "h2", C.text, { fit = true, w = w - 180, bold = true })
  Typo.draw(isUser and "YOUR TEAM" or "OPPONENT", x + w - 120, y + 22, "micro", acc, { align = "right", w = 100, bold = true })

  local sel = o.sel
  local fieldKit = isUser and sel.home or sel.away
  local fieldIdx = isUser and sel.homeIndex or sel.awayIndex
  local gkKit = isUser and sel.gkHome or sel.gkAway
  local sw = math.floor((w - 52) / 2)
  local sy, sh = y + 58, h - 74

  drawSlot(o, isUser and 1 or 2, team, fieldKit, false, Kits.OUTFIELD_LABELS[fieldIdx], x + 20, sy, sw, sh)
  drawSlot(o, isUser and 3 or 4, team, gkKit, true, gkKit.label or "KEEPER", x + 32 + sw, sy, sw, sh)
end

function KS.draw(o)
  Anim.enterScreen("kit_select")
  UI.background("friendly", C.gold, { dark = 0.84, atmosphere = 0.85 })
  local top = UI.header(o.eyebrow or "MATCH SETUP  ·  KITS", "KIT SELECTION", {
    icon = "squad",
    accent = C.gold,
  })

  local pad = T.padX
  UI.button("ks_auto", UI.W - pad - 150, 28, 150, UI.mobile() and 44 or 36, "AUTO KITS", o.onAuto, {
    style = "secondary", icon = "check",
  })
  if not o.sel then return end

  local bottom = UI.contentBottom()
  local statusH = 66
  local pw = math.floor((UI.W - pad * 2 - 24) / 2)
  local ph = bottom - top - statusH - 16

  drawTeamPanel(o, o.a, true, pad, top, pw, ph)
  drawTeamPanel(o, o.b, false, pad + pw + 24, top, pw, ph)

  -- Clash validation + Referee kit bar
  local sy = bottom - statusH
  local bad = o.conflicts and #o.conflicts > 0
  UI.panel(pad, sy, UI.W - pad * 2, statusH, {
    fill = C.card, border = bad and C.redHi or C.greenHi, accent = bad and C.redHi or C.greenHi, radius = 12, spine = "left",
  })
  Icons.draw(bad and "redcard" or "check", pad + 20, sy + 19, 28, { tint = bad and C.redHi or C.greenHi })
  if bad then
    Typo.draw("KIT CLASH: " .. o.conflicts[1] .. (#o.conflicts > 1 and (" (+" .. (#o.conflicts - 1) .. " MORE)") or ""),
      pad + 60, sy + 14, "h3", C.redHi, { bold = true })
    Typo.draw("Cycle a kit above or tap AUTO KITS to resolve automatically.", pad + 60, sy + 38, "bodySm", C.text2)
  else
    Typo.draw(o.sel.adjusted and "AUTO-ADJUSTED FOR CONTRAST" or "KITS READY — ZERO COLOUR CLASHES",
      pad + 60, sy + 14, "h3", C.greenHi, { bold = true })
    Typo.draw("Outfield shirts, shorts, socks, goalkeepers and referee verified.", pad + 60, sy + 38, "bodySm", C.text2)
  end

  local ref = o.sel.referee
  if ref and lg then
    Typo.draw("REFEREE: " .. (ref.label or ""), UI.W - pad - 240, sy + 24, "label", C.text2, { align = "right", w = 180 })
    lg.setColor(Color.hex(ref.jersey))
    lg.rectangle("fill", UI.W - pad - 48, sy + 18, 28, 30, 6, 6)
    lg.setColor(1, 1, 1, 0.35)
    lg.rectangle("line", UI.W - pad - 47.5, sy + 18.5, 27, 29, 6, 6)
    lg.setColor(1, 1, 1, 1)
  end

  UI.footer(
    { { "ARROWS", "SELECT / CYCLE" }, { "A", "AUTO KITS" }, { "ENTER", "CONFIRM" }, { "ESC", "BACK" } },
    { "BACK", o.onBack },
    { "CONFIRM KITS", o.onConfirm, not bad }
  )
end

return KS
