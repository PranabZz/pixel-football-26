-- career_ui.lua — Club Career Creation & Career Hub (1280x720 HD UI).
-- Heritage ember visual identity with live club badge & kit preview, club identity dashboard,
-- division standings with promotion/relegation zones, fixtures, and club history.
local T      = require("src.ui.theme")
local Typo   = require("src.ui.typography")
local Anim   = require("src.ui.anim")
local Icons  = require("src.ui.icons")
local UI     = require("src.ui.components")
local MenuUI = require("src.ui.menu_ui")
local Badge  = require("src.ui.club_badge")
local Cfg    = require("src.career.config")
local Clubs  = require("src.career.clubs")
local Env    = require("src.data.environment")
local Color  = require("engine.color")
local PowerP = require("src.gameplay.abilities.powers.progression")

local CUI = { tab = 1, tableDiv = nil, notice = nil }
local C = T.col
local lg = love and love.graphics

CUI.TABS = {
  { label = "OVERVIEW", icon = "career" },
  { label = "TABLE",    icon = "standings" },
  { label = "FIXTURES", icon = "fixtures" },
  { label = "HISTORY",  icon = "achievements" },
}

local function ordinal(n)
  if n % 100 >= 11 and n % 100 <= 13 then return n .. "TH" end
  return n .. (({ "ST", "ND", "RD" })[n % 10] or "TH")
end

local function idx(list, v)
  for i, x in ipairs(list) do if x == v then return i end end
  return 1
end

local function stadiumName(key)
  local s = Env.STADIUMS and Env.STADIUMS[key]
  return (s and s.name or key):upper()
end

---------------------------------------------------------------- club creation
function CUI.startCreate()
  CUI.c = {
    row = 1, name = Clubs.randomName(), short = nil,
    primary = idx(Cfg.COLOURS, "#1d4ed8"), secondary = idx(Cfg.COLOURS, "#ffffff"),
    style = 1, badge = 1, stadium = idx(Env.STADIUM_KEYS, "global_crown"),
    formation = 1, identity = idx((function() local t = {} for i, d in ipairs(Cfg.IDENTITIES) do t[i] = d.id end return t end)(), "balanced"),
  }
end

local ROWS = { "NAME", "SHORT NAME", "PRIMARY", "SECONDARY", "KIT STYLE", "BADGE", "STADIUM", "FORMATION", "IDENTITY", "CREATE CLUB" }

function CUI.createOpts()
  local c = CUI.c
  return {
    name = c.name, short = c.short, primary = Cfg.COLOURS[c.primary], secondary = Cfg.COLOURS[c.secondary],
    style = Cfg.KIT_STYLES[c.style], badge = Cfg.BADGES[c.badge], stadium = Env.STADIUM_KEYS[c.stadium],
    formation = Cfg.FORMATIONS[c.formation], identity = Cfg.IDENTITIES[c.identity].id,
  }
end

local function valueOf(i)
  local c = CUI.c
  if i == 1 then return c.name end
  if i == 2 then return c.short or Clubs.shortFor(c.name) end
  if i == 3 then return Cfg.COLOURS[c.primary]:upper() end
  if i == 4 then return Cfg.COLOURS[c.secondary]:upper() end
  if i == 5 then return Cfg.KIT_STYLES[c.style]:upper() end
  if i == 6 then return Cfg.BADGES[c.badge]:upper() end
  if i == 7 then return stadiumName(Env.STADIUM_KEYS[c.stadium]) end
  if i == 8 then return Cfg.FORMATIONS[c.formation] end
  if i == 9 then return Cfg.IDENTITIES[c.identity].name end
  return ""
end

function CUI.step(i, dir)
  local c = CUI.c
  local function cyc(v, n) return (v - 1 + dir) % n + 1 end
  if i == 1 then c.name, c.short = Clubs.randomName(), nil
  elseif i == 3 then c.primary = cyc(c.primary, #Cfg.COLOURS)
  elseif i == 4 then c.secondary = cyc(c.secondary, #Cfg.COLOURS)
  elseif i == 5 then c.style = cyc(c.style, #Cfg.KIT_STYLES)
  elseif i == 6 then c.badge = cyc(c.badge, #Cfg.BADGES)
  elseif i == 7 then c.stadium = cyc(c.stadium, #Env.STADIUM_KEYS)
  elseif i == 8 then c.formation = cyc(c.formation, #Cfg.FORMATIONS)
  elseif i == 9 then c.identity = cyc(c.identity, #Cfg.IDENTITIES) end
end

function CUI.textinput(t)
  local c = CUI.c
  if not c then return end
  t = t:gsub("[^%w ]", "")
  if c.row == 1 and #c.name + #t <= 18 then c.name = c.name .. t
  elseif c.row == 2 then c.short = ((c.short or "") .. t:gsub(" ", "")):upper():sub(1, 3) end
end

function CUI.validName()
  local n = CUI.c.name:gsub("^%s+", ""):gsub("%s+$", "")
  return #n >= 3
end

function CUI.keyCreate(k)
  local c = CUI.c
  if k == "escape" then return "back" end
  if k == "up" then c.row = (c.row - 2) % #ROWS + 1
  elseif k == "down" or k == "tab" then c.row = c.row % #ROWS + 1
  elseif k == "left" or k == "right" then CUI.step(c.row, k == "right" and 1 or -1)
  elseif k == "backspace" then
    if c.row == 1 then c.name = c.name:sub(1, -2)
    elseif c.row == 2 then c.short = (c.short or Clubs.shortFor(c.name)):sub(1, -2) end
  elseif k == "return" or k == "kpenter" then
    if c.row == #ROWS or c.row == 1 or c.row == 2 then
      if CUI.validName() then return "create" end
      c.row = 1
    else c.row = c.row + 1 end
  end
  return nil
end

function CUI.drawCreate(actorFor)
  Anim.enterScreen("career_create")
  local c = CUI.c
  UI.background("career", T.mode.cc, { dark = 0.84, atmosphere = 0.9 })
  local top = UI.header("CLUB CAREER  ·  FOUND YOUR CLUB", "CREATE YOUR CLUB", {
    icon = "career", accent = T.mode.cc, rightPill = "STARTS IN DIVISION 2",
  })

  local pad = T.padX
  local bottom = UI.contentBottom()
  local bodyH = bottom - top
  local leftW = 680
  local rx = pad + leftW + 24
  local rw = UI.W - pad - rx

  UI.panel(pad, top, leftW, bodyH, { fill = C.card, border = C.lineHi, title = "CLUB IDENTITY & COLOURS", icon = "career", accent = T.mode.cc, radius = 16 })
  local sy = top + 50
  local rh = 44
  for i = 1, 9 do
    local y = sy + (i - 1) * (rh + 4)
    UI.stepper("cc_r" .. i, pad + 18, y, leftW - 36, rh, ROWS[i], valueOf(i), c.row == i,
      function() c.row = i; CUI.step(i, -1) end,
      function() c.row = i; CUI.step(i, 1) end,
      function() c.row = i end,
      { labelW = 165, accent = T.mode.cc })
    if (i == 3 or i == 4) and lg then
      local hex = Cfg.COLOURS[i == 3 and c.primary or c.secondary]
      lg.setColor(Color.hex(hex))
      lg.rectangle("fill", pad + 195, y + 11, 22, 22, 5, 5)
      lg.setColor(1, 1, 1, 0.5); lg.rectangle("line", pad + 195.5, y + 11.5, 21, 21, 5, 5)
      lg.setColor(1, 1, 1, 1)
    end
  end

  -- Right: Live Club Crest + Live Kit Sprite + Identity Summary
  UI.panel(rx, top, rw, bodyH, { fill = C.card, border = T.mode.cc, accent = T.mode.cc, radius = 16 })
  local opts = CUI.createOpts()
  local badgeSpec = { shape = opts.badge, primary = opts.primary, secondary = opts.secondary, short = opts.short or Clubs.shortFor(opts.name) }
  if lg then
    Badge.draw(badgeSpec, rx + 42, top + 40, 88)
    local previewTeam = { id = 2001, name = opts.name }
    local previewKit = { jersey = opts.primary, jersey2 = opts.secondary, shorts = opts.secondary, socks = opts.primary, jerseyStyle = opts.style }
    local actor = actorFor and actorFor(previewTeam, previewKit, false)
    UI.set(C.green, 0.16); lg.ellipse("fill", rx + rw - 110, top + 188, 48, 12)
    lg.setColor(1, 1, 1, 1)
    if actor then actor:draw("idle", Anim.time(), rx + rw - 110, top + 184, 4, "front") end
  end
  Typo.draw(opts.name, rx + 24, top + 218, "h1", C.text, { fit = true, w = rw - 48, bold = true })
  Typo.draw((opts.formation or "4-3-3") .. "  ·  " .. Cfg.IDENTITIES[c.identity].name:upper(), rx + 24, top + 252, "label", T.mode.cc, { bold = true })
  Typo.draw("HOME GROUND: " .. stadiumName(opts.stadium), rx + 24, top + 278, "bodySm", C.text2)
  Typo.wrap("Start in Division 2 with a fresh 16-player squad. Win promotion to Division 1 and lift the championship trophy.",
    rx + 24, top + 314, rw - 48, "body", C.text2, { maxLines = 3 })

  UI.button("cc_create_btn", rx + 24, top + bodyH - 64, rw - 48, 46, "FOUND CLUB & START", function()
    if CUI.validName() then love.keypressed("return") end
  end, { style = "primary", focused = c.row == #ROWS, enabled = CUI.validName(), icon = "play" })

  UI.footer(
    { { "UP/DN", "FIELD" }, { "L/R", "CYCLE" }, { "TYPE", "NAME" }, { "ENTER", "CREATE CLUB" }, { "ESC", "BACK" } },
    { "BACK", function() love.keypressed("escape") end },
    { "CREATE CLUB", function() if CUI.validName() then love.keypressed("return") end end, CUI.validName() }
  )
end

---------------------------------------------------------------- Career Hub
local function userFixtures(career)
  local lgObj = career:userLeague()
  local out = {}
  for w, ms in ipairs(lgObj.weeks or {}) do
    for _, f in ipairs(ms) do
      if f.homeId == career.club.id or f.awayId == career.club.id then
        out[#out + 1] = { week = w, homeId = f.homeId, awayId = f.awayId, played = f.played, hg = f.hg, ag = f.ag, ref = f }
      end
    end
  end
  return out
end

local function resultFor(f, id)
  local gf = (f.homeId == id) and f.hg or f.ag
  local ga = (f.homeId == id) and f.ag or f.hg
  return (gf > ga and "W") or (gf < ga and "L") or "D", gf, ga
end

local function drawOverview(career, profile, top, bottom)
  local pad = T.padX
  local leftW = 580
  local rx = pad + leftW + 24
  local rw = UI.W - pad - rx
  local club = career.club
  local pos, row = career:position(career.club.id)

  -- Club identity & league standing card
  UI.panel(pad, top, leftW, 210, { fill = C.card, border = T.mode.cc, accent = T.mode.cc, radius = 16 })
  if lg then Badge.draw(club.badge, pad + 26, top + 30, 82) end
  Typo.draw(Cfg.DIVISION_NAMES[career:userDivision()] .. "  ·  SEASON " .. career.season, pad + 128, top + 28, "label", T.mode.cc, { bold = true })
  Typo.draw(club.name, pad + 128, top + 48, "h1", C.text, { fit = true, w = leftW - 150, bold = true })
  Typo.draw(ordinal(pos) .. " PLACE  ·  " .. (row and row.pts or 0) .. " PTS", pad + 128, top + 86, "h3", C.goldHi, { bold = true })
  if row then
    Typo.draw(("PLAYED %d  ·  W %d  D %d  L %d  ·  GD %+d"):format(row.mp, row.w, row.d, row.l, row.gd), pad + 128, top + 114, "bodySm", C.text2)
  end
  -- Recent form pills
  local fx = userFixtures(career)
  local recent = {}
  for _, f in ipairs(fx) do if f.played then recent[#recent + 1] = f end end
  Typo.draw("RECENT FORM", pad + 26, top + 156, "micro", C.muted)
  for k = math.max(1, #recent - 4), #recent do
    local r = resultFor(recent[k], club.id)
    local pillX = pad + 160 + (k - math.max(1, #recent - 4)) * 38
    local pc = (r == "W") and C.greenHi or ((r == "L") and C.redHi or C.amber)
    if lg then UI.set(pc, 0.22); lg.rectangle("fill", pillX, top + 150, 30, 26) end
    Typo.draw(r, pillX, top + 155, "label", pc, { align = "center", w = 30, bold = true })
  end

  -- Power & Club Progression Card
  local py = top + 226
  local ph = bottom - py
  UI.panel(pad, py, leftW, ph, { fill = C.card, border = C.lineHi, title = "SQUAD & POWER PROGRESSION", icon = "powerlab", accent = T.mode.powers, radius = 16 })
  if profile then
    local acc = profile.account or { level = 1, xp = 0 }
    local need = PowerP.accountXpToNext(acc.level) or 0
    local unlocked = 0
    for _, rec in pairs(profile.powers or {}) do if rec.unlocked then unlocked = unlocked + 1 end end
    Typo.draw("ACCOUNT LEVEL " .. acc.level, pad + 24, py + 54, "h3", C.cyan, { bold = true })
    Typo.draw(unlocked .. " / 20 POWERS UNLOCKED", pad + 24, py + 56, "label", C.goldHi, { align = "right", w = leftW - 48 })
    UI.xpBar("cc_acc_xp", pad + 24, py + 84, leftW - 48, 12, need > 0 and (acc.xp / need) or 1, { color = T.mode.progression })
    Typo.draw((club.formation or "4-3-3") .. "  ·  3 power slots",
      pad + 24, py + 112, "bodySm", C.text2)
  end

  -- Right: Next Match + Division Leader
  local nxt = career:userFixture()
  UI.panel(rx, top, rw, 256, { fill = C.card, border = C.gold, accent = C.gold, title = "NEXT MATCHDAY", icon = "fixtures", radius = 16 })
  if nxt then
    local home = (nxt.homeId == club.id)
    local opp = career:team(home and nxt.awayId or nxt.homeId)
    local mid = rx + math.floor(rw / 2)
    Typo.draw((home and "HOME" or "AWAY") .. "  ·  WEEK " .. career:userLeague().week, rx, top + 54, "label", C.goldHi, { align = "center", w = rw, bold = true })
    if lg then
      Badge.draw(club.badge, rx + 36, top + 88, 56)
      Badge.draw(opp.badge, rx + rw - 92, top + 88, 56)
    end
    Typo.draw(club.short or club.name, rx + 30, top + 154, "h3", C.goldHi, { bold = true })
    Typo.draw("VS", mid - 28, top + 102, "h1", C.muted, { align = "center", w = 56, bold = true })
    Typo.draw(opp.short or opp.name, rx + rw - 190, top + 154, "h3", C.text, { align = "right", w = 160, bold = true })
    UI.button("cc_play", rx + 24, top + 194, rw - 48, 44, "PLAY MATCH", function() love.keypressed("return") end, { style = "primary", icon = "play" })
  else
    Typo.draw("SEASON COMPLETE!", rx, top + 106, "h2", C.goldHi, { align = "center", w = rw, bold = true })
    UI.button("cc_review", rx + 80, top + 168, rw - 160, 44, "SEASON REVIEW", function() love.keypressed("return") end, { style = "primary", icon = "achievements" })
  end

  local ly = top + 272
  UI.panel(rx, ly, rw, bottom - ly, { fill = C.card, border = C.lineHi, title = "DIVISION LEADER", icon = "standings", accent = C.gold, radius = 16 })
  local topRow = career:userLeague():standings()[1]
  if topRow then
    if lg then Badge.draw(topRow.team.badge, rx + 24, ly + 56, 48) end
    Typo.draw(topRow.team.name, rx + 88, ly + 60, "h2", C.text, { fit = true, w = rw - 200, bold = true })
    Typo.draw(topRow.pts .. " PTS", rx + rw - 110, ly + 62, "numMd", C.goldHi, { align = "right", w = 84, bold = true })
  end
end

local function drawTable(career, top, bottom)
  local pad = T.padX
  local P = T.pal
  local w = UI.W - pad * 2
  local div = CUI.tableDiv or career:userDivision()
  local lgObj = career.leagues[div]
  UI.panel(pad, top, w, 46, { variant = "featured", chamfer = 8 })
  UI.button("cc_div_sw", pad + 10, top + 6, 180, 34, "SWITCH DIVISION", function() CUI.tableDiv = 3 - div end, { style = "back" })
  Typo.draw(Cfg.DIVISION_NAMES[div], pad, top + 12, "h3", P.white, { align = "center", w = w, bold = true })

  local sy = top + 58
  local tableH = bottom - sy
  UI.panel(pad, sy, w, tableH, { variant = "light", chamfer = 10 })
  if lg then UI.set(P.deepNavy); lg.rectangle("fill", pad + 2, sy + 2, w - 4, 34) end
  local cols = { { "P", 700 }, { "W", 770 }, { "D", 840 }, { "L", 910 }, { "GF", 980 }, { "GA", 1050 }, { "GD", 1120 }, { "PTS", 1190 } }
  Typo.draw("#", pad + 22, sy + 10, "micro", P.white, { bold = true })
  Typo.draw("CLUB", pad + 88, sy + 10, "micro", P.white, { bold = true })
  for _, c in ipairs(cols) do Typo.draw(c[1], c[2] - 24, sy + 10, "micro", c[1] == "PTS" and P.arcadeLime or P.white, { align = "right", w = 48, bold = true }) end
  local rows = lgObj:standings()
  local rowH = math.min(44, math.floor((tableH - 42) / math.max(1, #rows)))
  for i, r in ipairs(rows) do
    local y = sy + 38 + (i - 1) * rowH
    local isU = (r.id == career.club.id)
    local zone = (div == 2 and i <= Cfg.PROMOTED) and P.success or ((div == 1 and i > Cfg.DIVISION_SIZE - Cfg.RELEGATED) and P.danger or nil)
    local rowBg = isU and P.arcadeLime or (i % 2 == 1 and P.cream or T.hex("#E6E2D5"))
    if lg then
      UI.set(rowBg); lg.rectangle("fill", pad + 4, y, w - 8, rowH - 2)
      UI.set(P.borderBlue, 0.35); lg.rectangle("fill", pad + 4, y + rowH - 2, w - 8, 1)
      if zone then UI.set(zone); lg.rectangle("fill", pad + 6, y + 3, 6, rowH - 8) end
      Badge.draw(r.team.badge, pad + 52, y + math.floor((rowH - 24) / 2), 24)
    end
    Typo.draw(tostring(i), pad + 22, y + math.floor((rowH - 18) / 2), "numSm", P.charcoal, { bold = true, shadow = false })
    Typo.draw(r.team.name, pad + 88, y + math.floor((rowH - 18) / 2), "body", P.charcoal, { fit = true, w = 480, bold = isU, shadow = false })
    local vals = { r.mp, r.w, r.d, r.l, r.gf, r.ga, r.gd > 0 and ("+" .. r.gd) or r.gd, r.pts }
    for k, c in ipairs(cols) do
      Typo.draw(tostring(vals[k]), c[2] - 24, y + math.floor((rowH - 18) / 2), "numSm", P.charcoal, { align = "right", w = 48, bold = (k == 8 or isU), shadow = false })
    end
  end
end

local function drawFixtures(career, top, bottom)
  local pad = T.padX
  local id = career.club.id
  local list = userFixtures(career)
  local cw = math.floor((UI.W - pad * 2 - 20) / 2)
  local rh = 54
  for i, f in ipairs(list) do
    local col = (i <= 7) and 0 or 1
    local x = pad + col * (cw + 20)
    local y = top + ((i - 1) % 7) * (rh + 8)
    if y + rh > bottom then break end
    local home = (f.homeId == id)
    local opp = career:team(home and f.awayId or f.homeId)
    local cur = (f.ref == career:userFixture())
    UI.panel(x, y, cw, rh, { fill = cur and C.cardHover or C.card, border = cur and C.gold or C.line, accent = cur and C.gold or T.mode.cc, radius = 10, spine = "left" })
    Typo.draw("W" .. f.week, x + 18, y + 17, "label", C.muted)
    Typo.draw(home and "H" or "A", x + 64, y + 17, "label", C.cyan, { bold = true })
    if lg then Badge.draw(opp.badge, x + 92, y + 13, 28) end
    Typo.draw(opp.name, x + 132, y + 17, "body", C.text, { fit = true, w = cw - 250 })
    if f.played then
      local r, gf, ga = resultFor(f, id)
      local rc = (r == "W") and C.greenHi or ((r == "L") and C.redHi or C.goldHi)
      Typo.draw(("%d - %d  %s"):format(gf, ga, r), x + cw - 110, y + 16, "numSm", rc, { align = "right", w = 92, bold = true })
    elseif cur then
      Typo.draw("NEXT", x + cw - 80, y + 17, "micro", C.goldHi, { align = "right", w = 62, bold = true })
    end
  end
end

local function drawHistory(career, top, bottom)
  local pad = T.padX
  UI.panel(pad, top, UI.W - pad * 2, bottom - top, { fill = C.card, border = C.lineHi, title = "CLUB HISTORY", icon = "achievements", accent = T.mode.cc, radius = 16 })
  if #career.history == 0 then
    Typo.draw("YOUR FIRST SEASON IS UNDER WAY — MAKE HISTORY!", pad, top + 160, "h2", C.muted, { align = "center", w = UI.W - pad * 2 })
    return
  end
  for i = math.max(1, #career.history - 8), #career.history do
    local h = career.history[i]
    local y = top + 56 + (i - math.max(1, #career.history - 8)) * 42
    local col = (h.status == "promoted") and C.greenHi or ((h.status == "relegated") and C.redHi or C.text)
    Typo.draw(("SEASON %d  ·  %s  ·  %s  ·  %d PTS  (W%d D%d L%d)  ·  %s"):format(
      h.season, Cfg.DIVISION_NAMES[h.division], ordinal(h.pos), h.pts, h.w, h.d, h.l, h.status:upper()),
      pad + 26, y, "h3", col)
  end
end

function CUI.drawHub(career, profile)
  Anim.enterScreen("career_hub")
  UI.background("career", T.mode.cc, { dark = 0.84, atmosphere = 0.9 })
  local top = UI.header("CLUB CAREER  ·  " .. Cfg.DIVISION_NAMES[career:userDivision()], career.club.name, {
    icon = "career", accent = T.mode.cc, rightPill = "SEASON " .. career.season,
  })
  local pad = T.padX
  UI.tabs("cc_tab_", CUI.TABS, CUI.tab, pad, top, UI.W - pad * 2, 42, function(i) CUI.tab = i end, { accent = T.mode.cc })

  local bodyTop = top + 58
  local bottom = UI.contentBottom()
  if CUI.tab == 1 then drawOverview(career, profile, bodyTop, bottom)
  elseif CUI.tab == 2 then drawTable(career, bodyTop, bottom)
  elseif CUI.tab == 3 then drawFixtures(career, bodyTop, bottom)
  else drawHistory(career, bodyTop, bottom) end

  if CUI.notice then
    if lg then UI.set(C.scrimDeep); lg.rectangle("fill", 0, 0, UI.W, UI.H) end
    local mw, mh = 640, 320
    local mx, my = math.floor((UI.W - mw) / 2), math.floor((UI.H - mh) / 2)
    UI.panel(mx, my, mw, mh, { fill = C.cardHover, border = CUI.notice.col or C.gold, accent = CUI.notice.col or C.gold, radius = 18 })
    Typo.draw(CUI.notice.title, mx, my + 32, "display", CUI.notice.col or C.goldHi, { align = "center", w = mw, bold = true })
    for i, l in ipairs(CUI.notice.lines) do
      Typo.draw(l, mx + 24, my + 102 + (i - 1) * 32, "body", C.text, { align = "center", w = mw - 48 })
    end
    UI.button("cc_notice_ok", mx + 180, my + mh - 64, mw - 360, 44, "CONTINUE", function() love.keypressed("return") end, { style = "primary" })
  end

  local over = career:seasonOver()
  local confirm = CUI.notice and "CONTINUE" or (over and "SEASON REVIEW" or "PLAY MATCH")
  UI.footer(
    { { "TAB", "VIEWS" }, { "L/R", "DIVISION" }, { "ENTER", confirm }, { "ESC", "MENU" } },
    { "MENU", function() love.keypressed("escape") end },
    { confirm, function() love.keypressed("return") end }
  )
end

function CUI.keyHub(k, career)
  if CUI.notice then
    if k == "return" or k == "kpenter" or k == "space" or k == "escape" then CUI.notice = nil; return "dismiss" end
    return nil
  end
  if k == "escape" then return "back" end
  local n = tonumber(k)
  if k == "tab" then CUI.tab = CUI.tab % #CUI.TABS + 1
  elseif n and n >= 1 and n <= #CUI.TABS then CUI.tab = n
  elseif (k == "left" or k == "right") and CUI.tab == 2 then CUI.tableDiv = 3 - (CUI.tableDiv or career:userDivision())
  elseif k == "left" then CUI.tab = (CUI.tab - 2) % #CUI.TABS + 1
  elseif k == "right" then CUI.tab = CUI.tab % #CUI.TABS + 1
  elseif k == "return" or k == "kpenter" or k == "space" then
    return career:seasonOver() and "endseason" or "play"
  end
  return nil
end

function CUI.seasonNotice(career, mv, status)
  local h = career.history[#career.history]
  local name = function(id) return career:team(id).name:upper() end
  local title = (status == "promoted") and "PROMOTED!" or ((status == "relegated") and "RELEGATED" or "SEASON OVER")
  CUI.notice = {
    title = title,
    col = (status == "promoted") and C.greenHi or ((status == "relegated") and C.redHi or C.goldHi),
    lines = {
      ("SEASON %d: %s IN %s (%d PTS)"):format(h.season, ordinal(h.pos), Cfg.DIVISION_NAMES[h.division], h.pts),
      "DIVISION 1 CHAMPIONS: " .. name(mv.champion1),
      "DIVISION 2 CHAMPIONS: " .. name(mv.champion2),
      "PROMOTED: " .. name(mv.promoted[1]) .. ", " .. name(mv.promoted[2]),
      "RELEGATED: " .. name(mv.relegated[1]) .. ", " .. name(mv.relegated[2]),
    },
  }
end

return CUI
