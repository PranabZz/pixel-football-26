-- game/league_ui.lua — 16-bit pixel UI screens for Custom Tournament Setup, League Setup & League Hub (426x240).
local Pix    = require("src.ui.pixfont")
local Color  = require("engine.color")
local Match  = require("src.gameplay.match.match")
local Bracket = require("src.competitions.bracket")

local Nations = require("src.data.nations")
local MenuUI  = require("src.ui.menu_ui")
local UI = {}
local UW, UH = 426, 240

local function teamCol(t)
  return (t and t.home and t.home.jersey) and Color.hex(t.home.jersey) or { 0.35, 0.65, 0.95, 1 }
end

local function halfLabel(idx)
  local opt = Match.HALF_OPTIONS[idx] or Match.HALF_OPTIONS[1]
  local lbl = opt.lbl or opt.label or (math.floor((opt.secs or 120) / 60) .. " MIN")
  return lbl .. " / HALF (" .. math.floor((opt.secs or 120) * 2 / 60) .. "M TOTAL)"
end

---------------------------------------------------------------- Tournament Setup
function UI.drawTourneySetup(cfg, sel, hasSave, teams)
  Pix.ditherBg(UW, UH)
  Pix.arcadeTitle("TOURNAMENT SETUP", 0, 8, 2, "center", UW)

  local club = teams[cfg.teamIdx] or teams[1]
  local diffName = (Match.DIFFICULTIES[Match.DIFF_KEYS[cfg.diffIdx]] or Match.DIFFICULTIES.normal).name:upper()
  local cupName = Bracket.PRESET_NAMES[cfg.nameIdx] or "NEPAL CUP 26"
  local rows = {
    { label = "CUP NAME",    val = "< " .. cupName .. " >" },
    { label = "FORMAT",      val = cfg.teamCount == 4 and "< 4 TEAMS (SF-FINAL) >" or "< 8 TEAMS (QF-FINAL) >" },
    { label = "MATCH TIME",  val = "< " .. halfLabel(cfg.halfIdx) .. " >" },
    { label = "EXTRA TIME",  val = cfg.extraTime and "< ON (ET + PENS) >" or "< OFF (DIRECT PENS) >" },
    { label = "DIFFICULTY",  val = "< " .. diffName .. " >" },
    { label = "YOUR CLUB",   val = "< " .. club.name:upper() .. " >", col = teamCol(club) },
    { label = "START NEW TOURNAMENT", action = "start" },
  }
  if hasSave then
    rows[#rows + 1] = { label = "RESUME SAVED TOURNAMENT", action = "resume" }
  end

  local rowH = hasSave and 20 or 22
  local y0 = 34
  for i, r in ipairs(rows) do
    local y = y0 + (i - 1) * (rowH + 2)
    local act = (i == sel)
    local fill = act and (r.action == "start" and { 0.10, 0.44, 0.24, 1 } or (r.action == "resume" and { 0.10, 0.34, 0.56, 1 } or { 0.14, 0.32, 0.50, 1 }))
      or { 0.06, 0.10, 0.17, 0.96 }
    local bdr = act and { 1, 0.92, 0.22, 1 } or { 0.26, 0.42, 0.62, 1 }
    Pix.box(16, y, UW - 32, rowH, fill, bdr)
    if r.action then
      Pix.print(r.label, 16, y + math.floor((rowH - 7) / 2), 1,
        act and { 1, 0.95, 0.32, 1 } or { 0.88, 0.96, 1, 1 }, "center", UW - 32, true)
    else
      Pix.print(r.label, 24, y + math.floor((rowH - 7) / 2), 1, { 0.72, 0.86, 1, 1 }, "left", 110, true)
      if r.col then
        love.graphics.setColor(r.col)
        love.graphics.rectangle("fill", 132, y + 4, 6, rowH - 8)
      end
      local fitted = Pix.fit(r.val, 250, 1, 1)
      Pix.print(fitted, 144, y + math.floor((rowH - 7) / 2), 1,
        act and { 1, 0.94, 0.28, 1 } or { 0.96, 0.98, 1, 1 }, "right", UW - 168, true)
    end
  end

  MenuUI.navBar("UP/DN:ROW  L/R:EDIT  ENTER:START  ESC:BACK",
    "< BACK", function() love.keypressed("escape") end,
    "START >", function() love.keypressed("return") end)
end

---------------------------------------------------------------- League Setup
function UI.drawLeagueSetup(cfg, sel, hasSave, teams)
  Pix.ditherBg(UW, UH)
  Pix.arcadeTitle("WORLD LEAGUE", 0, 5, 2, "center", UW)
  Pix.print("CONFIGURE INTERNATIONAL OR CLUB LEAGUE", 0, 25, 1, { 0.45, 0.92, 1, 1 }, "center", UW, true)

  local pool = (cfg.useNations ~= false) and Nations.all() or teams
  local club = pool[((cfg.teamIdx - 1) % #pool) + 1] or pool[1]
  local diffName = (Match.DIFFICULTIES[Match.DIFF_KEYS[cfg.diffIdx]] or Match.DIFFICULTIES.normal).name:upper()
  local isMgr = (cfg.playMode == "manager")
  local size = (cfg.useNations ~= false) and (cfg.size or 8) or 8
  local rows = {
    { label = "COMPETITION", val = (cfg.useNations ~= false) and ("< WORLD (" .. size .. " NATIONS) >") or "< NEPAL CLUBS (8) >" },
    { label = "PLAY STYLE",  val = isMgr and "< MANAGER MODE (AI WATCH) >" or "< PLAYER MODE (PLAY) >" },
    { label = "YOUR TEAM",   val = "< " .. club.name:upper() .. " >", col = teamCol(club), team = club },
    { label = "MATCH TIME",  val = "< " .. halfLabel(cfg.halfIdx) .. " >" },
    { label = "DIFFICULTY",  val = "< " .. diffName .. " >" },
    { label = "START NEW SEASON", action = "start" },
  }
  if hasSave then
    rows[#rows + 1] = { label = "RESUME SAVED SEASON", action = "resume" }
  end

  local rowH = hasSave and 18 or 20
  local y0 = 38
  for i, r in ipairs(rows) do
    local y = y0 + (i - 1) * (rowH + 3)
    local act = (i == sel)
    local fill = act and (r.action == "start" and { 0.10, 0.44, 0.24, 1 } or (r.action == "resume" and { 0.10, 0.34, 0.56, 1 } or { 0.14, 0.32, 0.50, 1 }))
      or { 0.06, 0.10, 0.17, 0.96 }
    local bdr = act and { 1, 0.92, 0.22, 1 } or { 0.26, 0.42, 0.62, 1 }
    Pix.box(16, y, UW - 32, rowH, fill, bdr)
    if r.action then
      Pix.print(r.label, 16, y + math.floor((rowH - 7) / 2), 1,
        act and { 1, 0.95, 0.32, 1 } or { 0.88, 0.96, 1, 1 }, "center", UW - 32, true)
    else
      Pix.print(r.label, 24, y + math.floor((rowH - 7) / 2), 1, { 0.72, 0.86, 1, 1 }, "left", 104, true)
      if r.team and r.team.flag then
        Nations.drawFlag(r.team, 126, y + 3, 18, rowH - 6)
      elseif r.col then
        love.graphics.setColor(r.col)
        love.graphics.rectangle("fill", 130, y + 4, 6, rowH - 8)
      end
      Pix.print(Pix.fit(r.val, 246, 1, 1), 148, y + math.floor((rowH - 7) / 2), 1,
        act and { 1, 0.94, 0.28, 1 } or { 0.96, 0.98, 1, 1 }, "right", UW - 172, true)
    end
  end

  local desc = isMgr
    and "MANAGER: WATCH AI SIMULATE BOTH TEAMS. ADJUST SPEED OR SKIP."
    or  "PLAYER: CONTROL YOUR SQUAD DIRECTLY WITH KEYBOARD OR TOUCH."
  Pix.box(16, 195, UW - 32, 20, { 0.05, 0.09, 0.16, 0.96 }, { 0.22, 0.46, 0.68, 1 })
  Pix.print(Pix.fit(desc, UW - 44, 1, 1), 22, 201, 1, { 0.86, 0.94, 1, 1 }, "center", UW - 44, true)

  MenuUI.navBar("UP/DN:ROW  L/R:EDIT  ENTER:START  ESC:BACK",
    "< BACK", function() love.keypressed("escape") end,
    "START >", function() love.keypressed("return") end)
end

---------------------------------------------------------------- League Hub
local function drawTabs(league, tab)
  local tabs = league.completed
    and { "TABLE", "FIXTURES", "SCORERS", "ASSISTS", "SUMMARY" }
    or  { "TABLE", "FIXTURES", "SCORERS", "ASSISTS" }
  local n = #tabs
  local tw = math.floor((UW - 16 - (n - 1) * 4) / n)
  for i, name in ipairs(tabs) do
    local tx = 8 + (i - 1) * (tw + 4)
    local act = (i == tab)
    Pix.box(tx, 24, tw, 15, act and { 0.12, 0.42, 0.66, 1 } or { 0.06, 0.10, 0.18, 1 },
      act and { 1, 0.92, 0.24, 1 } or { 0.24, 0.36, 0.54, 1 })
    Pix.print(name, tx, 28, 1, act and { 1, 0.94, 0.30, 1 } or { 0.76, 0.86, 0.96, 1 }, "center", tw, true)
  end
end

local function drawStandingsTab(league)
  local rows = league:standings()
  -- Header bar
  Pix.box(8, 43, UW - 16, 14, { 0.08, 0.16, 0.28, 1 }, { 0.30, 0.52, 0.76, 1 })
  local cols = {
    { "#", 12, 16, "left" }, { "CLUB", 30, 126, "left" },
    { "MP", 160, 24, "right" }, { "W", 188, 22, "right" }, { "D", 214, 22, "right" }, { "L", 240, 22, "right" },
    { "GF", 266, 26, "right" }, { "GA", 296, 26, "right" }, { "GD", 326, 32, "right" }, { "PTS", 364, 44, "right" },
  }
  for _, c in ipairs(cols) do
    Pix.print(c[1], c[2], 47, 1, { 0.65, 0.88, 1, 1 }, c[4], c[3])
  end

  local shown = math.min(8, #rows)
  for idx = 1, shown do
    local r = rows[idx]
    local y = 59 + (idx - 1) * 19
    local isUser = (r.team.id == league.userId)
    local fill = isUser and { 0.12, 0.26, 0.44, 1 } or (idx % 2 == 1 and { 0.06, 0.10, 0.17, 0.95 } or { 0.08, 0.13, 0.21, 0.95 })
    local bdr = (idx == 1) and { 1, 0.84, 0.20, 1 } or (isUser and { 0.30, 0.86, 1, 1 } or { 0.18, 0.28, 0.42, 1 })
    Pix.box(8, y, UW - 16, 17, fill, bdr)
    love.graphics.setColor(teamCol(r.team))
    love.graphics.rectangle("fill", 10, y + 2, 3, 13)
    local posCol = (idx == 1) and { 1, 0.90, 0.24, 1 } or { 0.86, 0.92, 1, 1 }
    Pix.print(tostring(idx), 15, y + 5, 1, posCol, "left", 14, true)
    local clubName = Pix.fit(r.team.name:upper(), 124, 1, 1)
    Pix.print(clubName, 30, y + 5, 1, isUser and { 1, 0.94, 0.30, 1 } or { 0.94, 0.96, 1, 1 }, "left", 126, true)
    Pix.print(tostring(r.mp), 160, y + 5, 1, { 0.84, 0.90, 0.98, 1 }, "right", 24)
    Pix.print(tostring(r.w),  188, y + 5, 1, { 0.48, 0.98, 0.62, 1 }, "right", 22)
    Pix.print(tostring(r.d),  214, y + 5, 1, { 0.86, 0.88, 0.92, 1 }, "right", 22)
    Pix.print(tostring(r.l),  240, y + 5, 1, { 1.00, 0.50, 0.50, 1 }, "right", 22)
    Pix.print(tostring(r.gf), 266, y + 5, 1, { 0.86, 0.92, 1, 1 }, "right", 26)
    Pix.print(tostring(r.ga), 296, y + 5, 1, { 0.86, 0.92, 1, 1 }, "right", 26)
    local gdStr = (r.gd > 0 and "+" or "") .. tostring(r.gd)
    Pix.print(gdStr, 326, y + 5, 1, r.gd >= 0 and { 0.70, 0.94, 1, 1 } or { 1, 0.62, 0.58, 1 }, "right", 32)
    Pix.print(tostring(r.pts), 364, y + 5, 1, { 1, 0.92, 0.28, 1 }, "right", 44, true)
  end
end

local function drawFixturesTab(league, weekView)
  local totalWeeks = #league.weeks
  local wk = math.max(1, math.min(totalWeeks, weekView or league.week))
  Pix.box(8, 43, UW - 16, 16, { 0.08, 0.16, 0.28, 1 }, { 0.30, 0.52, 0.76, 1 })
  local tag = (wk == league.week and not league.completed) and " (CURRENT)" or (wk < league.week and " (DONE)" or "")
  Pix.print("<  MATCHWEEK " .. wk .. " OF " .. totalWeeks .. tag .. "  >", 8, 48, 1,
    { 1, 0.94, 0.30, 1 }, "center", UW - 16, true)

  local fxList = league:weekFixtures(wk)
  for i, f in ipairs(fxList) do
    local y = 65 + (i - 1) * 35
    local homeT, awayT = league.byId[f.homeId], league.byId[f.awayId]
    local isUser = (f.homeId == league.userId or f.awayId == league.userId)
    local fill = isUser and { 0.11, 0.24, 0.42, 1 } or { 0.06, 0.10, 0.17, 0.96 }
    local bdr = isUser and { 1, 0.90, 0.24, 1 } or { 0.22, 0.34, 0.52, 1 }
    Pix.box(10, y, UW - 20, 30, fill, bdr)
    love.graphics.setColor(teamCol(homeT)); love.graphics.rectangle("fill", 12, y + 2, 4, 26)
    love.graphics.setColor(teamCol(awayT)); love.graphics.rectangle("fill", UW - 16, y + 2, 4, 26)

    local hName = Pix.fit(homeT.name:upper(), 146, 1, 1)
    local aName = Pix.fit(awayT.name:upper(), 146, 1, 1)
    Pix.print(hName, 20, y + 7, 1, (f.homeId == league.userId) and { 1, 0.94, 0.30, 1 } or { 0.94, 0.96, 1, 1 }, "left", 150, true)
    Pix.print(aName, UW - 170, y + 7, 1, (f.awayId == league.userId) and { 1, 0.94, 0.30, 1 } or { 0.94, 0.96, 1, 1 }, "right", 150, true)

    local mid = f.played and (f.hg .. " - " .. f.ag) or "VS"
    Pix.box(UW / 2 - 26, y + 5, 52, 18, f.played and { 0.04, 0.08, 0.14, 1 } or { 0.12, 0.34, 0.24, 1 }, { 0.35, 0.56, 0.78, 1 })
    Pix.print(mid, UW / 2 - 26, y + 10, 1, f.played and { 1, 0.92, 0.28, 1 } or { 0.55, 1, 0.70, 1 }, "center", 52, true)
    local status = f.played and "FULL TIME" or (isUser and "YOUR MATCH" or "UPCOMING")
    Pix.print(status, 20, y + 19, 1, isUser and { 0.45, 0.92, 1, 1 } or { 0.58, 0.70, 0.84, 1 }, "left", 120)
  end
end

local function drawLeaderTab(rows, title, primaryKey)
  Pix.box(8, 43, UW - 16, 14, { 0.08, 0.16, 0.28, 1 }, { 0.30, 0.52, 0.76, 1 })
  Pix.print("#",      14, 47, 1, { 0.65, 0.88, 1, 1 }, "left", 18)
  Pix.print("PLAYER", 36, 47, 1, { 0.65, 0.88, 1, 1 }, "left", 148)
  Pix.print("CLUB",  188, 47, 1, { 0.65, 0.88, 1, 1 }, "left", 104)
  Pix.print("MP",    296, 47, 1, { 0.65, 0.88, 1, 1 }, "right", 28)
  Pix.print(primaryKey == "goals" and "GOALS" or "ASSISTS", 332, 47, 1, { 1, 0.92, 0.28, 1 }, "right", 46)
  Pix.print(primaryKey == "goals" and "AST" or "GLS",       382, 47, 1, { 0.65, 0.88, 1, 1 }, "right", 28)

  if #rows == 0 then
    Pix.box(24, 96, UW - 48, 36, { 0.06, 0.10, 0.18, 0.95 }, { 0.26, 0.44, 0.66, 1 })
    Pix.print("NO " .. title .. " RECORDED YET", 24, 110, 1, { 0.84, 0.92, 1, 1 }, "center", UW - 48, true)
    return
  end

  for i = 1, math.min(8, #rows) do
    local r = rows[i]
    local y = 59 + (i - 1) * 19
    local fill = (i == 1) and { 0.14, 0.24, 0.38, 1 } or (i % 2 == 1 and { 0.06, 0.10, 0.17, 0.95 } or { 0.08, 0.13, 0.21, 0.95 })
    Pix.box(8, y, UW - 16, 17, fill, (i == 1) and { 1, 0.84, 0.20, 1 } or { 0.18, 0.28, 0.42, 1 })
    Pix.print(tostring(i), 14, y + 5, 1, i == 1 and { 1, 0.90, 0.24, 1 } or { 0.86, 0.92, 1, 1 }, "left", 18, true)
    local pLabel = ((r.num and ("#" .. r.num .. " ") or "") .. (r.name or "")):upper()
    Pix.print(Pix.fit(pLabel, 146, 1, 1), 36, y + 5, 1, { 0.96, 0.98, 1, 1 }, "left", 148, true)
    Pix.print(Pix.fit(r.teamShort or "", 100, 1, 1), 188, y + 5, 1, { 0.55, 0.88, 1, 1 }, "left", 104)
    Pix.print(tostring(r.mp or 0), 296, y + 5, 1, { 0.84, 0.90, 0.98, 1 }, "right", 28)
    local pVal = primaryKey == "goals" and r.goals or r.assists
    local sVal = primaryKey == "goals" and r.assists or r.goals
    Pix.print(tostring(pVal or 0), 332, y + 5, 1, { 1, 0.92, 0.28, 1 }, "right", 46, true)
    Pix.print(tostring(sVal or 0), 382, y + 5, 1, { 0.72, 0.88, 1, 1 }, "right", 28)
  end
end

local function drawSummaryTab(league)
  local s = league:summary()
  Pix.box(10, 44, UW - 20, 44, { 0.12, 0.24, 0.40, 1 }, { 1, 0.86, 0.22, 1 })
  Pix.print("LEAGUE CHAMPIONS", 10, 50, 1, { 1, 0.92, 0.28, 1 }, "center", UW - 20, true)
  local champ = s.champion and s.champion.name:upper() or "TBD"
  local fitted, sc = Pix.fit(champ, UW - 36, 2, 1)
  Pix.print(fitted, 18, 63, sc, { 1, 1, 1, 1 }, "center", UW - 36, true)

  local cards = {
    { "GOLDEN BOOT", s.topScorer and (s.topScorer.name:upper() .. " (" .. s.topScorer.goals .. "G)") or "NONE" },
    { "TOP ASSISTS", s.topAssist and (s.topAssist.name:upper() .. " (" .. s.topAssist.assists .. "A)") or "NONE" },
    { "BEST ATTACK", s.bestAttack and (s.bestAttack.team.short .. " (" .. s.bestAttack.gf .. " GF)") or "NONE" },
    { "BEST DEFENSE", s.bestDefense and (s.bestDefense.team.short .. " (" .. s.bestDefense.ga .. " GA)") or "NONE" },
  }
  for i, c in ipairs(cards) do
    local col = (i - 1) % 2
    local row = math.floor((i - 1) / 2)
    local x = 10 + col * 206
    local y = 94 + row * 42
    Pix.box(x, y, 200, 36, { 0.06, 0.10, 0.18, 0.96 }, { 0.28, 0.48, 0.72, 1 })
    Pix.print(c[1], x + 8, y + 6, 1, { 0.45, 0.90, 1, 1 }, "left", 184, true)
    Pix.print(Pix.fit(c[2], 184, 1, 1), x + 8, y + 20, 1, { 1, 0.94, 0.30, 1 }, "left", 184, true)
  end

  Pix.box(10, 180, UW - 20, 28, { 0.05, 0.09, 0.16, 0.96 }, { 0.22, 0.38, 0.58, 1 })
  Pix.print(("TOTAL MATCHES: %d   ·   TOTAL GOALS: %d"):format(s.totalMatches, s.totalGoals),
    10, 189, 1, { 0.92, 0.96, 1, 1 }, "center", UW - 20, true)
end

function UI.drawLeagueHub(league, tab, weekView)
  Pix.ditherBg(UW, UH)
  -- Top header bar
  Pix.box(0, 0, UW, 20, { 0.05, 0.09, 0.16, 1 }, nil)
  Pix.print("PIXEL LEAGUE", 10, 6, 1, { 1, 0.92, 0.26, 1 }, "left", 160, true)
  local wkStr = league.completed and "SEASON COMPLETE" or ("MATCHWEEK " .. league.week .. " / " .. #league.weeks)
  Pix.print(wkStr, 170, 6, 1, { 0.45, 0.92, 1, 1 }, "center", 140, true)
  local halfMin = math.floor((league.halfSecs or 120) / 60)
  local modeTag = (league.playMode == "manager") and "MGR" or "PLY"
  Pix.print(modeTag .. " · " .. halfMin .. "M", UW - 104, 6, 1,
    (league.playMode == "manager") and { 0.45, 0.96, 0.68, 1 } or { 0.86, 0.92, 1, 1 }, "right", 94, true)

  drawTabs(league, tab)

  if tab == 1 then
    drawStandingsTab(league)
  elseif tab == 2 then
    drawFixturesTab(league, weekView)
  elseif tab == 3 then
    drawLeaderTab(league:topScorers(8), "GOALS", "goals")
  elseif tab == 4 then
    drawLeaderTab(league:topAssists(8), "ASSISTS", "assists")
  else
    drawSummaryTab(league)
  end

  local actWord = (league.playMode == "manager") and "WATCH" or "PLAY"
  local foot
  if league.completed then
    foot = "1-5/TAB:VIEWS  ENTER:NEW SEASON  ESC:MENU"
  elseif tab == 2 then
    foot = "TAB:VIEWS  L/R:WEEK  ENTER:" .. actWord .. " MATCH  ESC:MENU"
  else
    foot = "1-4/TAB:VIEWS  ENTER:" .. actWord .. " WEEK " .. league.week .. "  ESC:MENU"
  end
  local cLbl = league.completed and "NEW SEASON >" or (actWord .. " MATCH >")
  MenuUI.navBar(foot,
    "< MENU", function() love.keypressed("escape") end,
    cLbl, function() love.keypressed("return") end)
end

---------------------------------------------------------------- Post-Kit Play Style Screen
function UI.drawPlayStyle(sel)
  Pix.ditherBg(UW, UH)
  Pix.arcadeTitle("CHOOSE PLAY STYLE", 0, 14, 2, "center", UW)
  Pix.print("HOW DO YOU WANT TO PLAY THIS MATCH?", 0, 40, 1, { 0.65, 0.88, 1, 1 }, "center", UW, true)

  local cards = {
    {
      title = "PLAYER MODE",
      tag = "DIRECT CONTROL",
      desc = "CONTROL YOUR SQUAD DIRECTLY WITH KEYBOARD OR MOBILE TOUCH CONTROLS.",
      col = { 0.20, 0.85, 1.00, 1 },
    },
    {
      title = "MANAGER MODE",
      tag = "AI SIMULATION",
      desc = "WATCH BOTH TEAMS PLAY LIVE. ADJUST 1X-4X SPEED OR SKIP TO RESULT.",
      col = { 0.35, 0.96, 0.62, 1 },
    },
  }
  for i, c in ipairs(cards) do
    local x = 16 + (i - 1) * 202
    local y, w, h = 62, 192, 134
    local active = (sel == i)
    local fill = active and { 0.12, 0.28, 0.46, 1 } or { 0.06, 0.09, 0.16, 0.96 }
    local bdr  = active and { 1, 0.90, 0.22, 1 } or { 0.28, 0.44, 0.66, 1 }
    Pix.box(x, y, w, h, fill, bdr)
    Pix.box(x + 12, y + 12, w - 24, 16, active and { 0.08, 0.18, 0.30, 1 } or { 0.05, 0.07, 0.12, 1 }, c.col)
    Pix.print(c.tag, x + 12, y + 17, 1, c.col, "center", w - 24, true)
    Pix.print(c.title, x + 8, y + 40, 1, { 1, 0.94, 0.35, 1 }, "center", w - 16, true)
    Pix.printWrapped(c.desc, x + 12, y + 58, 1, { 0.88, 0.94, 1, 1 }, "center", w - 24, 4, true)
    if active then
      Pix.print("SELECTED", x, y + 114, 1, { 0.48, 1, 0.62, 1 }, "center", w, true)
    end
  end

  MenuUI.navBar("LEFT/RIGHT: CHOOSE    ENTER: KICK OFF    ESC: BACK",
    "< BACK", function() love.keypressed("escape") end,
    "KICK OFF >", function() love.keypressed("return") end)
end

return UI
