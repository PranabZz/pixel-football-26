-- team_select_ui.lua — Choose a national team: continent tabs, search, flag grid, detail / comparison panel.
-- Pure view: main.lua owns state (list, sel, tab, query) and passes callbacks. Ratings come from team.ratings
-- (computed from the player database), never typed in.
local Kit     = require("src.ui.kit")
local T       = require("src.ui.theme")
local Pix     = require("src.ui.pixfont")
local MenuUI  = require("src.ui.menu_ui")
local Nations = require("src.data.nations")
local Match   = require("src.gameplay.match.match")

local UI = {}
local C = T.col
local UW = T.UW

UI.TABS = { "ALL", "EUROPE", "S.AMERICA", "ASIA", "AFRICA", "N.AMERICA", "OCEANIA" }
UI.TABS_SHORT = { "ALL", "EUR", "SAM", "ASI", "AFR", "NAM", "OCE" }

-- Grid shape per layout (main.lua uses cols for up/down and perPage for paging).
function UI.grid()
  if Kit.mobile() then return 2, 3 end   -- cols, rows: bigger touch cards
  return 3, 4
end
function UI.perPage() local c, r = UI.grid(); return c * r end

-- Case-insensitive name / code filter.
function UI.filter(list, query)
  if not query or query == "" then return list end
  local q = query:upper()
  local out = {}
  for _, t in ipairs(list) do
    if t.name:upper():find(q, 1, true) or (t.short or ""):upper():find(q, 1, true) then out[#out + 1] = t end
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

---------------------------------------------------------------- detail panel
local function detail(t, x, y, w, h, compareWith, onSquad)
  Kit.panel(x, y, w, h)
  if not t then return end
  local r = t.ratings or {}
  local bh = Kit.mobile() and 20 or 14
  local limit = y + h - bh - 9            -- rows stop above the VIEW SQUAD button
  Nations.drawFlag(t, x + 6, y + 6, 24, 16)
  Kit.text(Kit.fit(t.name:upper(), w - 66), x + 36, y + 6, C.text)
  local tac = (Match.TACTICS[t.tactic] and Match.TACTICS[t.tactic].name or "Balanced"):upper()
  Kit.text(Kit.fit((t.formation or "") .. "  " .. tac, w - 66), x + 36, y + 16, C.text2)
  Kit.badge(x + w - 30, y + 6, r.ovr, true)
  local yy = y + 30
  Kit.set(C.line); Kit.rect(x + 6, yy - 3, w - 12, 1)
  if compareWith and compareWith.ratings and compareWith ~= t then
    local a = compareWith.ratings
    local d = (a.ovr or 0) - (r.ovr or 0)
    local verdict = (d > 2 and "YOU ARE FAVOURITES") or (d < -2 and "YOU ARE UNDERDOGS") or "EVEN CONTEST"
    Kit.text(verdict, x, yy, d > 2 and C.greenHi or (d < -2 and C.redHi or C.text2), "center", w)
    yy = yy + 11
    Kit.text(Kit.fit(compareWith.short or "YOU", 40), x + 8, yy, C.gold)
    Kit.text("VS", x, yy, C.muted, "center", w)
    Kit.text(Kit.fit(t.short or "", 40), x + w - 48, yy, C.text, "right", 40)
    yy = yy + 11
    for _, k in ipairs({ { "OVR", "ovr" }, { "ATT", "att" }, { "MID", "mid" }, { "DEF", "def" }, { "GK", "gk" } }) do
      if yy + 8 > limit then break end
      Kit.compareRow(x + 8, yy, w - 16, k[1], a[k[2]] or 0, r[k[2]] or 0)
      yy = yy + 10
    end
  else
    for _, k in ipairs({ { "ATTACK", "att" }, { "MIDFIELD", "mid" }, { "DEFENCE", "def" }, { "KEEPER", "gk" } }) do
      if yy + 8 > limit then break end
      Kit.statBar(x + 8, yy, w - 16, k[1], r[k[2]] or 0, 54)
      yy = yy + 10
    end
    if yy + 20 <= limit then
      yy = yy + 3
      Kit.text("KEY PLAYERS", x + 8, yy, C.text2)
      yy = yy + 10
      for _, p in ipairs(topPlayers(t, 3)) do
        if yy + 8 > limit then break end
        Kit.text(p.role, x + 8, yy, C.muted)
        Kit.text(Kit.fit(p.name:upper(), w - 62), x + 32, yy, C.text)
        Kit.text(tostring(p.ovr), x + w - 28, yy, T.rating(p.ovr), "right", 20)
        yy = yy + 9
      end
    end
  end
  Kit.button("ts_squad", x + 6, y + h - bh - 5, w - 12, bh, "VIEW SQUAD", onSquad)
end

---------------------------------------------------------------- side slots (YOUR TEAM / OPPONENT)
-- Tapping a slot makes that side the one the next card tap fills. Returns the height used.
local SIDE_COL = { team = C.gold, opponent = C.redHi }
local function sideSlots(o, x, y, w)
  local sh = Kit.mobile() and 26 or 22
  for i, side in ipairs({ "team", "opponent" }) do
    local sy = y + (i - 1) * (sh + 3)
    local t = side == "team" and o.userTeam or o.oppTeam
    local act = o.side == side
    Kit.set(act and C.hover or C.surface); Kit.rect(x, sy, w, sh)
    Kit.set(act and SIDE_COL[side] or C.line); Kit.outline(x, sy, w, sh)
    if act then Kit.set(SIDE_COL[side]); Kit.rect(x, sy, 3, sh) end
    Kit.text(side == "team" and "YOUR TEAM" or "OPPONENT", x + 7, sy + 3, SIDE_COL[side])
    if t then
      Nations.drawFlag(t, x + 7, sy + sh - 12, 15, 10)
      Kit.text(Kit.fit(t.name:upper(), w - 54), x + 26, sy + sh - 10, C.text)
      local r = t.ratings and t.ratings.ovr
      if r then Kit.text(tostring(r), x + w - 24, sy + sh - 10, T.rating(r), "right", 18) end
    else
      Kit.text(act and "TAP A TEAM" or "NOT CHOSEN", x + 7, sy + sh - 10, C.muted)
    end
    MenuUI.register("ts_side" .. i, x, sy, w, sh, function() o.onSide(side) end)
  end
  return 2 * sh + 6
end

---------------------------------------------------------------- screen
-- o = { eyebrow, title, list, sel, tab, query, searching, userTeam, oppTeam, side, canConfirm, primaryLabel,
--       onPick(i), onSide(side), onTab(i), onSearch(), onSquad(), onRandom(), onConfirm(), onBack(), onPage(dir) }
function UI.draw(o)
  Kit.background()
  Kit.header(o.eyebrow, o.title)
  local mobile = Kit.mobile()
  local bh = mobile and 20 or 14
  Kit.button("ts_random", UW - T.margin - 64, 10, 64, bh, "RANDOM", o.onRandom)

  local m = T.margin
  local panelW = 142
  local lx, lw = m, UW - 2 * m - panelW - 8
  local y = T.headerH + 4

  -- continent tabs
  local tabH = mobile and 18 or 13
  Kit.tabs("ts_tab", UI.TABS_SHORT, o.tab, lx, y, lw, tabH, o.onTab)
  y = y + tabH + 5

  -- search field
  local sh = mobile and 18 or 13
  Kit.set(o.searching and C.hover or C.surface); Kit.rect(lx, y, lw, sh)
  Kit.set(o.searching and C.gold or C.line); Kit.outline(lx, y, lw, sh)
  local q = o.query or ""
  local ty = y + math.floor((sh - 7) / 2)
  if q == "" and not o.searching then
    Kit.text(mobile and "TAP TO SEARCH NATIONS" or "SEARCH  ( / )", lx + 6, ty, C.muted)
  else
    local caret = (o.searching and (love.timer.getTime() % 1 < 0.5)) and "_" or ""
    Kit.text(Kit.fit(q .. caret, lw - 60), lx + 6, ty, C.text)
    Kit.text(#o.list .. " FOUND", lx + lw - 56, ty, C.text2, "right", 50)
  end
  MenuUI.register("ts_search", lx, y, lw, sh, o.onSearch)
  y = y + sh + 5

  -- grid
  local cols, rows = UI.grid()
  local per = cols * rows
  local gap = 4
  local bottom = Kit.contentBottom()
  local ch = math.floor((bottom - y - (rows - 1) * gap - (mobile and 0 or 10)) / rows)
  local cw = math.floor((lw - (cols - 1) * gap) / cols)
  local page = math.floor((math.max(1, o.sel) - 1) / per)
  local pages = math.max(1, math.ceil(#o.list / per))
  if #o.list == 0 then
    Kit.text("NO NATIONS MATCH", lx, y + 40, C.text2, "center", lw)
  end
  for slot = 0, per - 1 do
    local idx = page * per + slot + 1
    local t = o.list[idx]
    if t then
      local cx, cy = lx + (slot % cols) * (cw + gap), y + math.floor(slot / cols) * (ch + gap)
      local act = idx == o.sel
      local isYou, isOpp = o.userTeam == t, o.oppTeam == t
      local mark = isYou and C.gold or (isOpp and C.redHi or nil)
      Kit.set(act and C.hover or C.surface); Kit.rect(cx, cy, cw, ch)
      Kit.set(mark or (act and C.lineHi or C.line)); Kit.outline(cx, cy, cw, ch)
      if mark then
        Kit.outline(cx + 1, cy + 1, cw - 2, ch - 2)
        local tag = (isYou and isOpp) and "BOTH" or (isYou and "YOU" or "OPP")
        local tw = Pix.width(tag, 1) + 6
        Kit.set(mark); Kit.rect(cx + cw - tw - 2, cy + ch - 11, tw, 9)
        Kit.text(tag, cx + cw - tw - 2, cy + ch - 10, C.base, "center", tw)
      end
      local fh = mobile and 14 or 11
      Nations.drawFlag(t, cx + 5, cy + 5, math.floor(fh * 1.5), fh)
      Kit.text(t.short, cx + 10 + math.floor(fh * 1.5), cy + 5 + math.floor((fh - 7) / 2), act and C.gold or C.text)
      local r = t.ratings and t.ratings.ovr
      if r then Kit.text(tostring(r), cx + cw - 22, cy + 5 + math.floor((fh - 7) / 2), T.rating(r), "right", 18) end
      Kit.text(Kit.fit(t.name:upper(), cw - (mark and 36 or 10)), cx + 5, cy + ch - 11, mark or C.text2)
      MenuUI.register("ts_card" .. idx, cx, cy, cw, ch, function() o.onPick(idx) end)
    end
  end
  -- page indicator / arrows
  if pages > 1 then
    if not mobile then Kit.text(("PAGE %d / %d   PGUP / PGDN"):format(page + 1, pages), lx, bottom - 7, C.muted, "center", lw) end
  end

  local px, py = UW - m - panelW, T.headerH + 4
  local used = sideSlots(o, px, py, panelW) + 3
  -- detail: both chosen = opponent vs you comparison; otherwise the active side's team (or the cursor)
  if o.userTeam and o.oppTeam then
    detail(o.oppTeam, px, py + used, panelW, bottom - py - used, o.userTeam, o.onSquad)
  else
    detail((o.side == "team" and o.userTeam or o.oppTeam) or o.list[o.sel], px, py + used, panelW, bottom - py - used, nil, o.onSquad)
  end

  Kit.footer({ { "ARROWS", "MOVE" }, { "ENTER", "PICK" }, { "S", "SIDE" }, { "C", "CONFIRM" }, { "TAB", "REGION" } },
    { "BACK", o.onBack }, { o.primaryLabel or "CONFIRM", o.onConfirm, o.canConfirm ~= false },
    pages > 1 and { ("PAGE %d/%d >"):format(page + 1, pages), function() o.onPage(1) end } or nil)
end

return UI
