-- squad_ui.lua — Team Squad List & Player Attribute Profile (1280x720 HD UI) + legacy helpers.
local T       = require("src.ui.theme")
local Typo    = require("src.ui.typography")
local Anim    = require("src.ui.anim")
local Icons   = require("src.ui.icons")
local UI      = require("src.ui.components")
local MenuUI  = require("src.ui.menu_ui")
local Nations = require("src.data.nations")
local Catalog = require("src.gameplay.players.attributes.catalog")
local Match   = require("src.gameplay.match.match")
local Pix     = require("src.ui.pixfont")

local SQ = {}
local C = T.col
local lg = love and love.graphics

local POS_COL = { GK = T.hex("#F5C533"), DEF = T.hex("#38BDF8"), MID = T.hex("#27D17C"), FWD = T.hex("#F25C66") }
SQ.POS_COL = POS_COL

-- Keep legacy helpers intact for any caller that uses them
function SQ.ratingColor(v) return T.rating(v) end
function SQ.badge(x, y, v, big) UI.ratingBadge(x, y, v, big and 42 or 26) end

-- Tactical mini pitch with Starting XI in formation
local function drawMiniPitch(team, cursor, x, y, w, h)
  if not lg then return end
  UI.set(T.hex("#154728")); lg.rectangle("fill", x, y, w, h, 10, 10)
  for k = 0, 5 do
    if k % 2 == 0 then
      UI.set(T.hex("#1A5631"))
      lg.rectangle("fill", x + math.floor(k * w / 6), y, math.ceil(w / 6), h)
    end
  end
  UI.set(C.text, 0.45); lg.setLineWidth(1.5)
  lg.rectangle("line", x + 8, y + 8, w - 16, h - 16)
  lg.line(x + w / 2, y + 8, x + w / 2, y + h - 8)
  lg.circle("line", x + w / 2, y + h / 2, math.floor(h * 0.18))
  lg.rectangle("line", x + 8, y + h * 0.24, w * 0.14, h * 0.52)
  lg.rectangle("line", x + w - 8 - w * 0.14, y + h * 0.24, w * 0.14, h * 0.52)
  lg.setLineWidth(1)

  local f = Match.FORMATIONS[team.formation or "4-4-2"] or Match.FORMATIONS["4-4-2"]
  for i = 1, 11 do
    local p, pos = team.squad and team.squad[i], f.pos[i]
    if p and pos then
      local px = x + math.floor((0.06 + pos[1] * 1.72) * w)
      local py = y + math.floor(pos[2] * (h - 28)) + 14
      local col = POS_COL[p.role] or C.text
      if i == cursor then
        UI.set(C.gold); lg.circle("fill", px, py, 13)
      end
      UI.set(C.base); lg.circle("fill", px, py, 10)
      UI.set(col); lg.circle("fill", px, py, 8)
      Typo.draw(tostring(p.num or i), px - 10, py - 6, "micro", C.ink, { align = "center", w = 20, shadow = false, bold = true })
    end
  end
end
SQ.miniPitch = drawMiniPitch

function SQ.drawSquad(team, cursor, opponent, onPick)
  Anim.enterScreen("squad")
  UI.background("squad", C.cyan, { dark = 0.86, atmosphere = 0.75 })
  local r = team.ratings or {}
  local vs = ""
  if opponent and opponent.ratings and r.ovr then
    local d = r.ovr - opponent.ratings.ovr
    vs = "  ·  VS " .. (opponent.short or "") .. ": " .. ((d > 2 and "FAVOURITES") or (d < -2 and "UNDERDOGS") or "EVEN")
  end
  local top = UI.header("SQUAD  ·  " .. (team.formation or "4-3-3") .. "  ·  " .. ((Match.TACTICS[team.tactic] or {}).name or "BALANCED"):upper() .. vs,
    team.name, { icon = "squad", accent = C.cyan, rightPill = "OVR " .. tostring(r.ovr or "-") })

  local pad = T.padX
  local bottom = UI.contentBottom()
  local bodyH = bottom - top
  local leftW = 730
  local rightX = pad + leftW + 24
  local rightW = UI.W - pad - rightX

  -- Left: Squad table
  UI.panel(pad, top, leftW, bodyH, { fill = C.card, border = C.lineHi, radius = 14, spine = false })
  Typo.draw("#", pad + 18, top + 14, "micro", C.muted)
  Typo.draw("POS", pad + 56, top + 14, "micro", C.muted)
  Typo.draw("PLAYER NAME", pad + 120, top + 14, "micro", C.muted)
  Typo.draw("OVR", pad + 440, top + 14, "micro", C.muted, { align = "right", w = 44 })
  Typo.draw("PLAYING STYLE", pad + 506, top + 14, "micro", C.muted)

  local n = #(team.squad or {})
  local rowH = UI.mobile() and 34 or 28
  local visible = math.floor((bodyH - 44) / rowH)
  local first = 1
  if n > visible then first = math.max(1, math.min(n - visible + 1, cursor - math.floor(visible / 2))) end

  local y = top + 36
  for i = first, math.min(n, first + visible - 1) do
    local p = team.squad[i]
    local sel = (i == cursor)
    local isSub = (i > 11)
    if lg then
      if sel then
        UI.set(C.hover, 0.95); lg.rectangle("fill", pad + 10, y, leftW - 20, rowH - 2, 6, 6)
        UI.set(C.gold); lg.rectangle("fill", pad + 10, y + 3, 4, rowH - 8, 2, 2)
      elseif i % 2 == 0 then
        UI.set(C.base, 0.35); lg.rectangle("fill", pad + 10, y, leftW - 20, rowH - 2, 4, 4)
      end
    end
    Typo.draw(tostring(p.num or i), pad + 18, y + 6, "numSm", C.muted)
    Typo.draw(p.role or "", pad + 56, y + 7, "micro", POS_COL[p.role] or C.text2, { bold = true })
    Typo.draw(p.name .. (isSub and "  (SUB)" or ""), pad + 120, y + 6, "bodySm", sel and C.goldHi or (isSub and C.text2 or C.text), { fit = true, w = 310, bold = sel })
    Typo.draw(tostring(p.ovr or 0), pad + 440, y + 5, "numSm", T.rating(p.ovr), { align = "right", w = 44, bold = true })
    Typo.draw(Catalog.style(p.role, p.attrs), pad + 506, y + 7, "micro", C.text2, { fit = true, w = 200 })
    MenuUI.register("sq_row" .. i, pad + 10, y, leftW - 20, rowH, function()
      if onPick then onPick(i) end
    end)
    y = y + rowH
  end

  -- Right: Formation pitch + selected player card
  local pitchH = 240
  UI.panel(rightX, top, rightW, pitchH, { fill = C.card, border = C.lineHi, radius = 14, spine = false })
  drawMiniPitch(team, cursor, rightX + 12, top + 12, rightW - 24, pitchH - 24)

  local p = team.squad and team.squad[cursor]
  if p then
    local py = top + pitchH + 16
    local ph = bottom - py
    UI.panel(rightX, py, rightW, ph, { fill = C.card, border = C.gold, accent = POS_COL[p.role] or C.gold, radius = 14 })
    Typo.draw("#" .. tostring(p.num or cursor) .. "  ·  " .. (p.role or ""), rightX + 18, py + 16, "micro", POS_COL[p.role] or C.goldHi, { bold = true })
    Typo.draw(p.name, rightX + 18, py + 34, "h2", C.text, { fit = true, w = rightW - 96, bold = true })
    UI.ratingBadge(rightX + rightW - 62, py + 16, p.ovr, 44)
    local stats = p.role == "GK"
      and { { "DIVING", p.attrs.gkDiving }, { "REFLEXES", p.attrs.gkReflexes }, { "HANDLING", p.attrs.gkHandling }, { "POSITIONING", p.attrs.gkPositioning } }
      or  { { "PACE", p.attrs.speed }, { "SHOOTING", p.attrs.finishing }, { "PASSING", p.attrs.shortPassing }, { "DRIBBLING", p.attrs.dribbling }, { "TACKLING", p.attrs.tackling } }
    local sy2 = py + 78
    for _, st in ipairs(stats) do
      if sy2 + 22 > py + ph - 12 then break end
      UI.statBar("sqp_" .. st[1], rightX + 18, sy2, rightW - 36, st[1], st[2] or 50, { labelW = 110 })
      sy2 = sy2 + 24
    end
  end

  UI.footer(
    { { "UP/DN", "PLAYER" }, { "ENTER", "FULL PROFILE" }, { "ESC", "BACK" } },
    { "BACK", function() love.keypressed("escape") end },
    { "PLAYER PROFILE", function() love.keypressed("return") end }
  )
end

function SQ.drawProfile(p, team, groupIdx, onGroup)
  Anim.enterScreen("player_profile")
  UI.background("squad", POS_COL[p.role] or C.gold, { dark = 0.86, atmosphere = 0.75 })
  local top = UI.header((team.name or ""):upper() .. "  ·  #" .. tostring(p.num or "") .. "  ·  " .. (p.role or ""),
    p.name, { icon = "profile", accent = POS_COL[p.role] or C.gold, rightPill = "OVR " .. tostring(p.ovr or 0) })

  local pad = T.padX
  local bottom = UI.contentBottom()
  local groups = Catalog.GROUPS
  local gNames = {}
  for i, g in ipairs(groups) do gNames[i] = g.label end
  groupIdx = math.max(1, math.min(#groups, groupIdx or 1))

  UI.tabs("prof_grp", gNames, groupIdx, pad, top, UI.W - pad * 2, 40, onGroup, { accent = POS_COL[p.role] or C.gold })

  local bodyY = top + 56
  local bodyH = bottom - bodyY
  local leftW = 720
  local rightX = pad + leftW + 24
  local rightW = UI.W - pad - rightX

  -- Left: Attribute bars for selected group
  local grp = groups[groupIdx]
  UI.panel(pad, bodyY, leftW, bodyH, {
    fill = C.card, border = C.lineHi, title = (grp.label or "ATTRIBUTES") .. " ATTRIBUTES", icon = "statistics", accent = C.cyan, radius = 14,
  })
  local ay = bodyY + 56
  for _, key in ipairs(grp.keys or {}) do
    local meta = Catalog.BY_KEY and Catalog.BY_KEY[key]
    local lbl = (meta and meta.label) or key:upper()
    UI.statBar("prof_" .. key, pad + 24, ay, leftW - 48, lbl, (p.attrs and p.attrs[key]) or 50, { labelW = 190 })
    ay = ay + 34
  end

  -- Right: Player Style, Weak Foot, Strengths & Weaknesses
  UI.panel(rightX, bodyY, rightW, bodyH, {
    fill = C.card, border = C.lineHi, title = "SCOUTING REPORT", icon = "recruitment", accent = C.gold, radius = 14,
  })
  local sy = bodyY + 56
  Typo.draw("PLAYING STYLE", rightX + 20, sy, "micro", C.muted)
  Typo.draw(Catalog.style(p.role, p.attrs), rightX + 20, sy + 18, "h2", C.goldHi, { bold = true })
  sy = sy + 64
  Typo.draw("WEAK FOOT", rightX + 20, sy, "micro", C.muted)
  local wf = (p.attrs and p.attrs.weakFoot) or 3
  Typo.draw(tostring(wf) .. " / 5 STARS", rightX + 20, sy + 18, "h3", C.text, { bold = true })
  sy = sy + 62

  local strengths, weaknesses = Catalog.strengthsWeaknesses(p.role, p.attrs, 3)
  Typo.draw("KEY STRENGTHS", rightX + 20, sy, "micro", C.greenHi, { bold = true })
  sy = sy + 20
  for i = 1, math.min(3, #(strengths or {})) do
    local k = strengths[i]
    local lbl = (Catalog.LABEL and Catalog.LABEL[k]) or tostring(k)
    Typo.draw("+ " .. lbl:upper(), rightX + 24, sy, "bodySm", C.text)
    sy = sy + 22
  end
  sy = sy + 16
  Typo.draw("AREAS TO IMPROVE", rightX + 20, sy, "micro", C.amber, { bold = true })
  sy = sy + 20
  for i = 1, math.min(3, #(weaknesses or {})) do
    local k = weaknesses[i]
    local lbl = (Catalog.LABEL and Catalog.LABEL[k]) or tostring(k)
    Typo.draw("- " .. lbl:upper(), rightX + 24, sy, "bodySm", C.text2)
    sy = sy + 22
  end

  UI.footer(
    { { "L/R", "CATEGORY" }, { "ESC", "BACK TO SQUAD" } },
    { "BACK", function() love.keypressed("escape") end }
  )
end

return SQ
