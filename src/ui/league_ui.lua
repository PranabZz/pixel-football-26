-- league_ui.lua — World League Setup, Season Hub & Play Style Selector (1280x720 HD UI).
-- Broadcast sky visual identity with spacious standings, matchweek fixtures, top scorers,
-- top assists, and Player vs Manager mode cards.
local T       = require("src.ui.theme")
local Typo    = require("src.ui.typography")
local Anim    = require("src.ui.anim")
local Icons   = require("src.ui.icons")
local UI      = require("src.ui.components")
local MenuUI  = require("src.ui.menu_ui")
local Color   = require("engine.color")
local Match   = require("src.gameplay.match.match")
local Nations = require("src.data.nations")

local LUI = {}
local C = T.col
local lg = love and love.graphics

local function teamCol(t)
  return (t and t.home and t.home.jersey) and Color.hex(t.home.jersey) or C.cyan
end

local function halfLabel(idx)
  local opt = Match.HALF_OPTIONS[idx] or Match.HALF_OPTIONS[1]
  local lbl = opt.lbl or opt.label or (math.floor((opt.secs or 120) / 60) .. " MIN")
  return lbl .. " / HALF"
end

---------------------------------------------------------------- League Setup
function LUI.drawLeagueSetup(cfg, sel, hasSave)
  Anim.enterScreen("league_setup")
  UI.background("league", T.mode.lg, { dark = 0.82, atmosphere = 0.95 })
  local top = UI.header("INTERNATIONAL SEASON  ·  HOME & AWAY TABLE", "WORLD LEAGUE", {
    icon = "league",
    accent = T.mode.lg,
    rightPill = (cfg.size or 8) .. " NATIONS",
  })

  local pad = T.padX
  local bottom = UI.contentBottom()
  local bodyH = bottom - top
  local pool = Nations.all()
  local club = pool[((cfg.teamIdx - 1) % #pool) + 1] or pool[1]
  local diffName = (Match.DIFFICULTIES[Match.DIFF_KEYS[cfg.diffIdx]] or Match.DIFFICULTIES.normal).name:upper()
  local isMgr = (cfg.playMode == "manager")

  local leftW = 680
  UI.panel(pad, top, leftW, bodyH, {
    fill = C.card, border = C.lineHi, title = "SEASON CONFIGURATION", icon = "settings", accent = T.mode.lg, radius = 16,
  })

  local rows = {
    { label = "COMPETITION", val = "WORLD LEAGUE (" .. (cfg.size or 8) .. " NATIONS)", icon = "league" },
    { label = "PLAY STYLE",  val = isMgr and "MANAGER MODE (AI WATCH)" or "PLAYER MODE (PLAY)", icon = "controls" },
    { label = "YOUR NATION", val = club.name:upper(), icon = "profile" },
    { label = "MATCH TIME",  val = halfLabel(cfg.halfIdx), icon = "fixtures" },
    { label = "DIFFICULTY",  val = diffName, icon = "tactics" },
  }
  local sy = top + 52
  for i, r in ipairs(rows) do
    local ry = sy + (i - 1) * 50
    UI.stepper("lg_s" .. i, pad + 20, ry, leftW - 40, 44, r.label, r.val, sel == i,
      nil, nil, nil, { icon = r.icon, labelW = 190, accent = T.mode.lg })
    MenuUI.register("lg_rl" .. i, pad + 210, ry, 210, 44, function()
      if i == 1 then cfg.size = (cfg.size == 8) and 16 or 8
      elseif i == 2 then cfg.playMode = isMgr and "player" or "manager"
      elseif i == 3 then cfg.teamIdx = (cfg.teamIdx - 2) % #pool + 1
      elseif i == 4 then cfg.halfIdx = (cfg.halfIdx - 2) % #Match.HALF_OPTIONS + 1
      elseif i == 5 then cfg.diffIdx = (cfg.diffIdx - 2) % #Match.DIFF_KEYS + 1 end
    end)
    MenuUI.register("lg_rr" .. i, pad + 420, ry, 240, 44, function()
      if i == 1 then cfg.size = (cfg.size == 8) and 16 or 8
      elseif i == 2 then cfg.playMode = isMgr and "player" or "manager"
      elseif i == 3 then cfg.teamIdx = cfg.teamIdx % #pool + 1
      elseif i == 4 then cfg.halfIdx = cfg.halfIdx % #Match.HALF_OPTIONS + 1
      elseif i == 5 then cfg.diffIdx = cfg.diffIdx % #Match.DIFF_KEYS + 1 end
    end)
  end

  local actY = sy + #rows * 50 + 16
  UI.button("lg_start", pad + 20, actY, leftW - 40, 44, "START NEW SEASON", function() love.keypressed("return") end, {
    style = "primary", focused = sel == 6, icon = "play",
  })
  if hasSave then
    UI.button("lg_resume", pad + 20, actY + 54, leftW - 40, 42, "RESUME SAVED SEASON", function() love.keypressed("return") end, {
      style = "secondary", focused = sel == 7, icon = "league",
    })
  end

  -- Right: Club Preview & Mode Description
  local rx = pad + leftW + 24
  local rw = UI.W - pad - rx
  UI.panel(rx, top, rw, bodyH, { fill = C.card, border = T.mode.lg, accent = T.mode.lg, radius = 16 })
  if lg then Nations.drawFlag(club, rx + 24, top + 28, 84, 56) end
  Typo.draw(club.short or "", rx + 124, top + 28, "label", T.mode.lg, { bold = true })
  Typo.draw(club.name, rx + 124, top + 48, "h2", C.text, { fit = true, w = rw - 196, bold = true })
  if club.ratings then
    UI.ratingBadge(rx + rw - 66, top + 28, club.ratings.ovr, 48)
    local rsy = top + 112
    for _, k in ipairs({ { "ATTACK", "att" }, { "MIDFIELD", "mid" }, { "DEFENCE", "def" }, { "KEEPER", "gk" } }) do
      UI.statBar("lg_nat_" .. k[2], rx + 24, rsy, rw - 48, k[1], club.ratings[k[2]] or 70, { labelW = 100 })
      rsy = rsy + 30
    end
  end

  local descY = top + 258
  if lg then UI.set(C.line, 0.65); lg.rectangle("fill", rx + 24, descY, rw - 48, 1) end
  Typo.draw(isMgr and "MANAGER MODE" or "PLAYER MODE", rx + 24, descY + 18, "label", T.mode.lg, { bold = true })
  Typo.wrap(isMgr
    and "Watch your squad compete tactically with live AI simulation. Adjust speed (1x–4x) or make tactical changes from the touchline."
    or "Control your squad directly on the pitch across a full home-and-away international league season.",
    rx + 24, descY + 42, rw - 48, "body", C.text2, { maxLines = 4 })

  UI.button("lg_rand", rx + 24, top + bodyH - 58, rw - 48, 40, "RANDOM NATION", function() love.keypressed("x") end, { style = "back", icon = "star" })

  UI.footer(
    { { "UP/DN", "ROW" }, { "L/R", "CHANGE" }, { "X", "RANDOM" }, { "ENTER", "START" }, { "ESC", "BACK" } },
    { "BACK", function() love.keypressed("escape") end },
    { hasSave and sel == 7 and "RESUME SEASON" or "START SEASON", function() love.keypressed("return") end }
  )
end

---------------------------------------------------------------- League Hub (Section 9 Structured Table)
local function drawStandings(league, top, bottom)
  local pad = T.padX
  local P = T.pal
  local rows = league:standings()
  local w = UI.W - pad * 2
  UI.panel(pad, top, w, bottom - top, { variant = "light", chamfer = 10 })

  -- Electric Blue table header bar (Section 9)
  local hdrH = 42
  if lg then
    UI.set(P.electricBlue); lg.rectangle("fill", pad + 2, top + 2, w - 4, hdrH)
  end
  local hy = top + 14
  Typo.draw("#", pad + 26, hy, "label", P.white, { bold = true })
  Typo.draw("TEAM", pad + 94, hy, "label", P.white, { bold = true })
  local cols = {
    { "P", 640 }, { "W", 710 }, { "D", 775 }, { "L", 840 }, { "GF", 910 }, { "GA", 980 }, { "GD", 1055 }, { "PTS", 1140 },
  }
  for _, c in ipairs(cols) do
    Typo.draw(c[1], c[2] - 26, hy, "label", c[1] == "PTS" and P.arcadeLime or P.white, { align = "right", w = 52, bold = true })
  end

  local shown = math.min(10, #rows)
  local rowH = math.min(44, math.floor((bottom - top - hdrH - 12) / math.max(1, shown)))
  for i = 1, shown do
    local r = rows[i]
    local y = top + hdrH + 4 + (i - 1) * rowH
    local isU = (r.team.id == league.userId)
    local rowBg = isU and P.arcadeLime or (i % 2 == 1 and P.cream or T.hex("#E6E2D5"))
    local txtCol = P.charcoal
    if lg then
      UI.set(rowBg); lg.rectangle("fill", pad + 4, y, w - 8, rowH - 2)
      UI.set(P.borderBlue, 0.35); lg.rectangle("fill", pad + 4, y + rowH - 2, w - 8, 1)
      -- Leader gold / team identity spine
      lg.setColor(i == 1 and P.gold or teamCol(r.team))
      lg.rectangle("fill", pad + 6, y + 4, 5, rowH - 10)
      Nations.drawFlag(r.team, pad + 54, y + math.floor((rowH - 18) / 2), 26, 16)
    end
    Typo.draw(tostring(i), pad + 26, y + math.floor((rowH - 18) / 2), "numSm", txtCol, { bold = true, shadow = false })
    Typo.draw(r.team.name, pad + 94, y + math.floor((rowH - 18) / 2), "body", txtCol, { fit = true, w = 440, bold = (isU or i == 1), shadow = false })
    local vals = { r.mp, r.w, r.d, r.l, r.gf, r.ga, (r.gd > 0 and ("+" .. r.gd) or tostring(r.gd)), r.pts }
    for k, c in ipairs(cols) do
      Typo.draw(tostring(vals[k]), c[2] - 26, y + math.floor((rowH - 18) / 2), "numSm",
        txtCol, { align = "right", w = 52, bold = (k == 8 or isU), shadow = false })
    end
  end
end

local function drawFixtures(league, weekView, top, bottom)
  local pad = T.padX
  local totalW = #(league.weeks or {})
  local w = math.max(1, math.min(totalW, weekView or league.week))
  UI.panel(pad, top, UI.W - pad * 2, 46, { fill = C.surfaceGlass, border = C.lineHi, radius = 12, spine = false })
  UI.button("lg_wk_prev", pad + 8, top + 6, 120, 34, "PREV", function() love.keypressed("left") end, { style = "back", icon = "arrow_left" })
  Typo.draw(("MATCHWEEK %d OF %d"):format(w, totalW), pad, top + 12, "h3", C.goldHi, { align = "center", w = UI.W - pad * 2, bold = true })
  UI.button("lg_wk_next", UI.W - pad - 128, top + 6, 120, 34, "NEXT", function() love.keypressed("right") end, { style = "back", icon = "arrow_right" })

  local ms = (league.weeks and league.weeks[w]) or {}
  local cols = #ms > 4 and 2 or 1
  local cw = cols == 2 and math.floor((UI.W - pad * 2 - 20) / 2) or (UI.W - pad * 2)
  local rh = 64
  for i, f in ipairs(ms) do
    local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
    local x = pad + c * (cw + 20)
    local y = top + 60 + r * (rh + 12)
    if y + rh > bottom then break end
    local hT, aT = league.byId[f.homeId], league.byId[f.awayId]
    local isU = (f.homeId == league.userId or f.awayId == league.userId)
    UI.panel(x, y, cw, rh, {
      fill = isU and C.cardHover or C.card, border = isU and C.gold or C.lineHi, accent = isU and C.gold or T.mode.lg, radius = 12, spine = "left",
    })
    local mid = x + math.floor(cw / 2)
    if lg then
      Nations.drawFlag(hT, x + 18, y + 21, 32, 20)
      Nations.drawFlag(aT, x + cw - 50, y + 21, 32, 20)
    end
    Typo.draw(hT.name, x + 60, y + 22, "h3", C.text, { fit = true, w = cw / 2 - 108, bold = isU })
    Typo.draw(f.played and (f.hg .. " - " .. f.ag) or "VS", mid - 48, y + 20, "numMd", C.goldHi, { align = "center", w = 96, bold = true })
    Typo.draw(aT.name, mid + 48, y + 22, "h3", C.text, { align = "right", w = cw / 2 - 110, fit = true, bold = isU })
  end
end

local function drawScorers(league, isGoals, top, bottom)
  local pad = T.padX
  local rows = isGoals and league:topScorers(10) or league:topAssists(10)
  UI.panel(pad, top, UI.W - pad * 2, bottom - top, {
    fill = C.card, border = C.lineHi, title = isGoals and "TOP SCORERS" or "TOP ASSISTS",
    icon = isGoals and "attack" or "tactics", accent = T.mode.lg, radius = 16,
  })
  if #rows == 0 then
    Typo.draw("NO SEASON STATS YET — PLAY MATCHES TO TRACK LEADERS", pad, top + 160, "h3", C.muted, { align = "center", w = UI.W - pad * 2 })
    return
  end
  for i, r in ipairs(rows) do
    local y = top + 54 + (i - 1) * 40
    if y + 36 > bottom - 10 then break end
    if lg then
      UI.set(i == 1 and T.alpha(C.gold, 0.14) or T.alpha(C.base, 0.6))
      lg.rectangle("fill", pad + 18, y, UI.W - pad * 2 - 36, 34, 8, 8)
    end
    Typo.draw(tostring(i), pad + 32, y + 8, "numSm", i == 1 and C.goldHi or C.text2, { bold = true })
    Typo.draw(r.name, pad + 72, y + 8, "h3", C.text, { bold = i == 1 })
    Typo.draw(r.teamShort, pad + 560, y + 9, "label", T.mode.lg)
    Typo.draw(tostring(isGoals and r.goals or r.assists), UI.W - pad - 110, y + 7, "numMd", C.goldHi, { align = "right", w = 70, bold = true })
  end
end

function LUI.drawLeagueHub(league, tab, weekView)
  Anim.enterScreen("league_hub")
  UI.background("league", T.mode.lg, { dark = 0.84, atmosphere = 0.9 })
  local totalW = #(league.weeks or {})
  local top = UI.header("WORLD LEAGUE  ·  MATCHWEEK " .. math.min(league.week, totalW) .. " OF " .. totalW,
    league:userTeam() and league:userTeam().name or "WORLD LEAGUE", {
      icon = "league", accent = T.mode.lg, rightPill = league.completed and "SEASON COMPLETE" or ("WEEK " .. league.week),
    })

  local pad = T.padX
  local tabs = {
    { label = "STANDINGS", icon = "standings" },
    { label = "FIXTURES",  icon = "fixtures" },
    { label = "SCORERS",   icon = "attack" },
    { label = "ASSISTS",   icon = "tactics" },
  }
  if league.completed then tabs[#tabs + 1] = { label = "SUMMARY", icon = "achievements" } end
  UI.tabs("lg_tab_", tabs, tab, pad, top, UI.W - pad * 2, 42, function(i)
    if league._onTab then league._onTab(i) end
  end, { accent = T.mode.lg })

  local bodyTop = top + 58
  local bottom = UI.contentBottom()
  if tab == 1 then drawStandings(league, bodyTop, bottom)
  elseif tab == 2 then drawFixtures(league, weekView, bodyTop, bottom)
  elseif tab == 3 or tab == 4 then drawScorers(league, tab == 3, bodyTop, bottom)
  else
    local champ = league:standings()[1]
    UI.panel(pad, bodyTop, UI.W - pad * 2, 220, { fill = C.card, border = C.gold, accent = C.gold, radius = 16 })
    Icons.draw("worldcup", UI.W / 2 - 24, bodyTop + 26, 48, { tint = C.gold })
    Typo.draw("LEAGUE CHAMPIONS", pad, bodyTop + 86, "label", C.goldHi, { align = "center", w = UI.W - pad * 2, bold = true })
    if champ then
      Typo.draw(champ.team.name, pad, bodyTop + 114, "display", C.text, { align = "center", w = UI.W - pad * 2, bold = true })
      Typo.draw(champ.pts .. " POINTS  ·  GD " .. (champ.gd > 0 and ("+" .. champ.gd) or champ.gd),
        pad, bodyTop + 168, "h3", C.cyan, { align = "center", w = UI.W - pad * 2 })
    end
  end

  local confirmLbl = league.completed and "NEW SEASON" or "PLAY NEXT MATCH"
  UI.footer(
    { { "TAB", "VIEWS" }, { "L/R", "WEEK" }, { "ENTER", confirmLbl }, { "ESC", "MENU" } },
    { "MENU", function() love.keypressed("escape") end },
    { confirmLbl, function() love.keypressed("return") end }
  )
end

---------------------------------------------------------------- Play Style selector
function LUI.drawPlayStyle(sel)
  Anim.enterScreen("playstyle")
  UI.background("league", T.mode.lg, { dark = 0.84, atmosphere = 0.9 })
  local top = UI.header("WORLD LEAGUE  ·  MATCH CONTROL", "CHOOSE PLAY STYLE", {
    icon = "controls", accent = T.mode.lg,
  })
  local pad = T.padX
  local cw = math.floor((UI.W - pad * 2 - 32) / 2)
  local ch = 360
  local y = top + 30
  local opts = {
    { title = "PLAYER MODE",  icon = "controls", acc = C.greenHi, desc = "Take direct control of your squad on the pitch using keyboard, gamepad, or touch controls." },
    { title = "MANAGER MODE", icon = "tactics",  acc = T.mode.lg, desc = "Manage from the touchline as AI plays out the match. Adjust simulation speed from 1x to 4x." },
  }
  for i, o in ipairs(opts) do
    local x = pad + (i - 1) * (cw + 32)
    local act = (sel == i)
    UI.panel(x, y, cw, ch, { fill = act and C.cardHover or C.card, border = act and C.gold or C.lineHi, accent = o.acc, focus = act, radius = 16 })
    Icons.badge(o.icon, x + math.floor((cw - 72) / 2), y + 48, 72, o.acc, { radius = 18, iconSize = 48 })
    Typo.draw(o.title, x, y + 144, "h1", act and C.goldHi or C.text, { align = "center", w = cw, bold = true })
    Typo.wrap(o.desc, x + 40, y + 194, cw - 80, "body", C.text2, { align = "center", maxLines = 4 })
    UI.button("ps_pick_" .. i, x + 80, y + ch - 72, cw - 160, 44, act and "SELECTED" or "CHOOSE", function()
      love.keypressed(i == 1 and "left" or "right")
      love.keypressed("return")
    end, { style = act and "primary" or "default" })
  end

  UI.footer(
    { { "L/R", "CHOOSE" }, { "ENTER", "KICK OFF" }, { "ESC", "BACK" } },
    { "BACK", function() love.keypressed("escape") end },
    { "CONTINUE", function() love.keypressed("return") end }
  )
end

return LUI
