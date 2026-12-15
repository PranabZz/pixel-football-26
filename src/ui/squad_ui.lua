-- squad_ui.lua — Team ratings strip, head-to-head comparison, squad list and player profile
-- (426x240 pixel UI canvas). Reads team.squad / team.ratings, which the player database
-- (src/data/db/store.lua) attaches at boot — never hardcoded display numbers.
local Pix     = require("src.ui.pixfont")
local MenuUI  = require("src.ui.menu_ui")
local Nations = require("src.data.nations")
local C       = require("src.gameplay.players.attributes.catalog")

local UI = {}
local UW, UH = 426, 240

local WHITE, DIM, GOLD, CYAN = { 0.94, 0.97, 1, 1 }, { 0.62, 0.72, 0.84, 1 }, { 1, 0.90, 0.28, 1 }, { 0.42, 0.88, 1, 1 }
local PANEL, PANEL_HI, EDGE = { 0.05, 0.09, 0.16, 0.97 }, { 0.12, 0.26, 0.44, 1 }, { 0.22, 0.36, 0.56, 1 }

-- Rating colour: red < 60 < amber < 70 < green-yellow < 80 < green < 88 < cyan (elite).
function UI.ratingColor(v)
  if v >= 88 then return { 0.36, 0.94, 1, 1 }
  elseif v >= 80 then return { 0.38, 0.92, 0.46, 1 }
  elseif v >= 70 then return { 0.86, 0.92, 0.34, 1 }
  elseif v >= 60 then return { 1, 0.66, 0.24, 1 }
  end
  return { 0.96, 0.34, 0.34, 1 }
end

-- Pixel bar: label, filled track, value. Width w includes label (lw) and value (24px).
function UI.bar(x, y, w, label, v, lw)
  lw = lw or 70
  Pix.print(Pix.fit(label:upper(), lw - 4, 1, 1), x, y, 1, DIM)
  local bx, bw = x + lw, w - lw - 24
  love.graphics.setColor(0.10, 0.15, 0.24, 1)
  love.graphics.rectangle("fill", bx, y + 1, bw, 5)
  local col = UI.ratingColor(v)
  love.graphics.setColor(col)
  love.graphics.rectangle("fill", bx, y + 1, math.floor(bw * math.max(0, math.min(99, v)) / 99), 5)
  love.graphics.setColor(1, 1, 1, 1)
  Pix.print(tostring(v), bx + bw + 4, y, 1, col, "right", 18)
end

local function badge(x, y, v, big)
  local w, h = big and 30 or 22, big and 22 or 13
  Pix.box(x, y, w, h, { 0.04, 0.07, 0.12, 1 }, UI.ratingColor(v))
  Pix.print(tostring(v), x, y + (big and 5 or 3), big and 2 or 1, UI.ratingColor(v), "center", w, true)
end
UI.badge = badge

-- Compact ratings strip for a team: OVR badge + ATT/MID/DEF/GK values. ~w x 24px.
function UI.teamStrip(team, x, y, w)
  local r = team.ratings
  if not r then return end
  badge(x, y + 2, r.ovr, true)
  local cw = math.floor((w - 36) / 2)
  for i, row in ipairs({ { "ATT", r.att }, { "MID", r.mid }, { "DEF", r.def }, { "GK", r.gk } }) do
    local cx, cy = x + 36 + ((i - 1) % 2) * cw, y + 3 + math.floor((i - 1) / 2) * 11
    Pix.print(row[1], cx, cy, 1, DIM)
    Pix.print(tostring(row[2]), cx + 22, cy, 1, UI.ratingColor(row[2]))
  end
end

-- Three-line head-to-head (header + your values + their values) for tight strips.
function UI.compareRows(a, b, x, y, w)
  local keys = { "ovr", "att", "mid", "def", "gk" }
  local lw = 36
  local cw = math.floor((w - lw) / #keys)
  for i, k in ipairs(keys) do
    local cx = x + lw + (i - 1) * cw
    local va, vb = a.ratings[k], b.ratings[k]
    Pix.print(k:upper(), cx, y, 1, DIM, "center", cw)
    Pix.print(tostring(va), cx, y + 9, 1, va >= vb and UI.ratingColor(va) or DIM, "center", cw)
    Pix.print(tostring(vb), cx, y + 18, 1, vb >= va and UI.ratingColor(vb) or DIM, "center", cw)
  end
  Pix.print("YOU", x, y + 9, 1, GOLD)
  Pix.print(Pix.fit(b.short or "OPP", lw - 2, 1, 1), x, y + 18, 1, WHITE)
end

-- Two teams side by side, line by line, with the stronger value highlighted.
function UI.compare(a, b, x, y, w)
  local ra, rb = a.ratings, b.ratings
  if not (ra and rb) then return end
  Pix.box(x, y, w, 52, PANEL, EDGE)
  local cx = x + math.floor(w / 2)
  Pix.print(Pix.fit(a.short or a.name, 60, 1, 1), x + 6, y + 4, 1, GOLD, "left", 60, true)
  Pix.print(Pix.fit(b.short or b.name, 60, 1, 1), x + w - 66, y + 4, 1, GOLD, "right", 60, true)
  Pix.print("VS", cx - 10, y + 4, 1, WHITE, "center", 20)
  local rows = { { "OVR", "ovr" }, { "ATT", "att" }, { "MID", "mid" }, { "DEF", "def" }, { "GK", "gk" }, { "BENCH", "bench" } }
  for i, row in ipairs(rows) do
    local col, rowY = (i - 1) % 3, y + 15 + math.floor((i - 1) / 3) * 18
    local colW = math.floor((w - 12) / 3)
    local rx = x + 6 + col * colW
    local va, vb = ra[row[2]], rb[row[2]]
    Pix.print(row[1], rx, rowY, 1, DIM, "center", colW)
    Pix.print(tostring(va), rx + 4, rowY + 8, 1, va >= vb and UI.ratingColor(va) or DIM, "left", 20)
    Pix.print(tostring(vb), rx + colW - 24, rowY + 8, 1, vb >= va and UI.ratingColor(vb) or DIM, "right", 20)
  end
end

---------------------------------------------------------------- squad + profile (design system: src/ui/kit.lua)
local Kit   = require("src.ui.kit")
local Theme = require("src.ui.theme")
local Match = require("src.gameplay.match.match")
local TC = Theme.col
local POS_COL = { GK = Theme.hex("#F2C230"), DEF = Theme.hex("#4FA3F0"), MID = Theme.hex("#45C67E"), FWD = Theme.hex("#E05A60") }
UI.POS_COL = POS_COL

-- Mini pitch with the starting XI in formation; the focused player is ringed in gold.
local function miniPitch(team, cursor, x, y, w, h)
  Kit.set(Theme.hex("#1E5A32")); Kit.rect(x, y, w, h)
  for k = 0, 5 do if k % 2 == 0 then Kit.set(Theme.hex("#22653A")); Kit.rect(x + math.floor(k * w / 6), y, math.ceil(w / 6), h) end end
  Kit.set(TC.text, 0.55)
  Kit.outline(x + 2, y + 2, w - 4, h - 4)
  love.graphics.line(x + math.floor(w / 2) + 0.5, y + 2, x + math.floor(w / 2) + 0.5, y + h - 2)
  love.graphics.circle("line", x + w / 2, y + h / 2, math.floor(h / 6))
  Kit.outline(x + 2, y + math.floor(h * 0.25), math.floor(w * 0.14), math.floor(h * 0.5))
  Kit.outline(x + w - 2 - math.floor(w * 0.14), y + math.floor(h * 0.25), math.floor(w * 0.14), math.floor(h * 0.5))
  local f = Match.FORMATIONS[team.formation or "4-4-2"] or Match.FORMATIONS["4-4-2"]
  for i = 1, 11 do
    local p, pos = team.squad and team.squad[i], f.pos[i]
    if p and pos then
      local px = x + math.floor((0.05 + pos[1] * 1.75) * w)
      local py = y + math.floor(pos[2] * (h - 12)) + 6
      local col = POS_COL[p.role] or TC.text
      if i == cursor then Kit.set(TC.gold); Kit.rect(px - 4, py - 4, 9, 9) end
      Kit.set(TC.base); Kit.rect(px - 3, py - 3, 7, 7)
      Kit.set(col); Kit.rect(px - 2, py - 2, 5, 5)
    end
  end
end
UI.miniPitch = miniPitch

---------------------------------------------------------------- squad screen
-- cursor = 1..16. List (XI then substitutes) left; formation pitch + focused player right.
-- onPick(i) is called when a row is tapped/clicked (main.lua owns the cursor state).
function UI.drawSquad(team, cursor, opponent, onPick)
  Kit.background()
  local r = team.ratings or {}
  local vs = ""
  if opponent and opponent.ratings and r.ovr then
    local d = r.ovr - opponent.ratings.ovr
    vs = "  -  VS " .. (opponent.short or "") .. ": " .. ((d > 2 and "FAVOURITES") or (d < -2 and "UNDERDOGS") or "EVEN")
  end
  Kit.header("SQUAD  -  " .. (team.formation or "") .. "  " .. ((Match.TACTICS[team.tactic] or {}).name or ""):upper() .. vs,
    team.name:upper())
  Kit.badge(UW - Theme.margin - 28, 9, r.ovr, true)
  Nations.drawFlag(team, UW - Theme.margin - 60, 11, 24, 16)

  local mobile = Kit.mobile()
  local m = Theme.margin
  local lx, lw = m, 250
  local y0 = Theme.headerH + 4
  local bottom = Kit.contentBottom()
  local n = #(team.squad or {})
  local rh = mobile and 15 or 9
  -- rows visible: everything on desktop; mobile scrolls a window around the cursor
  local visible = math.floor((bottom - y0 - 22) / rh)
  local first = 1
  if n > visible then first = math.max(1, math.min(n - visible + 1, cursor - math.floor(visible / 2))) end
  Kit.text("#", lx + 2, y0, TC.muted); Kit.text("POS", lx + 18, y0, TC.muted); Kit.text("STARTING XI", lx + 44, y0, TC.muted)
  Kit.text("OVR", lx + 160, y0, TC.muted); Kit.text("STYLE", lx + 184, y0, TC.muted)
  local y = y0 + 10
  for i = first, math.min(n, first + visible - 1) do
    local p = team.squad[i]
    if i == 12 then
      Kit.set(TC.line); Kit.rect(lx, y + 3, 38, 1); Kit.rect(lx + 112, y + 3, lw - 112, 1)
      Kit.text("SUBSTITUTES", lx + 44, y, TC.muted)
      y = y + 10
    end
    local act = i == cursor
    if act then Kit.set(TC.hover); Kit.rect(lx, y - 2, lw, rh); Kit.set(TC.gold); Kit.rect(lx, y - 2, 2, rh) end
    local ty = y + math.floor((rh - 10) / 2)
    Kit.text(tostring(p.num), lx + 2, ty, TC.text2, "right", 12)
    Kit.text(p.role, lx + 18, ty, POS_COL[p.role] or TC.text)
    Kit.text(Kit.fit(p.name:upper(), 112), lx + 44, ty, act and TC.gold or TC.text)
    Kit.text(tostring(p.ovr), lx + 160, ty, Theme.rating(p.ovr), "left", 18)
    Kit.text(Kit.fit(p.style:upper(), lw - 188), lx + 184, ty, TC.text2)
    MenuUI.register("sq_row" .. i, lx, y - 2, lw, rh, function()
      if cursor == i then love.keypressed("return") elseif onPick then onPick(i) end
    end)
    y = y + rh
  end
  if first > 1 or first + visible - 1 < n then
    Kit.text(("%d-%d OF %d"):format(first, math.min(n, first + visible - 1), n), lx, bottom - 7, TC.muted, "center", lw)
  end

  -- right column: formation + focused player
  local px, pw = lx + lw + 10, UW - m - (lx + lw + 10)
  local ph = 78
  Kit.panel(px, y0, pw, ph + 16, { label = "STARTING XI" })
  miniPitch(team, cursor, px + 6, y0 + 14, pw - 12, ph - 2)
  local cy = y0 + ph + 22
  local p = team.squad and team.squad[cursor]
  Kit.panel(px, cy, pw, bottom - cy)
  if p then
    Kit.text(Kit.fit(p.name:upper(), pw - 44), px + 6, cy + 6, TC.text)
    Kit.text(Kit.fit(("%s  #%d  %s"):format(p.role, p.num, p.style:upper()), pw - 44), px + 6, cy + 16, TC.text2)
    Kit.badge(px + pw - 26, cy + 5, p.ovr)
    local strengths = C.strengthsWeaknesses(p.role, p.attrs, 3)
    local yy = cy + 29
    for _, k in ipairs(strengths) do
      if yy + 8 > bottom - 2 then break end
      Kit.statBar(px + 6, yy, pw - 12, C.LABEL[k], p.attrs[k], 70)
      yy = yy + 10
    end
  end
  Kit.footer({ { "UP/DOWN", "PLAYER" }, { "ENTER", "PROFILE" }, { "ESC", "BACK" } },
    { "BACK", function() love.keypressed("escape") end }, { "PROFILE", function() love.keypressed("return") end })
end

---------------------------------------------------------------- player profile
-- group = index into C.GROUPS (Technical, Physical, ...). onTab(i) fires when a tab is tapped.
function UI.drawProfile(p, team, group, onTab)
  Kit.background()
  local m = Theme.margin
  Kit.header(("%s  -  #%d  -  %s"):format(team.name:upper(), p.num, p.role), p.name:upper())
  Kit.badge(UW - m - 28, 9, p.ovr, true)
  Nations.drawFlag(team, UW - m - 60, 11, 24, 16)

  -- identity strip
  local y = Theme.headerH + 5
  local facts = {
    { "STYLE", p.style:upper() }, { "FOOT", p.foot == "L" and "LEFT" or "RIGHT" },
    { "HEIGHT", (p.height or 0) .. " CM" }, { "WEAK FOOT", (p.attrs.weakFoot or 3) .. " / 5" },
  }
  local fw = math.floor((UW - 2 * m) / #facts)
  for i, f in ipairs(facts) do
    local fx = m + (i - 1) * fw
    Kit.text(f[1], fx, y, TC.muted)
    Kit.text(Kit.fit(f[2], fw - 6), fx, y + 9, TC.text)
  end
  if p.edited then Kit.text("EDITED (DEV)", UW - m - 80, y, TC.redHi, "right", 80) end

  -- strengths / weaknesses
  y = y + 24
  local strengths, weak = C.strengthsWeaknesses(p.role, p.attrs, 3)
  local half = math.floor((UW - 2 * m - 8) / 2)
  Kit.panel(m, y, half, 40, { label = "STRENGTHS" })
  Kit.panel(m + half + 8, y, half, 40, { label = "WEAKNESSES" })
  for i = 1, 3 do
    local s, w = strengths[i], weak[i]
    if s then Kit.text(Kit.fit(C.LABEL[s]:upper(), half - 30), m + 6, y + 6 + i * 9, TC.text); Kit.text(tostring(p.attrs[s]), m + half - 24, y + 6 + i * 9, Theme.rating(p.attrs[s]), "right", 18) end
    if w then Kit.text(Kit.fit(C.LABEL[w]:upper(), half - 30), m + half + 14, y + 6 + i * 9, TC.text); Kit.text(tostring(p.attrs[w]), m + 2 * half - 16, y + 6 + i * 9, Theme.rating(p.attrs[w]), "right", 18) end
  end

  -- attribute groups
  y = y + 46
  local TAB = { Technical = "TECHNICAL", Physical = "PHYSICAL", Attacking = "ATTACK", Defending = "DEFENCE",
    Goalkeeping = "KEEPING", Mental = "MENTAL" }
  local labels = {}
  for i, g in ipairs(C.GROUPS) do labels[i] = TAB[g] or g:upper() end
  Kit.tabs("pf_tab", labels, group, m, y, UW - 2 * m, 13, onTab)
  local keys = {}
  for _, k in ipairs(C.KEYS) do if C.GROUP[k] == C.GROUPS[group] then keys[#keys + 1] = k end end
  local colW = half
  for i, k in ipairs(keys) do
    local col, row = (i > 6) and 1 or 0, (i - 1) % 6
    Kit.statBar(m + col * (colW + 8), y + 19 + row * 10, colW, C.LABEL[k], p.attrs[k], 104)
  end
  Kit.footer({ { "LEFT/RIGHT", "CATEGORY" }, { "UP/DOWN", "PLAYER" }, { "ESC", "SQUAD" } },
    { "SQUAD", function() love.keypressed("escape") end }, { "NEXT PLAYER", function() love.keypressed("down") end },
    { "NEXT TAB", function() love.keypressed("right") end })
end

return UI
