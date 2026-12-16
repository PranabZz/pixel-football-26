-- team_select_ui.lua — Modern Arcade Team Selection (1280x720 HD UI).
-- Features continent tabs, live search, spacious nation cards with flags & OVR badges,
-- YOUR TEAM / OPPONENT slots, head-to-head comparison & key players panel.
local T       = require("src.ui.theme")
local Typo    = require("src.ui.typography")
local Anim    = require("src.ui.anim")
local Icons   = require("src.ui.icons")
local UI      = require("src.ui.components")
local MenuUI  = require("src.ui.menu_ui")
local Nations = require("src.data.nations")
local Match   = require("src.gameplay.match.match")

local TS = {}
local C = T.col
local lg = love and love.graphics

TS.TABS = { "ALL", "EUROPE", "S.AMERICA", "ASIA", "AFRICA", "N.AMERICA", "OCEANIA" }
TS.TABS_SHORT = { "ALL", "EUR", "SAM", "ASI", "AFR", "NAM", "OCE" }

function TS.grid()
  if UI.mobile() then return 2, 3 end
  return 3, 4
end

function TS.perPage()
  local c, r = TS.grid()
  return c * r
end

function TS.filter(list, query)
  if not query or query == "" then return list end
  local q = query:upper()
  local out = {}
  for _, t in ipairs(list) do
    if t.name:upper():find(q, 1, true) or (t.short or ""):upper():find(q, 1, true) then
      out[#out + 1] = t
    end
  end
  return out
end

local function topPlayers(team, n)
  local xs = {}
  for _, p in ipairs(team.squad or {}) do xs[#xs + 1] = p end
  table.sort(xs, function(a, b) return (a.ovr or 0) > (b.ovr or 0) end)
  local out = {}
  for i = 1, math.min(n, #xs) do out[i] = xs[i] end
  return out
end

local SIDE_COL = { team = C.gold, opponent = C.redHi }

local function drawSideSlots(o, x, y, w)
  local sh = UI.mobile() and 66 or 58
  for i, side in ipairs({ "team", "opponent" }) do
    local sy = y + (i - 1) * (sh + 10)
    local t = (side == "team") and o.userTeam or o.oppTeam
    local act = (o.side == side)
    local sc = SIDE_COL[side]
    UI.panel(x, sy, w, sh, {
      fill = act and C.cardHover or C.surfaceGlass,
      border = act and sc or C.line,
      accent = sc,
      focus = act,
      radius = 12,
      spine = "left",
    })
    Typo.draw(side == "team" and "YOUR TEAM" or "OPPONENT", x + 16, sy + 8, "micro", sc, { bold = true })
    if t then
      if lg then Nations.drawFlag(t, x + 16, sy + 28, 32, 20) end
      Typo.draw(t.name, x + 58, sy + 27, "h3", C.text, { fit = true, w = w - 122, bold = true })
      if t.ratings and t.ratings.ovr then
        UI.ratingBadge(x + w - 50, sy + math.floor((sh - 38) / 2), t.ratings.ovr, 38)
      end
    else
      Typo.draw(act and "SELECT A NATION" or "NOT CHOSEN YET", x + 16, sy + 28, "bodySm", C.muted)
    end
    MenuUI.register("ts_side" .. i, x, sy, w, sh, function() o.onSide(side) end)
  end
  return 2 * sh + 20
end

local function drawDetailPanel(t, x, y, w, h, compareWith, onSquad)
  UI.panel(x, y, w, h, { fill = C.card, border = C.lineHi, radius = 14, spine = false })
  if not t then return end
  local r = t.ratings or {}
  local bh = UI.mobile() and 46 or 38
  local limit = y + h - bh - 18

  if lg then Nations.drawFlag(t, x + 18, y + 18, 48, 32) end
  Typo.draw(t.name, x + 78, y + 16, "h2", C.text, { fit = true, w = w - 146, bold = true })
  local tac = (Match.TACTICS[t.tactic] and Match.TACTICS[t.tactic].name or "Balanced"):upper()
  Typo.draw((t.formation or "4-3-3") .. "  ·  " .. tac, x + 78, y + 40, "micro", C.text2)
  UI.ratingBadge(x + w - 60, y + 14, r.ovr, 44)

  local yy = y + 70
  if lg then UI.set(C.line, 0.7); lg.rectangle("fill", x + 18, yy, w - 36, 1) end
  yy = yy + 14

  if compareWith and compareWith.ratings and compareWith ~= t then
    local a = compareWith.ratings
    local d = (a.ovr or 0) - (r.ovr or 0)
    local verdict = (d > 2 and "YOU ARE FAVOURITES") or (d < -2 and "YOU ARE UNDERDOGS") or "EVEN MATCHUP"
    local vCol = d > 2 and C.greenHi or (d < -2 and C.redHi or C.goldHi)
    Typo.draw(verdict, x, yy, "label", vCol, { align = "center", w = w, bold = true })
    yy = yy + 22
    Typo.draw(compareWith.short or "YOU", x + 20, yy, "label", C.goldHi, { bold = true })
    Typo.draw("VS", x, yy, "micro", C.muted, { align = "center", w = w })
    Typo.draw(t.short or "", x + w - 80, yy, "label", C.text, { align = "right", w = 60, bold = true })
    yy = yy + 22

    local rows = { { "OVR", "ovr" }, { "ATT", "att" }, { "MID", "mid" }, { "DEF", "def" }, { "GK", "gk" } }
    for _, k in ipairs(rows) do
      if yy + 22 > limit then break end
      local va, vb = a[k[2]] or 0, r[k[2]] or 0
      local mid = x + math.floor(w / 2)
      local bw = math.floor(w / 2) - 66
      Typo.draw(tostring(va), x + 18, yy, "numSm", va >= vb and T.rating(va) or C.text2, { bold = va >= vb })
      Typo.draw(k[1], mid - 24, yy + 1, "micro", C.muted, { align = "center", w = 48 })
      Typo.draw(tostring(vb), x + w - 48, yy, "numSm", vb >= va and T.rating(vb) or C.text2, { align = "right", w = 30, bold = vb >= va })
      if lg then
        UI.set(C.base, 0.85)
        lg.rectangle("fill", mid - 26 - bw, yy + 4, bw, 8, 4, 4)
        lg.rectangle("fill", mid + 26, yy + 4, bw, 8, 4, 4)
        local fa = math.floor(bw * va / 99)
        local fb = math.floor(bw * vb / 99)
        UI.set(va >= vb and T.rating(va) or C.muted)
        lg.rectangle("fill", mid - 26 - fa, yy + 4, fa, 8, 4, 4)
        UI.set(vb >= va and T.rating(vb) or C.muted)
        lg.rectangle("fill", mid + 26, yy + 4, fb, 8, 4, 4)
      end
      yy = yy + 24
    end
  else
    for _, k in ipairs({ { "ATTACK", "att" }, { "MIDFIELD", "mid" }, { "DEFENCE", "def" }, { "GOALKEEPER", "gk" } }) do
      if yy + 22 > limit then break end
      UI.statBar("ts_" .. k[2], x + 18, yy, w - 36, k[1], r[k[2]] or 0, { labelW = 104 })
      yy = yy + 24
    end
    if yy + 60 <= limit then
      yy = yy + 8
      Typo.draw("KEY PLAYERS", x + 18, yy, "micro", C.goldHi, { bold = true })
      yy = yy + 20
      for _, p in ipairs(topPlayers(t, 3)) do
        if yy + 20 > limit then break end
        Typo.draw(p.role, x + 18, yy, "micro", C.cyan, { bold = true })
        Typo.draw(p.name, x + 60, yy - 1, "bodySm", C.text, { fit = true, w = w - 122 })
        Typo.draw(tostring(p.ovr), x + w - 52, yy - 1, "numSm", T.rating(p.ovr), { align = "right", w = 34, bold = true })
        yy = yy + 22
      end
    end
  end

  UI.button("ts_squad", x + 16, y + h - bh - 12, w - 32, bh, "INSPECT SQUAD", onSquad, { icon = "squad" })
end

function TS.draw(o)
  Anim.enterScreen("kickoff_team_select")
  UI.background("friendly", T.mode.ko, { dark = 0.84, atmosphere = 0.85 })
  local top = UI.header(o.eyebrow or "KICK-OFF  ·  TEAM SELECTION", o.title or "PICK YOUR NATION", {
    icon = "kickoff",
    accent = T.mode.ko,
  })

  local pad = T.padX
  local mobile = UI.mobile()
  UI.button("ts_random", UI.W - pad - 220, 28, 220, mobile and 44 or 36, "RANDOM TEAM", o.onRandom, { style = "secondary", icon = "star" })

  local panelW = 396
  local lx = pad
  local lw = UI.W - pad * 2 - panelW - 24
  local y = top
  local bottom = UI.contentBottom()

  -- Continent tabs
  local tabH = mobile and 44 or 38
  UI.tabs("ts_tab", TS.TABS_SHORT, o.tab, lx, y, lw, tabH, o.onTab, { accent = T.mode.ko })
  y = y + tabH + 12

  -- Search field
  local sh = mobile and 42 or 36
  if lg then
    UI.set(o.searching and C.cardHover or C.surfaceGlass)
    lg.rectangle("fill", lx, y, lw, sh, 10, 10)
    UI.set(o.searching and C.gold or C.lineHi)
    lg.rectangle("line", lx + 0.5, y + 0.5, lw - 1, sh - 1, 10, 10)
  end
  Icons.draw("recruitment", lx + 12, y + math.floor((sh - 20) / 2), 20, { tint = o.searching and C.goldHi or C.text2 })
  local q = o.query or ""
  if q == "" and not o.searching then
    Typo.draw(mobile and "Tap to search 64 nations..." or "Search nations by name or code  ( press / )", lx + 42, y + math.floor((sh - 18) / 2), "body", C.muted)
  else
    local caret = (o.searching and ((love and love.timer and love.timer.getTime() or 0) % 1 < 0.5)) and "_" or ""
    Typo.draw(q .. caret, lx + 42, y + math.floor((sh - 18) / 2), "body", C.text, { fit = true, w = lw - 160, bold = true })
    Typo.draw(#o.list .. " FOUND", lx + lw - 110, y + math.floor((sh - 15) / 2), "label", C.cyan, { align = "right", w = 96 })
  end
  MenuUI.register("ts_search", lx, y, lw, sh, o.onSearch)
  y = y + sh + 14

  -- Team grid
  local cols, rows = TS.grid()
  local per = cols * rows
  local n = #o.list
  local sel = math.max(1, math.min(n, o.sel or 1))
  local page = math.floor((sel - 1) / per)
  local pages = math.max(1, math.ceil(n / per))
  local startI = page * per + 1
  local gap = 12
  local pageBarH = pages > 1 and 34 or 0
  local cw = math.floor((lw - (cols - 1) * gap) / cols)
  local ch = math.floor((bottom - y - pageBarH - (rows - 1) * gap) / rows)

  if n == 0 then
    UI.panel(lx, y, lw, bottom - y, { fill = C.card, border = C.line, radius = 14, spine = false })
    Typo.draw("NO NATIONS MATCH YOUR SEARCH", lx, y + 120, "h2", C.muted, { align = "center", w = lw })
  else
    for slot = 0, per - 1 do
      local idx = startI + slot
      local t = o.list[idx]
      if t then
        local c, r = slot % cols, math.floor(slot / cols)
        local cx, cy = lx + c * (cw + gap), y + r * (ch + gap)
        local isSel = (idx == sel)
        local isUser = (o.userTeam and t.id == o.userTeam.id)
        local isOpp = (o.oppTeam and t.id == o.oppTeam.id)
        local id = "ts_card" .. idx
        local hov = MenuUI.hoverId == id
        local focus = isSel or hov
        local border = isSel and C.gold or (isUser and C.goldDim or (isOpp and C.redHi or C.line))

        UI.panel(cx, cy, cw, ch, {
          fill = focus and C.cardHover or C.card,
          border = border,
          accent = isUser and C.gold or (isOpp and C.redHi or nil),
          focus = isSel,
          radius = 12,
          spine = (isUser or isOpp) and "left" or false,
        })

        if lg then Nations.drawFlag(t, cx + 14, cy + 14, 40, 26) end
        Typo.draw(t.short or "", cx + 62, cy + 16, "h3", isSel and C.goldHi or C.text, { bold = true })
        Typo.draw(t.name, cx + 14, cy + ch - 28, "bodySm", C.text2, { fit = true, w = cw - 28 })
        if t.ratings and t.ratings.ovr then
          UI.ratingBadge(cx + cw - 46, cy + 10, t.ratings.ovr, 34)
        end
        if isUser or isOpp then
          Typo.draw(isUser and "YOU" or "OPP", cx + 62, cy + 36, "micro", isUser and C.goldHi or C.redHi, { bold = true })
        end
        MenuUI.register(id, cx, cy, cw, ch, function() o.onPick(idx) end)
      end
    end
  end

  if pages > 1 then
    local py = bottom - 28
    UI.button("ts_page_btn", lx + lw - 200, py - 4, 200, 30, ("PAGE %d / %d  >"):format(page + 1, pages), o.onPage, { style = "back" })
    Typo.draw(n .. " NATIONS IN REGION", lx, py + 2, "micro", C.text2)
  end

  -- Right column: Side Slots + Detail / Compare Panel
  local rx = lx + lw + 24
  local slotUsed = drawSideSlots(o, rx, top, panelW)
  local inspected = o.list[sel] or (o.side == "opponent" and o.oppTeam) or o.userTeam
  local compare = (o.side == "opponent" and o.userTeam) or nil
  drawDetailPanel(inspected, rx, top + slotUsed + 6, panelW, bottom - top - slotUsed - 6, compare, o.onSquad)

  UI.footer(
    { { "ARROWS", "PICK" }, { "TAB", "REGION" }, { "I", "SQUAD" }, { "X", "RANDOM" }, { "ENTER", "SELECT" } },
    { "BACK", o.onBack },
    { o.primaryLabel or "CONFIRM TEAMS", o.onConfirm, o.canConfirm ~= false }
  )
end

return TS
