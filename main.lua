-- PIXEL CUP 8 — arcade pixel football, 8-team knockout cup.
-- Move: Arrow keys   Sprint: Shift   Switch: Q/C   Powerup: Space   Pause: P
-- On ball:  S pass | Ctrl+S lob pass | D lob | Hold/release X through ball | A shoot | Ctrl+A lob shot
-- Off ball: S press | D slide tackle | A standing tackle | X GK rush out
local E        = require("engine")
local Teams    = require("src.data.teams")
local Kits     = require("src.data.kits")
local Bracket  = require("src.competitions.bracket")
local Match    = require("src.gameplay.match.match")
local M        = {
  League   = require("src.competitions.league"),
  LeagueUI = require("src.ui.league_ui"),
  Env      = require("src.data.environment"),
  EnvUI    = require("src.ui.env_ui"),
  Nations  = require("src.data.nations"),
  WC        = require("src.competitions.worldcup"),
  WorldUI   = require("src.ui.world_ui"),
  MenuUI     = require("src.ui.menu_ui"),
  Broadcast  = require("src.ui.broadcast"),
  Commentary = require("src.audio.commentary"),
  TrophyUI   = require("src.ui.trophy_ui"),
  Training   = require("src.gameplay.training.training"),
  TrainingUI = require("src.ui.training_ui"),
  Brand      = require("src.ui.brand"),
}
local Render   = require("src.presentation.rendering.render")
local Color    = require("engine.color")
local Stadium  = require("src.presentation.stadium.stadium")
local Hud      = require("src.ui.hud")
local Pix      = require("src.ui.pixfont")
local Replay   = require("src.presentation.replays.replay")
local Touch        = require("src.input.mobile.touch")
local TouchPreview = require("src.input.mobile.touch_preview")
local Audio        = require("src.audio.audio_manager")
local DevLab       = require("src.developer.dashboard.dev_mode")
local dev          = { on = false, slow = false }   -- DEV MODE (F1). See .claude/skills/dev-tools
local devTapCount, devTapT = 0, 0                   -- Deliberate 5-tap unlock on NEPALI TV badge for Mobile Controls Preview

local VW, VH   = 640, 360            -- low-res pixel canvas (exact 2x at 720p, 3x at 1080p)
local HALF     = 60                  -- seconds per half (match is shown as 90')
local MATCH_ANIMS = {
  "idle", "run", "dribble", "pass", "lob", "kick", "header", "bicycle", "slide", "stand_tackle",
  "celebrate", "celebrate_siuuu", "celebrate_slide", "celebrate_airplane", "celebrate_backflip", "celebrate_cold",
  "sad", "keeper_dive",
}
local NUMBERS  = { 1, 2, 4, 5, 3, 7, 6, 8, 11, 9, 10 }

local state, prevState, jobs, jobTotal, afterJobs = "boot", "title", {}, 0, nil
local cache, fonts = {}, {}
local ev = {}
local sel, diffIdx, themeIdx, pauseSel, preSel, titleSel, bracket, user = 1, 2, 1, 1, 1, 1, nil, nil
local kickoffStage, kickoffUser, kickoffOpponent, kickoffMode, kickoffDrawIdx = nil, nil, nil, false, 1
local comp = {
  kickoffHalfIdx = 1,
  leagueMode = false, league = nil, leagueTab = 1, leagueWeekView = 1,
  wcMode = false, wc = nil, wcTab = 1, wcGroupView = 1,
  wcCfg = { size = 32, nationIdx = 1, halfIdx = 1, diffIdx = 2 }, wcSel = 1,
  contIdx = 1, nationSel = 1,
  managerMode = false, simSpeed = 1,
  playStyleSel = 1, pendingStyle = nil,
  weatherIdx = 1, venueIdx = 1, stadiumIdx = 7, envSection = 1, pendingEnv = nil,
  tourneyCfg = { nameIdx = 1, teamCount = 8, halfIdx = 1, extraTime = true, diffIdx = 2, teamIdx = 1 },
  tourneySel = 1,
  leagueCfg = { useNations = true, size = 8, playMode = "player", teamIdx = 1, halfIdx = 1, diffIdx = 2 },
  leagueSetupSel = 1,
}
local subFocus, subCursor, subOutSlot, subBenchIndex, subStep, subMessage = 1, 2, nil, 1, 1, ""
local preMatchDef = nil
local pendingPowerMatch, powerPickIdx = nil, 1
local settingsSel = 1
local kitContext, selectedKits, kitRow, kitMessage = nil, nil, 1, ""
local POWER_ABILITIES = {
  { id = "power_kick",   name = "POWER SHOT",   desc = "Complete 5 passes to unleash an unstoppable top-corner rocket. One use." },
  { id = "spinner_shot", name = "SPINNER SHOT", desc = "Whip an extreme banana-curve strike into the top corner. One use." },
  { id = "freezer",      name = "FREEZER",      desc = "Freeze the full opposing team, including its keeper, for 15 seconds." },
}
local match, actors, cam, paused, canvas, uiCanvas = nil, nil, { x = 0, y = 0, shakeT = 0, shakePower = 0, impact = 0, goalSequence = 0 }, false, nil, nil
local homeBgImg = nil
local replay = Replay.new()
local UW, UH = 426, 240              -- low-res 16-bit pixel canvas for ALL menus & pause!
local current, matchResult, champion, tick = nil, nil, nil, 0

---------------------------------------------------------------- helpers
local BOOTS = { "#ef4444", "#3b82f6", "#f472b6", "#a855f7", "#111827", "#10b981", "#f59e0b" }
local function playerCfg(team, kit, slot, gkKit)
  local P = E.presets
  local num = (team.squad and team.squad[slot] and team.squad[slot].num) or NUMBERS[slot] or slot
  local cfg = {
    skin = P.skin[(team.id*2 + slot) % #P.skin + 1],
    hair = P.hair[(team.id*3 + slot*5) % #P.hair + 1],
    hairStyle = P.hairStyles[(team.id + slot*3) % #P.hairStyles + 1],
    number = tostring(num), shoes = BOOTS[(team.id*3 + slot) % #BOOTS + 1],
    headband = false, cap = false, scarf = false, facepaint = false,
  }
  for k, v in pairs(kit) do cfg[k] = v end
  if slot == 1 then
    for k, v in pairs(gkKit) do cfg[k] = v end
    cfg.sleeveLen = 0.95
  end
  return cfg
end

local function queue(key, cfg, only, done)
  if cache[key] then done(cache[key]); return end
  jobs[#jobs+1] = { key = key, cfg = cfg, only = only, done = done }
  jobTotal = jobTotal + 1
end

local function runJobs(dt)
  local n = 0
  while #jobs > 0 and n < 4 do
    local j = table.remove(jobs, 1)
    local a = E.bake(j.cfg, "football", j.only)
    cache[j.key] = a
    j.done(a)
    n = n + 1
  end
  if #jobs == 0 then
    jobTotal = 0
    local f = afterJobs; afterJobs = nil
    if f then f() end
  end
end

local previews = {}

---------------------------------------------------------------- match setup
local function allSelectableTeams()
  local list = {}
  for _, t in ipairs(M.Nations.all()) do list[#list + 1] = t end
  for _, t in ipairs(Teams) do list[#list + 1] = t end
  return list
end

local function currentKickoffPool()
  local tab = M.WorldUI.CONT_TABS[comp.contIdx] or M.WorldUI.CONT_TABS[1]
  if tab.id == "Clubs" then return Teams end
  return M.Nations.byContinent(tab.id)
end

local function prepareMatch(m, isKickoff, ability, chosenKits, isLeague, isWC)
  local a, b = m.a or m.home, m.b or m.away
  if b == user then a, b = b, a end            -- the human is always side 1 (attacks right)
  chosenKits = chosenKits or Kits.select(a, b)
  local kitA, kitB, gkA, gkB = chosenKits.home, chosenKits.away, chosenKits.gkHome, chosenKits.gkAway
  actors = { {}, {} }
  for side, def in ipairs{ { a, kitA, gkA }, { b, kitB, gkB } } do
    for slot = 1, Match.TEAM_SIZE + 5 do
      local team, kit, gk = def[1], def[2], def[3]
      local num = (team.squad and team.squad[slot] and team.squad[slot].num) or slot
      local key = table.concat({ team.id, kit.jersey, kit.jersey2, kit.shorts, kit.socks, kit.jerseyStyle,
        gk.jersey, gk.jersey2, gk.shorts, gk.socks, slot, num }, "_")
      queue(key, playerCfg(team, kit, slot, gk), MATCH_ANIMS, function(act) actors[side][slot] = act end)
    end
  end
  current = { m = m, a = a, b = b, kitSelection = chosenKits }
  afterJobs = function()
    local halfSecs = HALF
    local drawRule = "et_pens"
    local diffKey = Match.DIFF_KEYS[diffIdx]
    local roundName = "WORLD CUP"
    local knockout = (not isKickoff) and (not isLeague)
    if isWC and comp.wc then
      halfSecs = comp.wc.halfSecs or 120
      knockout = (comp.wc.stage == "knockout")
      drawRule = knockout and "et_pens" or "draw"
      diffKey = comp.wc.difficulty or diffKey
      roundName = comp.wc:currentRoundName()
    elseif isLeague and comp.league then
      halfSecs = comp.league.halfSecs or 120
      drawRule = "draw"
      diffKey = comp.league.difficulty or diffKey
      roundName = "MATCHWEEK " .. comp.league.week
    elseif isKickoff then
      halfSecs = (Match.HALF_OPTIONS[comp.kickoffHalfIdx] and Match.HALF_OPTIONS[comp.kickoffHalfIdx].secs) or 120
      drawRule = Match.DRAW_RULE_KEYS[kickoffDrawIdx]
      roundName = "KICK OFF"
    elseif bracket then
      halfSecs = bracket.halfSecs or 120
      drawRule = bracket:drawRule()
      diffKey = bracket.difficulty or diffKey
      roundName = (bracket.title or "NEPAL CUP") .. " · " .. bracket:name()
    end
    local isMgr = (isLeague and comp.league and comp.league.playMode == "manager") and true or false
    local wKey = M.Env.WEATHER_KEYS[comp.weatherIdx] or "sunny"
    local vKey = M.Env.VENUE_KEYS[comp.venueIdx] or "packed_stadium"
    local sKey = M.Env.STADIUM_KEYS[comp.stadiumIdx] or "global_crown"
    local stadInfo = M.Env.STADIUMS and M.Env.STADIUMS[sKey]
    local stadName = (stadInfo and stadInfo.name) or "NATIONAL ARENA"
    local bcOpts = { compId = "friendly", stage = "INTERNATIONAL FRIENDLY", stadiumName = stadName }
    if isWC and comp.wc then
      bcOpts = {
        compId = "worldcup",
        compName = "INTERNATIONAL WORLD CUP",
        stage = comp.wc:currentRoundName(),
        stadiumName = stadName,
      }
    elseif isLeague and comp.league then
      local hRank, hPts, aRank, aPts
      local tbl = comp.league:standings()
      for pos, row in ipairs(tbl) do
        if row.id == a.id then hRank, hPts = pos, row.pts end
        if row.id == b.id then aRank, aPts = pos, row.pts end
      end
      bcOpts = {
        compId = "league",
        compName = "WORLD INTERNATIONAL LEAGUE",
        stage = ("MATCHWEEK %02d"):format(comp.league.week or 1),
        homeRank = hRank, homePts = hPts, awayRank = aRank, awayPts = aPts,
        stadiumName = stadName,
      }
    elseif bracket then
      bcOpts = {
        compId = "worldcup",
        compName = (bracket.title or "KNOCKOUT CUP"):upper(),
        stage = bracket:name(),
        stadiumName = stadName,
      }
    end
    match = Match.new(a, b, {
      humans = isMgr and 0 or 1, half = halfSecs, knockout = knockout,
      drawRule = drawRule,
      kickoff = math.random(2),
      difficulty = diffKey, powerups = false, selectedAbility = isMgr and nil or ability,
      weather = wKey, venue = vKey,
      intro = true, roundName = roundName,
      broadcast = M.Broadcast.buildMeta(bcOpts),
    })
    match.stadiumId = sKey
    match.kitSelection, match.refereeKit = chosenKits, chosenKits.referee
    M.Commentary.resetMatch()
    if Audio.Crowd then Audio.Crowd.resetMatch() end
    cam.goalSequence, cam.shakeT, cam.shakePower, cam.impact, cam.powerKick = 0, 0, 0, 0, nil
    cam.lateTension = false
    Render.build(match, M.Env.getStadium(sKey).themeIdx or themeIdx, vKey, wKey, sKey)
    replay:reset()
    Touch.reset()
    cam.x, cam.y = -60, -40
    matchResult, paused, pauseSel = nil, false, 1
    kickoffMode = isKickoff or false
    comp.leagueMode = isLeague or false
    comp.wcMode = isWC or false
    comp.managerMode = isMgr
    comp.simSpeed = 1
    state = "match"
  end
  state = "loading"
end

comp.startTraining = function(mode, lessonIdx)
  local a = Teams[1]
  local b = Teams[2]
  local chosenKits = Kits.select(a, b)
  local kitA, kitB, gkA, gkB = chosenKits.home, chosenKits.away, chosenKits.gkHome, chosenKits.gkAway
  actors = { {}, {} }
  for side, def in ipairs{ { a, kitA, gkA }, { b, kitB, gkB } } do
    for slot = 1, Match.TEAM_SIZE do
      local team, kit, gk = def[1], def[2], def[3]
      local num = (team.squad and team.squad[slot] and team.squad[slot].num) or slot
      local key = table.concat({ team.id, kit.jersey, kit.jersey2, kit.shorts, kit.socks, kit.jerseyStyle,
        gk.jersey, gk.jersey2, gk.shorts, gk.socks, slot, num }, "_")
      queue(key, playerCfg(team, kit, slot, gk), MATCH_ANIMS, function(act) actors[side][slot] = act end)
    end
  end
  afterJobs = function()
    comp.training = M.Training.createSession(mode, { lessonIdx = lessonIdx, teamA = a, teamB = b })
    local tm = comp.training.match
    tm.kitSelection, tm.refereeKit = chosenKits, chosenKits.referee
    Render.build(tm, 1, "empty_stadium", "sunny", nil)
    Touch.reset()
    Touch.highlightBtn = nil
    cam.x, cam.y, cam.zoom, cam.shakeT, cam.impact = 240, 150, 1, 0, 0
    paused = false
    state = "training_play"
  end
  state = "loading"
end

local function openPowerPicker(m, isKickoff, isLeague, isWC)
  if isKickoff and kickoffUser then
    local home, away = {}, {}
    for k, v in pairs(kickoffUser) do home[k] = v end
    for k, v in pairs(kickoffOpponent) do away[k] = v end
    user, themeIdx = home, Stadium.themeFor(kickoffUser)
    m = { a = home, b = away }
  end
  pendingPowerMatch, powerPickIdx, state = { match = m, kickoff = isKickoff, league = isLeague, wc = isWC }, 1, "powerpicker"
end

local function beginKitSelection(req, ability)
  local a, b = req.match.a or req.match.home, req.match.b or req.match.away
  if b == user then a, b = b, a end
  kitContext = { request = req, ability = ability, a = a, b = b }
  selectedKits, kitRow, kitMessage = Kits.select(a, b), 1, ""
  state = "kitselect"
end

local function changeKitChoice(dir)
  if not kitContext or not selectedKits then return end
  local choice = {
    home = selectedKits.homeIndex, away = selectedKits.awayIndex,
    gkHome = selectedKits.gkHomeIndex, gkAway = selectedKits.gkAwayIndex,
  }
  if kitRow == 1 then choice.home = (choice.home - 1 + dir) % 2 + 1
  elseif kitRow == 2 then choice.away = (choice.away - 1 + dir) % 2 + 1
  elseif kitRow == 3 then choice.gkHome = (choice.gkHome - 1 + dir) % #Kits.keeperOptions + 1
  elseif kitRow == 4 then choice.gkAway = (choice.gkAway - 1 + dir) % #Kits.keeperOptions + 1 end
  selectedKits = Kits.select(kitContext.a, kitContext.b, choice)
  kitMessage = Kits.valid(selectedKits) and "" or "COLOURS CLASH — TRY A DIFFERENT KIT"
end

local function confirmPowerPicker()
  if not pendingPowerMatch then return end
  beginKitSelection(pendingPowerMatch, POWER_ABILITIES[powerPickIdx].id)
end

local function confirmKitSelection()
  if not kitContext or not selectedKits then return end
  if not Kits.valid(selectedKits) then
    kitMessage = "COLOURS CLASH — CHANGE A KIT BEFORE CONFIRMING"
    return
  end
  local ctx = kitContext
  -- Auto-roll a fresh random weather, venue & stadium for every match (user can re-roll or tweak!)
  local roll = M.Env.randomCombo(comp.lastEnvRoll)
  comp.lastEnvRoll = roll
  comp.weatherIdx, comp.venueIdx, comp.stadiumIdx = roll.wIdx, roll.vIdx, roll.sIdx
  comp.pendingEnv = { req = ctx.request, ability = ctx.ability, kits = selectedKits }
  comp.envSection = 1
  state = "envselect"
end

local function finishMatch()
  if not kickoffMode and not comp.leagueMode and bracket and match.timerUsed and match.timerUsed[1] then bracket.timerUsed = true end
  local ga, gb = match.score[1], match.score[2]
  local winner, pens, penScore = nil, false, nil
  local isDrawAllowed = (match.drawRule == "draw") or comp.leagueMode
    or (comp.wcMode and comp.wc and comp.wc.stage == "groups")
  if ga > gb then
    winner = current.a
  elseif gb > ga then
    winner = current.b
  elseif isDrawAllowed then
    -- Group-stage World Cup, League, or Draw-Allowed Friendly: a draw is ALWAYS a real draw (no fake penalties!)
    winner, pens = nil, false
  elseif match.shootout and match.shootout.winner then
    winner = (match.shootout.winner == 1) and current.a or current.b
    pens = true
    penScore = { match.shootout.scores[1], match.shootout.scores[2] }
  else
    winner, pens = Bracket.penalties(current.a, current.b), true
  end
  local m = current.m
  if comp.wcMode and comp.wc then
    local homeIsA = (m.homeId == current.a.id)
    local hg, ag = homeIsA and ga or gb, homeIsA and gb or ga
    local winId = winner and winner.id or nil
    local fp1, fp2 = 0, 0
    for _, p in ipairs(match.players) do
      local pts = (p.yellows or 0) + (p.dismissed and 3 or 0)
      if p.team == 1 then fp1 = fp1 + pts else fp2 = fp2 + pts end
    end
    local fpH, fpA = homeIsA and fp1 or fp2, homeIsA and fp2 or fp1
    comp.wc:recordMatch(m, hg, ag, match.goalLog, winId, pens, fpH, fpA)
    -- Non-blocking incremental background simulation (1 fixture/frame -> ZERO freeze on Android/desktop!)
    comp.wc:prepareSimQueue()
    comp.wc:save()
  elseif comp.leagueMode and comp.league then
    local homeIsA = (m.homeId == current.a.id)
    local hg = homeIsA and ga or gb
    local ag = homeIsA and gb or ga
    local fp1, fp2 = 0, 0
    for _, p in ipairs(match.players) do
      local pts = (p.yellows or 0) + (p.dismissed and 3 or 0)
      if p.team == 1 then fp1 = fp1 + pts else fp2 = fp2 + pts end
    end
    local fpH = homeIsA and fp1 or fp2
    local fpA = homeIsA and fp2 or fp1
    comp.league:recordFixture(m, hg, ag, match.goalLog, fpH, fpA)
    comp.league:simRemainingInWeek()
    comp.league:save()
  elseif not kickoffMode and bracket then
    if m.a == current.a then bracket:record(m, ga, gb, winner, pens) else bracket:record(m, gb, ga, winner, pens) end
    bracket:save()
  end
  matchResult = { ga = ga, gb = gb, winner = winner, pens = pens, penScore = penScore, celeT = 0 }
end

local function skipManagerMatch()
  if not (comp.managerMode and match and not matchResult) then return end
  if match.phase == "intro" then match:skipIntro(); M.Commentary.skipCurrent() end
  replay:skip()
  if match and match.notifyOutOfPlayReplayEnd then match:notifyOutOfPlayReplayEnd() end
  for _ = 1, 90000 do
    match:update(1 / 60, {})
    match.audioEvents = {}
    if match.phase == "over" then break end
  end
  if not matchResult then
    finishMatch()
    Audio.play("fulltime", 0.85, 0.95)
    Audio.play("crowd_late_goal", 0.72)
  end
end

local function cloneTeam(t)
  if not t then return nil end
  local c = {}
  for k, v in pairs(t) do c[k] = v end
  return c
end

local function prepareKickoffMatch()
  if not kickoffUser or not kickoffOpponent then return false end
  kickoffMode = true
  openPowerPicker({ a = kickoffUser, b = kickoffOpponent }, true)
  return true
end

---------------------------------------------------------------- love callbacks
local function syncMobileCanvas()
  if not Touch.mobile then return end
  local sw, sh = love.graphics.getDimensions()
  if sw > 0 and sh > 0 then
    local newVW = math.max(640, math.min(960, math.floor(VH * (sw / sh) + 0.5)))
    if newVW ~= VW or not canvas then
      VW = newVW
      canvas = love.graphics.newCanvas(VW, VH)
      canvas:setFilter("nearest", "nearest")
    end
  end
end

function love.load(args)
  love.graphics.setDefaultFilter("nearest", "nearest")
  Touch.init()
  if Touch.mobile and love.window and love.window.setMode then
    pcall(love.window.setMode, 0, 0, { fullscreen = true, fullscreentype = "desktop", resizable = true, vsync = 1 })
  end
  fonts.xs = love.graphics.newFont(11)
  fonts.s = love.graphics.newFont(15)
  fonts.m = love.graphics.newFont(22)
  fonts.l = love.graphics.newFont(46)
  fonts.xl = love.graphics.newFont(78)
  canvas = love.graphics.newCanvas(VW, VH)
  syncMobileCanvas()
  uiCanvas = love.graphics.newCanvas(UW, UH)
  uiCanvas:setFilter("nearest", "nearest")
  if love.filesystem.getInfo("assets/home_bg.png") then
    homeBgImg = love.graphics.newImage("assets/home_bg.png")
    homeBgImg:setFilter("nearest", "nearest")
  end
  math.randomseed(os.time())
  Audio.init()
  local savedW, savedV, savedS = M.Env.load()
  for i, k in ipairs(M.Env.WEATHER_KEYS) do if k == savedW then comp.weatherIdx = i end end
  for i, k in ipairs(M.Env.VENUE_KEYS) do if k == savedV then comp.venueIdx = i end end
  for i, k in ipairs(M.Env.STADIUM_KEYS) do if k == savedS then comp.stadiumIdx = i end end
  for _, a in ipairs(args or {}) do
    if a == "--dev" then DevLab.init(fonts); state = "devlab"; return end
  end
  for i, t in ipairs(Teams) do
    queue("prev" .. t.id, playerCfg(t, t.home, 5, "#9bff3b"), { "idle" }, function(a) previews[i] = a end)
  end
  afterJobs = function() state = "title" end
end

function love.resize()
  syncMobileCanvas()
  Touch.reset()
end

function love.focus(focused)
  if not focused then Touch.reset() end
end

local function toggleDevLab()
  if state == "devlab" then
    state = prevState or "title"
  else
    prevState = (state == "boot" or state == "loading") and "title" or state
    DevLab.init(fonts)
    state = "devlab"
  end
end

local function devKey(k)
  if k == "f10" then toggleDevLab(); return true end
  if k == "f11" then Touch.enabled = not Touch.enabled; return true end
  if k == "f12" and state ~= "match" then
    if state == "touch_preview" then
      TouchPreview.exit(); state = prevState or "title"
    else
      prevState = (state == "boot" or state == "loading") and "title" or state
      TouchPreview.enter(); state = "touch_preview"
    end
    return true
  end
  if k == "f1" then dev.on = not dev.on; return true end
  if not dev.on or state ~= "match" then return false end
  if k == "f2" then dev.slow = not dev.slow
  elseif k == "f3" and match.phase == "play" then match:scored(1)
  elseif k == "f4" and match.phase == "play" then match:scored(2)
  elseif k == "f5" then match.clock = math.max(match.clock, match.limit - 3)
  elseif k == "f6" then match.devFreezeAI = not match.devFreezeAI
  elseif k == "f7" then match.devDebug = not match.devDebug
  elseif k == "f8" then Render.build(match, (match.themeIndex % #Stadium.themes) + 1)
  elseif k == "f9" then local b = match.ball; b.owner, b.x, b.y, b.vx, b.vy, b.z = nil, Match.W/2, Match.H/2, 0, 0, 0
  else return false end
  return true
end

function love.keypressed(k)
  if devKey(k) then return end
  if state == "devlab" then
    if k == "escape" then toggleDevLab() else DevLab.keypressed(k) end
    return
  end
  if state == "touch_preview" then
    if TouchPreview.keypressed(k) == "exit" then state = prevState or "title" end
    return
  end
  if state == "mgmt" then
    if k == "escape" then state = prevState or "bracket"
    else Hud.mgmtKey(k, user, (prevState == "match") and match or nil) end
    return
  end
  if state == "subs" then
    if k == "escape" then state = "match"; paused = true; Touch.reset(); return end
    if k == "left" or k == "right" or k == "tab" then
      subFocus = (subFocus == 1) and 2 or 1
    elseif k == "up" or k == "down" then
      local dir = (k == "down") and 1 or -1
      if subFocus == 1 then subCursor = (subCursor - 1 + dir) % Match.TEAM_SIZE + 1
      else
        local n = #match.bench[1]
        if n > 0 then subBenchIndex = (subBenchIndex - 1 + dir) % n + 1 end
      end
    elseif k == "return" or k == "kpenter" or k == "c" then
      if not match:substitutionWindow() then subMessage = "SUBSTITUTIONS REQUIRE A STOPPAGE"
      elseif subStep == 1 then
        local outgoing = (subFocus == 1) and match:get(1, subCursor) or nil
        if outgoing and not outgoing.dismissed then
          subOutSlot, subStep, subFocus = subCursor, 2, 2
          subMessage = "CHOOSE A BENCH PLAYER, THEN CONFIRM"
        else subMessage = "PICK AN AVAILABLE STARTER" end
      elseif subStep == 2 then
        if subFocus == 2 and match.bench[1][subBenchIndex] then
          subStep = 3; subMessage = "PRESS C OR ENTER TO CONFIRM"
        else subMessage = "PICK A BENCH PLAYER" end
      else
        local ok, result = match:makeSubstitution(1, subOutSlot, subBenchIndex)
        subMessage = ok and (result.name:upper() .. " ON  -  " .. match.substitutionsUsed[1] .. "/3 USED") or result
        if ok then
          Audio.play("substitution", 0.75)
          subOutSlot, subStep, subFocus = nil, 1, 1; subCursor = 2; subBenchIndex = math.min(subBenchIndex, #match.bench[1])
        end
      end
    end
    return
  end
  if state == "kickoff_result" then
    if k == "escape" then state = "title"; kickoffMode = false
    elseif k == "return" or k == "kpenter" or k == "space" or k == "r" then
      if kickoffUser and kickoffOpponent then openPowerPicker({ a = kickoffUser, b = kickoffOpponent }, true) end
    end
    return
  end
  if state == "powerpicker" then
    if k == "escape" then
      local fromKickoff = pendingPowerMatch and pendingPowerMatch.kickoff
      local fromLeague = pendingPowerMatch and pendingPowerMatch.league
      pendingPowerMatch = nil; state = fromLeague and "league" or (fromKickoff and "kickoff" or "prematch")
    elseif k == "left" or k == "up" then powerPickIdx = (powerPickIdx - 2) % #POWER_ABILITIES + 1
    elseif k == "right" or k == "down" then powerPickIdx = powerPickIdx % #POWER_ABILITIES + 1
    elseif k == "return" or k == "kpenter" or k == "space" then confirmPowerPicker() end
    return
  end
  if state == "kitselect" then
    if k == "escape" then kitContext = nil; state = "powerpicker"
    elseif k == "up" then kitRow = (kitRow - 2) % 4 + 1
    elseif k == "down" then kitRow = kitRow % 4 + 1
    elseif k == "left" then changeKitChoice(-1)
    elseif k == "right" then changeKitChoice(1)
    elseif k == "return" or k == "kpenter" or k == "space" then confirmKitSelection() end
    return
  end
  if state == "envselect" then
    if k == "escape" then comp.pendingEnv = nil; state = "kitselect"
    elseif k == "r" or k == "x" then
      local roll = M.Env.randomCombo(comp.lastEnvRoll)
      comp.lastEnvRoll = roll
      comp.weatherIdx, comp.venueIdx, comp.stadiumIdx = roll.wIdx, roll.vIdx, roll.sIdx
    elseif k == "up" then comp.envSection = (comp.envSection - 2) % 3 + 1
    elseif k == "down" or k == "tab" then comp.envSection = comp.envSection % 3 + 1
    elseif k == "left" or k == "right" then
      local dir = (k == "right") and 1 or -1
      if comp.envSection == 1 then
        comp.stadiumIdx = (comp.stadiumIdx - 1 + dir) % #M.Env.STADIUM_KEYS + 1
      elseif comp.envSection == 2 then
        comp.weatherIdx = (comp.weatherIdx - 1 + dir) % #M.Env.WEATHER_KEYS + 1
      else
        comp.venueIdx = (comp.venueIdx - 1 + dir) % #M.Env.VENUE_KEYS + 1
      end
    elseif k == "return" or k == "kpenter" or k == "space" then
      local pe = comp.pendingEnv
      if pe then
        M.Env.save(M.Env.WEATHER_KEYS[comp.weatherIdx], M.Env.VENUE_KEYS[comp.venueIdx], M.Env.STADIUM_KEYS[comp.stadiumIdx])
        if pe.req.league then
          comp.pendingStyle = pe
          comp.playStyleSel = (comp.league and comp.league.playMode == "manager") and 2 or 1
          state = "playstyle"
        else
          comp.pendingEnv, pendingPowerMatch, kitContext = nil, nil, nil
          prepareMatch(pe.req.match, pe.req.kickoff, pe.ability, pe.kits, false, pe.req.wc)
        end
      end
    end
    return
  end
  if state == "playstyle" then
    if k == "escape" then comp.pendingStyle = nil; state = "envselect"
    elseif k == "left" or k == "right" or k == "up" or k == "down" then
      comp.playStyleSel = (comp.playStyleSel == 1) and 2 or 1
    elseif k == "return" or k == "kpenter" or k == "space" then
      local ps = comp.pendingStyle
      if ps then
        if comp.league then
          comp.league.playMode = (comp.playStyleSel == 2) and "manager" or "player"
          comp.league:save()
        end
        comp.pendingStyle, pendingPowerMatch, kitContext = nil, nil, nil
        prepareMatch(ps.req.match, false, ps.ability, ps.kits, true)
      end
    end
    return
  end
  if state == "settings" then
    if k == "escape" then state = "title"
    elseif k == "up" then settingsSel = (settingsSel - 2) % 9 + 1
    elseif k == "down" then settingsSel = settingsSel % 9 + 1
    elseif k == "left" or k == "right" then
      local dir = (k == "right") and 0.1 or -0.1
      local key = ({ "master", "music", "crowd", "ball", "referee", "players", "commentary" })[settingsSel]
      if key then Audio.adjust(key, dir)
      elseif settingsSel == 8 then
        local vk = M.Commentary.VOICE_KEYS
        local cur = 1
        for i, v in ipairs(vk) do if v == Audio.commentaryVoice then cur = i end end
        Audio.set("commentaryVoice", vk[((cur - 1 + (k == "right" and 1 or -1)) % #vk) + 1])
      else
        Audio.set("commentaryEnabled", not Audio.commentaryEnabled)
      end
    elseif k == "l" then
      local lk = M.Commentary.LANG_KEYS
      local cur = 1
      for i, v in ipairs(lk) do if v == Audio.commentaryLang then cur = i end end
      Audio.set("commentaryLang", lk[(cur % #lk) + 1])
    elseif k == "m" then Audio.set("muted", not Audio.muted) end
    return
  end
  if k == "escape" then
    if state == "match" then
      if paused then paused = false else paused = true; pauseSel = 1 end
    elseif state == "prematch" then state = "bracket"
    elseif state == "training_lessons" then state = "training_menu"
    elseif state == "training_play" then Touch.highlightBtn = nil; Touch.reset(); state = "training_menu"
    elseif state == "training_menu" or state == "training_done" then Touch.highlightBtn = nil; state = "title"
    elseif state == "title" then love.event.quit()
    else state = "title" end
    return
  end
  local go = (k == "return" or k == "kpenter" or k == "space")
  if state == "title" and (k == "up" or k == "down") then titleSel = (titleSel - 1 + (k == "down" and 1 or 4)) % 5 + 1
  elseif state == "title" and go then
    if titleSel == 1 then comp.wcSel = 1; state = "worldcup_setup"
    elseif titleSel == 2 then comp.leagueSetupSel = 1; state = "league_setup"
    elseif titleSel == 3 then kickoffStage, comp.contIdx, comp.nationSel = "team", 1, 1; state = "kickoff"
    elseif titleSel == 4 then state = "training_menu"
    else settingsSel = 1; state = "settings" end
  elseif state == "worldcup_setup" then
    local allN = M.Nations.all()
    local hasSave = M.WC.hasSave()
    local maxRow = hasSave and 6 or 5
    if k == "up" then comp.wcSel = (comp.wcSel - 2) % maxRow + 1
    elseif k == "down" then comp.wcSel = comp.wcSel % maxRow + 1
    elseif k == "left" or k == "right" then
      local dir = (k == "right") and 1 or -1
      local wcCfg = comp.wcCfg
      if comp.wcSel == 1 then wcCfg.size = (wcCfg.size == 32) and 48 or 32
      elseif comp.wcSel == 2 then wcCfg.nationIdx = (wcCfg.nationIdx - 1 + dir) % #allN + 1
      elseif comp.wcSel == 3 then wcCfg.halfIdx = (wcCfg.halfIdx - 1 + dir) % #Match.HALF_OPTIONS + 1
      elseif comp.wcSel == 4 then wcCfg.diffIdx = (wcCfg.diffIdx - 1 + dir) % #Match.DIFF_KEYS + 1 end
    elseif k == "r" or k == "x" then
      comp.wcCfg.nationIdx = math.random(#allN)
    elseif go then
      if hasSave and comp.wcSel == 6 then
        local loaded = M.WC.load(allN)
        if loaded then
          comp.wc = loaded; user = loaded:userTeam()
          comp.wcTab = (loaded.stage == "over") and 5 or ((loaded.stage == "knockout") and 2 or 1)
          comp.wcGroupView = loaded:userGroupIdx()
          state = "worldcup"
        end
      else
        local wcCfg = comp.wcCfg
        user = allN[wcCfg.nationIdx] or allN[1]
        diffIdx = wcCfg.diffIdx
        comp.wc = M.WC.new(allN, user, {
          size = wcCfg.size,
          halfSecs = Match.HALF_OPTIONS[wcCfg.halfIdx].secs,
          difficulty = Match.DIFF_KEYS[wcCfg.diffIdx],
        })
        comp.wc:save()
        comp.wcTab, comp.wcGroupView = 1, comp.wc:userGroupIdx()
        state = "worldcup"
      end
    end
  elseif state == "worldcup" and comp.wc then
    local wc = comp.wc
    local maxTab = (wc.stage == "over") and 5 or 4
    if k == "tab" then comp.wcTab = comp.wcTab % maxTab + 1
    elseif k == "1" then comp.wcTab = 1
    elseif k == "2" then comp.wcTab = 2
    elseif k == "3" then comp.wcTab = 3
    elseif k == "4" then comp.wcTab = 4
    elseif k == "5" and wc.stage == "over" then comp.wcTab = 5
    elseif k == "left" then
      if comp.wcTab == 1 then comp.wcGroupView = (comp.wcGroupView - 2) % #wc.groups + 1
      else comp.wcTab = (comp.wcTab - 2) % maxTab + 1 end
    elseif k == "right" then
      if comp.wcTab == 1 then comp.wcGroupView = comp.wcGroupView % #wc.groups + 1
      else comp.wcTab = comp.wcTab % maxTab + 1 end
    elseif go then
      if wc.stage == "over" then
        comp.wcSel = 1; state = "worldcup_setup"
      else
        local fx = wc:userMatch()
        if fx then
          user = wc:userTeam()
          fx.a, fx.b = wc.byId[fx.homeId], wc.byId[fx.awayId]
          themeIdx = Stadium.themeFor(fx.a)
          openPowerPicker(fx, false, false, true)
        else
          wc:simAndAdvance()
          wc:save()
          if wc.stage == "over" then comp.wcTab = 5
          elseif wc.stage == "knockout" then comp.wcTab = 2 end
        end
      end
    end
  elseif state == "worldcup_setup" then
    local hasSave = M.WC.hasSave()
    local rowH = hasSave and 22 or 24
    local row = math.floor((uy - 46) / (rowH + 4)) + 1
    local maxRow = hasSave and 6 or 5
    if row >= 1 and row <= maxRow then
      comp.wcSel = row
      if row >= 5 then love.keypressed("return")
      elseif ux > UW * 0.55 then love.keypressed("right")
      else love.keypressed("left") end
    elseif uy > UH - 20 then state = "title" end
  elseif state == "worldcup" and comp.wc then
    if uy >= 22 and uy <= 38 then
      local n = (comp.wc.stage == "over") and 5 or 4
      comp.wcTab = math.max(1, math.min(n, math.floor((ux - 8) / ((UW - 16) / n)) + 1))
    elseif comp.wcTab == 1 and uy >= 40 and uy <= 58 then
      if ux < UW / 2 then love.keypressed("left") else love.keypressed("right") end
    else
      love.keypressed("return")
    end
  elseif state == "tourney_setup" then
    local hasSave = Bracket.hasSave()
    local maxRow = hasSave and 8 or 7
    if k == "up" then comp.tourneySel = (comp.tourneySel - 2) % maxRow + 1
    elseif k == "down" then comp.tourneySel = comp.tourneySel % maxRow + 1
    elseif k == "left" or k == "right" then
      local dir = (k == "right") and 1 or -1
      local tc = comp.tourneyCfg
      if comp.tourneySel == 1 then tc.nameIdx = (tc.nameIdx - 1 + dir) % #Bracket.PRESET_NAMES + 1
      elseif comp.tourneySel == 2 then tc.teamCount = (tc.teamCount == 8) and 4 or 8
      elseif comp.tourneySel == 3 then tc.halfIdx = (tc.halfIdx - 1 + dir) % #Match.HALF_OPTIONS + 1
      elseif comp.tourneySel == 4 then tc.extraTime = not tc.extraTime
      elseif comp.tourneySel == 5 then tc.diffIdx = (tc.diffIdx - 1 + dir) % #Match.DIFF_KEYS + 1
      elseif comp.tourneySel == 6 then tc.teamIdx = (tc.teamIdx - 1 + dir) % #Teams + 1 end
    elseif k == "r" or k == "x" then
      comp.tourneyCfg.teamIdx = math.random(#Teams)
    elseif go then
      if hasSave and comp.tourneySel == 8 then
        local loaded = Bracket.load(Teams)
        if loaded then
          bracket = loaded; user = loaded.user
          for i, dk in ipairs(Match.DIFF_KEYS) do if dk == loaded.difficulty then diffIdx = i; break end end
          state = "bracket"
        end
      elseif comp.tourneySel == 7 or comp.tourneySel <= 6 then
        local tc = comp.tourneyCfg
        user = Teams[tc.teamIdx]
        diffIdx = tc.diffIdx
        bracket = Bracket.new(Teams, user, {
          name = Bracket.PRESET_NAMES[tc.nameIdx],
          teamCount = tc.teamCount,
          halfSecs = Match.HALF_OPTIONS[tc.halfIdx].secs,
          extraTime = tc.extraTime,
          difficulty = Match.DIFF_KEYS[tc.diffIdx],
        })
        bracket:save()
        state = "bracket"
      end
    end
  elseif state == "league_setup" then
    local hasSave = M.League.hasSave()
    local maxRow = hasSave and 7 or 6
    local lc = comp.leagueCfg
    local pool = (lc.useNations ~= false) and M.Nations.all() or Teams
    if k == "up" then comp.leagueSetupSel = (comp.leagueSetupSel - 2) % maxRow + 1
    elseif k == "down" then comp.leagueSetupSel = comp.leagueSetupSel % maxRow + 1
    elseif k == "left" or k == "right" then
      local dir = (k == "right") and 1 or -1
      if comp.leagueSetupSel == 1 then
        local modes = { {true, 8}, {true, 16}, {true, 20}, {false, 8} }
        local ci = 1
        for i, m in ipairs(modes) do if m[1] == (lc.useNations ~= false) and m[2] == (lc.size or 8) then ci = i; break end end
        local nxt = modes[(ci - 1 + dir) % #modes + 1]
        lc.useNations, lc.size, lc.teamIdx = nxt[1], nxt[2], 1
      elseif comp.leagueSetupSel == 2 then lc.playMode = (lc.playMode == "manager") and "player" or "manager"
      elseif comp.leagueSetupSel == 3 then lc.teamIdx = (lc.teamIdx - 1 + dir) % #pool + 1
      elseif comp.leagueSetupSel == 4 then lc.halfIdx = (lc.halfIdx - 1 + dir) % #Match.HALF_OPTIONS + 1
      elseif comp.leagueSetupSel == 5 then lc.diffIdx = (lc.diffIdx - 1 + dir) % #Match.DIFF_KEYS + 1 end
    elseif k == "r" or k == "x" then
      lc.teamIdx = math.random(#pool)
    elseif go then
      if hasSave and comp.leagueSetupSel == 7 then
        local loaded = M.League.load(allSelectableTeams())
        if loaded then
          comp.league = loaded; user = loaded:userTeam()
          comp.leagueTab = loaded.completed and 5 or 1
          comp.leagueWeekView = loaded.week
          for i, dk in ipairs(Match.DIFF_KEYS) do if dk == loaded.difficulty then diffIdx = i; break end end
          state = "league"
        end
      else
        user = pool[((lc.teamIdx - 1) % #pool) + 1] or pool[1]
        diffIdx = lc.diffIdx
        comp.league = M.League.new(pool, user, {
          size = (lc.useNations ~= false) and (lc.size or 8) or 8,
          halfSecs = Match.HALF_OPTIONS[lc.halfIdx].secs,
          difficulty = Match.DIFF_KEYS[lc.diffIdx],
          playMode = lc.playMode,
        })
        comp.league:save()
        comp.leagueTab, comp.leagueWeekView = 1, 1
        state = "league"
      end
    end
  elseif state == "league" and comp.league then
    local lg = comp.league
    local maxTab = lg.completed and 5 or 4
    if k == "tab" then comp.leagueTab = comp.leagueTab % maxTab + 1
    elseif k == "1" then comp.leagueTab = 1
    elseif k == "2" then comp.leagueTab = 2
    elseif k == "3" then comp.leagueTab = 3
    elseif k == "4" then comp.leagueTab = 4
    elseif k == "5" and lg.completed then comp.leagueTab = 5
    elseif k == "left" then
      if comp.leagueTab == 2 then comp.leagueWeekView = (comp.leagueWeekView - 2) % #lg.weeks + 1
      else comp.leagueTab = (comp.leagueTab - 2) % maxTab + 1 end
    elseif k == "right" then
      if comp.leagueTab == 2 then comp.leagueWeekView = comp.leagueWeekView % #lg.weeks + 1
      else comp.leagueTab = comp.leagueTab % maxTab + 1 end
    elseif go then
      if lg.completed then
        comp.leagueSetupSel = 1; state = "league_setup"
      else
        local fx = lg:userFixture()
        if fx then
          user = lg:userTeam()
          local homeT, awayT = lg.byId[fx.homeId], lg.byId[fx.awayId]
          fx.a, fx.b = homeT, awayT
          themeIdx = Stadium.themeFor(homeT)
          openPowerPicker(fx, false, true)
        end
      end
    end
  elseif state == "select" then
    if k == "left" then sel = (sel - 2) % #Teams + 1
    elseif k == "right" then sel = sel % #Teams + 1
    elseif k == "up" then sel = (sel - 5) % #Teams + 1
    elseif k == "down" then sel = (sel + 3) % #Teams + 1
    elseif k == "d" then diffIdx = diffIdx % #Match.DIFF_KEYS + 1
    elseif k == "r" or k == "x" then sel = math.random(#Teams)
    elseif go then user = Teams[sel]; bracket = Bracket.new(Teams, user); state = "bracket" end
  elseif state == "kickoff" then
    local pool = currentKickoffPool()
    if k == "tab" then comp.contIdx = comp.contIdx % #M.WorldUI.CONT_TABS + 1; comp.nationSel = 1
    elseif k == "left" then comp.nationSel = (comp.nationSel - 2) % #pool + 1
    elseif k == "right" then comp.nationSel = comp.nationSel % #pool + 1
    elseif k == "up" then comp.nationSel = (comp.nationSel - 5) % #pool + 1
    elseif k == "down" then comp.nationSel = (comp.nationSel + 3) % #pool + 1
    elseif k == "d" then diffIdx = diffIdx % #Match.DIFF_KEYS + 1
    elseif k == "r" then kickoffDrawIdx = kickoffDrawIdx % #Match.DRAW_RULE_KEYS + 1
    elseif k == "x" then
      comp.nationSel = math.random(#pool)
    elseif k == "h" then comp.kickoffHalfIdx = comp.kickoffHalfIdx % #Match.HALF_OPTIONS + 1
    elseif go then
      local picked = pool[comp.nationSel] or pool[1]
      if kickoffStage == "team" then
        kickoffUser, kickoffStage = picked, "opponent"
      else
        kickoffOpponent = (picked == kickoffUser) and cloneTeam(picked) or picked
        openPowerPicker({ a = kickoffUser, b = kickoffOpponent }, true)
      end
    end
  elseif state == "bracket" then
    if go then
      local m = bracket:userMatch()
      if m then
        preMatchDef = m
        local home = (m.b == user) and m.b or m.a
        themeIdx = Stadium.themeFor(home)
        preSel = 1
        state = "prematch"
      end
    elseif k == "d" then
      diffIdx = diffIdx % #Match.DIFF_KEYS + 1
    elseif k == "t" or k == "m" then
      prevState = "bracket"; Hud.mgmtReset(); state = "mgmt"
    end
  elseif state == "prematch" then
    if k == "up" then preSel = (preSel - 2) % 5 + 1
    elseif k == "down" then preSel = preSel % 5 + 1
    elseif k == "left" or k == "right" then
      local dir = (k == "right") and 1 or -1
      if preSel == 3 then
        local fks = Match.FORMATION_KEYS; local fi = 1
        for i, fk in ipairs(fks) do if fk == (user.formation or "4-4-2") then fi = i; break end end
        user.formation = fks[(fi - 1 + dir) % #fks + 1]
      elseif preSel == 4 then
        themeIdx = (themeIdx - 1 + dir) % #Stadium.themes + 1
      elseif preSel == 5 then
        diffIdx = (diffIdx - 1 + dir) % #Match.DIFF_KEYS + 1
      end
    elseif go then
      if preSel == 1 and preMatchDef then openPowerPicker(preMatchDef, false)
      elseif preSel == 2 then prevState = "prematch"; Hud.mgmtReset(); state = "mgmt"
      elseif preSel == 3 then
        local fks = Match.FORMATION_KEYS; local fi = 1
        for i, fk in ipairs(fks) do if fk == (user.formation or "4-4-2") then fi = i; break end end
        user.formation = fks[fi % #fks + 1]
      elseif preSel == 4 then themeIdx = themeIdx % #Stadium.themes + 1
      elseif preSel == 5 then diffIdx = diffIdx % #Match.DIFF_KEYS + 1 end
    end
  elseif state == "match" then
    if match and match.phase == "intro" then
      if go or k == "escape" then match:skipIntro(); M.Commentary.skipCurrent() end
      return
    end
    if replay.active then
      if go or k == "escape" then
        replay:skip()
        if match and match.notifyOutOfPlayReplayEnd then match:notifyOutOfPlayReplayEnd() end
      end
      return
    end
    if k == "p" then paused = not paused; Touch.reset(); if paused then pauseSel = 1 end; return end
    if paused then
      if k == "up" then pauseSel = (pauseSel - 2) % 8 + 1
      elseif k == "down" then pauseSel = pauseSel % 8 + 1
      elseif k == "left" or k == "right" then
        local dir = (k == "right") and 1 or -1
        if pauseSel == 4 then
          local fks = Match.FORMATION_KEYS; local fi = 1
          for i, fk in ipairs(fks) do if fk == (user.formation or "4-4-2") then fi = i; break end end
          match:applyFormation(1, fks[(fi - 1 + dir) % #fks + 1])
        elseif pauseSel == 5 then
          local tks = Match.TACTIC_KEYS; local ti = 1
          for i, tk in ipairs(tks) do if tk == user.tactic then ti = i; break end end
          user.tactic = tks[(ti - 1 + dir) % #tks + 1]
        elseif pauseSel == 6 then
          diffIdx = (diffIdx - 1 + dir) % #Match.DIFF_KEYS + 1
          match.difficulty = Match.DIFF_KEYS[diffIdx]
        end
      elseif go then
        if pauseSel == 1 then paused = false
        elseif pauseSel == 2 then prevState = "match"; Hud.mgmtReset(); state = "mgmt"
        elseif pauseSel == 3 then
          if replay:start(120) then paused = false end
        elseif pauseSel == 4 then
          local fks = Match.FORMATION_KEYS; local fi = 1
          for i, fk in ipairs(fks) do if fk == (user.formation or "4-4-2") then fi = i; break end end
          match:applyFormation(1, fks[fi % #fks + 1])
        elseif pauseSel == 5 then
          local tks = Match.TACTIC_KEYS; local ti = 1
          for i, tk in ipairs(tks) do if tk == user.tactic then ti = i; break end end
          user.tactic = tks[ti % #tks + 1]
        elseif pauseSel == 6 then
          diffIdx = diffIdx % #Match.DIFF_KEYS + 1
          match.difficulty = Match.DIFF_KEYS[diffIdx]
        elseif pauseSel == 7 then paused = false; state = comp.wcMode and "worldcup" or (comp.leagueMode and "league" or (kickoffMode and "title" or "bracket"))
        elseif pauseSel == 8 then
          subFocus, subCursor, subOutSlot, subBenchIndex, subStep = 1, 2, nil, 1, 1
          subMessage = match:substitutionWindow() and "SELECT A STARTER TO REPLACE" or "AVAILABLE AT A STOPPAGE"
          state = "subs"
        end
      end
      return
    end
    if comp.managerMode and not matchResult then
      if k == "left" or k == "right" then
        local spds = { 1, 2, 4 }
        local idx = (comp.simSpeed == 1 and 1) or (comp.simSpeed == 2 and 2 or 3)
        idx = (idx - 1 + (k == "right" and 1 or 2)) % 3 + 1
        comp.simSpeed = spds[idx]
      elseif k == "1" then comp.simSpeed = 1
      elseif k == "2" then comp.simSpeed = 2
      elseif k == "3" then comp.simSpeed = 4
      elseif k == "k" then skipManagerMatch() end
      return
    end
    if k == "s" then ev.passPressed = true end
    if k == "d" then ev.lob = true end
    if k == "a" then ev.shootPressed = true end
    if k == "q" or k == "c" then ev.switch = true end
    if k == "space" and not matchResult then ev.power = true end
    if k == "f" and not matchResult then ev.ability = true end
    if go and matchResult then
      if (matchResult.celeT or 0) < 2.2 then
        -- First tap/Enter during on-pitch post-match celebration skips straight to the result card!
        matchResult.celeT = 2.5
        return
      end
      M.Commentary.skipCurrent()
    end
    if go and matchResult and comp.wcMode then
      if comp.wc and comp.wc:simPending() then
        -- Finish any remaining background AI fixtures cleanly before leaving match screen
        while comp.wc:stepSimQueue(2) do end
      end
      if comp.wc and comp.wc.stage == "over" then
        comp.wcTab = 5
        local cTeam = comp.wc.championId and comp.wc.byId[comp.wc.championId] or nil
        if cTeam then
          champion = cTeam
          comp.trophyStyle = "worldcup"
          comp.trophyTitle = "WORLD CUP CHAMPIONS!"
          comp.trophySub = "INTERNATIONAL WORLD CUP WINNERS"
          comp.trophyNext = "worldcup"
          state = "champion"
          return
        end
      elseif comp.wc and comp.wc.stage == "knockout" then
        comp.wcTab = 2
      end
      state = "worldcup"
    elseif go and matchResult and comp.leagueMode then
      comp.leagueWeekView = comp.league and comp.league.week or 1
      if comp.league and comp.league.completed then
        comp.leagueTab = 5
        local st = comp.league:standings()
        if st and st[1] and st[1].team then
          champion = st[1].team
          comp.trophyStyle = "league"
          comp.trophyTitle = "LEAGUE CHAMPIONS!"
          comp.trophySub = (comp.league.name or "WORLD LEAGUE"):upper() .. " WINNERS"
          comp.trophyNext = "league"
          state = "champion"
          return
        end
      end
      state = "league"
    elseif go and matchResult and kickoffMode then
      state = "kickoff_result"
    elseif go and matchResult then
      bracket:simOthers()
      if not bracket:userAlive() then bracket:save(); state = "out"
      else
        local champ = bracket:advance()
        bracket:save()
        if champ then
          champion = champ
          comp.trophyStyle = "cup"
          comp.trophyTitle = "CUP CHAMPIONS!"
          comp.trophySub = (bracket.name or "PIXEL CUP"):upper() .. " WINNERS"
          comp.trophyNext = "title"
          state = "champion"
        else
          state = "bracket"
        end
      end
    end
  elseif state == "training_play" and comp.training then
    local sess = comp.training
    if k == "r" then M.Training.resetPositions(sess.match, sess); return end
    if k == "b" and sess.mode == "freeroam" then M.Training.resetBall(sess.match); return end
    if k == "tab" and sess.mode == "freeroam" then M.Training.cycleScenario(sess, 1); return end
    if go and sess.mode == "tutorial" and sess.lessonSuccess then
      if M.Training.advanceAfterSuccess(sess) then Touch.highlightBtn = nil; state = "training_done" end
      return
    end
    if k == "s" then ev.passPressed = true end
    if k == "d" then ev.lob = true end
    if k == "a" then ev.shootPressed = true end
    if k == "q" or k == "c" then ev.switch = true end
  elseif state == "champion" and go then
    state = comp.trophyNext or "title"
    comp.trophyNext = nil
  elseif state == "out" and go then state = "title"
  end
end

function love.keyreleased(k)
  if state == "devlab" and DevLab.keyreleased then DevLab.keyreleased(k); return end
  if (state == "match" or state == "training_play") and k == "a" then ev.shootUp = true end
  if (state == "match" or state == "training_play") and k == "s" then ev.passUp = true end
  if (state == "match" or state == "training_play") and k == "x" then ev.throughUp = true end
end

function love.focus(f)
  if not f then Touch.reset() end
end

-- Responsive aspect-preserving canvas rect: full edge-to-edge on mobile, exact integer scale on desktop
local function canvasRect(cw, ch)
  local sw, sh = love.graphics.getDimensions()
  if Touch.enabled then
    local s = math.min(sw / cw, sh / ch)
    return math.floor((sw - cw * s) / 2), math.floor((sh - ch * s) / 2), s
  else
    local s = math.max(1, math.floor(math.min(sw / cw, sh / ch)))
    return math.floor((sw - cw * s) / 2), math.floor((sh - ch * s) / 2), s
  end
end

local function handleMenuTap(x, y)
  local ox, oy, s = canvasRect(UW, UH)
  local ux, uy = (x - ox) / s, (y - oy) / s
  if state == "title" then
    -- Deliberate hidden developer entry: 5 taps on top-right NEPALI TV badge within 3s opens Mobile Controls Preview
    if ux >= UW - 86 and uy <= 40 then
      if tick - devTapT > 3.0 then devTapCount = 0 end
      devTapT = tick
      devTapCount = devTapCount + 1
      if devTapCount >= 5 then
        devTapCount = 0
        prevState = "title"
        TouchPreview.enter()
        state = "touch_preview"
      end
      return
    end
  end
  -- Shared mobile-first button registry handles all explicit < BACK, CONFIRM >, steppers & cards first!
  if M.MenuUI.tap(ux, uy) then return end
  if state == "title" then
    if uy >= 114 and uy <= 137 then titleSel = 1; love.keypressed("return")
    elseif uy >= 139 and uy <= 162 then titleSel = 2; love.keypressed("return")
    elseif uy >= 164 and uy <= 187 then titleSel = 3; love.keypressed("return")
    elseif uy >= 189 and uy <= 214 then titleSel = 4; love.keypressed("return") end
  elseif state == "worldcup_setup" then
    local hasSave = M.WC.hasSave()
    local rowH = hasSave and 22 or 24
    local row = math.floor((uy - 46) / (rowH + 4)) + 1
    local maxRow = hasSave and 6 or 5
    if row >= 1 and row <= maxRow then
      comp.wcSel = row
      if row >= 5 then love.keypressed("return")
      elseif ux > UW * 0.55 then love.keypressed("right")
      else love.keypressed("left") end
    elseif uy > UH - 20 then state = "title" end
  elseif state == "worldcup" and comp.wc then
    if uy >= 22 and uy <= 38 then
      local n = (comp.wc.stage == "over") and 5 or 4
      comp.wcTab = math.max(1, math.min(n, math.floor((ux - 8) / ((UW - 16) / n)) + 1))
    elseif comp.wcTab == 1 and uy >= 40 and uy <= 58 then
      if ux < UW / 2 then love.keypressed("left") else love.keypressed("right") end
    else
      love.keypressed("return")
    end
  elseif state == "tourney_setup" then
    local hasSave = Bracket.hasSave()
    local rowH = hasSave and 20 or 22
    local row = math.floor((uy - 34) / (rowH + 2)) + 1
    local maxRow = hasSave and 8 or 7
    if row >= 1 and row <= maxRow then
      comp.tourneySel = row
      if row >= 7 then love.keypressed("return")
      elseif ux > UW * 0.55 then love.keypressed("right")
      else love.keypressed("left") end
    elseif uy > UH - 20 then state = "title" end
  elseif state == "league_setup" then
    local hasSave = M.League.hasSave()
    local rowH = hasSave and 18 or 20
    local row = math.floor((uy - 38) / (rowH + 3)) + 1
    local maxRow = hasSave and 7 or 6
    if row >= 1 and row <= maxRow then
      comp.leagueSetupSel = row
      if row >= 6 then love.keypressed("return")
      elseif ux > UW * 0.55 then love.keypressed("right")
      else love.keypressed("left") end
    elseif uy > UH - 20 then state = "title" end
  elseif state == "league" and comp.league then
    if uy >= 22 and uy <= 41 then
      local n = comp.league.completed and 5 or 4
      local idx = math.max(1, math.min(n, math.floor((ux - 8) / ((UW - 16) / n)) + 1))
      comp.leagueTab = idx
    elseif comp.leagueTab == 2 and uy >= 42 and uy <= 60 then
      if ux < UW / 2 then love.keypressed("left") else love.keypressed("right") end
    elseif uy > UH - 24 then
      love.keypressed("return")
    else
      love.keypressed("return")
    end
  elseif state == "settings" then
    local row = math.floor((uy - 42) / 26) + 1
    if row >= 1 and row <= 5 then
      settingsSel = row
      Audio.adjust(({ "master", "music", "crowd", "ball", "referee" })[row], 0.1)
    elseif row == 6 then settingsSel = 6; Audio.adjust("sfx", 0.1)
    elseif row == 7 then settingsSel = 7; Audio.set("muted", not Audio.muted)
    elseif uy > 214 then state = "title" end
  elseif state == "kitselect" then
    local row = math.floor((uy - 43) / 34) + 1
    if row >= 1 and row <= 4 then
      kitRow = row
      if ux > 300 then changeKitChoice(1) end
    elseif uy > 220 then love.keypressed("return") end
  elseif state == "envselect" then
    if uy >= 32 and uy <= 54 and ux <= 260 then
      comp.envSection = 1
      if ux > 134 then love.keypressed("right") else love.keypressed("left") end
    elseif uy >= 65 and uy <= 114 and ux <= 260 then
      comp.envSection = 2
      local row = (uy < 90) and 0 or 1
      local col = math.max(0, math.min(2, math.floor((ux - 12) / 82)))
      comp.weatherIdx = row * 3 + col + 1
    elseif uy >= 126 and uy <= 216 and ux <= 260 then
      comp.envSection = 3
      local row = (uy < 172) and 0 or 1
      local col = math.max(0, math.min(2, math.floor((ux - 12) / 82)))
      comp.venueIdx = row * 3 + col + 1
    elseif ux >= 264 or uy > UH - 22 then
      love.keypressed("return")
    end
  elseif state == "playstyle" then
    if uy >= 60 and uy <= 198 then
      local picked = (ux < UW / 2) and 1 or 2
      if comp.playStyleSel == picked then love.keypressed("return") else comp.playStyleSel = picked end
    elseif uy > UH - 26 then love.keypressed("return") end
  elseif state == "kickoff" then
    local pool = currentKickoffPool()
    if uy >= 24 and uy <= 40 then
      local nT = #M.WorldUI.CONT_TABS
      comp.contIdx = math.max(1, math.min(nT, math.floor((ux - 8) / ((UW - 16) / nT)) + 1))
      comp.nationSel = 1
    elseif uy >= 42 and uy <= 186 then
      local page = math.floor((comp.nationSel - 1) / 12)
      local col = math.max(0, math.min(3, math.floor((ux - 10) / 104)))
      local row = math.max(0, math.min(2, math.floor((uy - 43) / 47)))
      local idx = page * 12 + row * 4 + col + 1
      if pool[idx] then
        if comp.nationSel == idx then love.keypressed("return") else comp.nationSel = idx end
      end
    elseif uy > UH - 22 then love.keypressed("return") end
  elseif state == "select" then
    local cw, ch, gapX, gapY = 82, 54, 16, 18
    local gx0, gy0 = math.floor((UW - (4 * cw + 3 * gapX)) / 2), 62
    for i = 1, #Teams do
      local colI, rowI = (i - 1) % 4, math.floor((i - 1) / 4)
      local tx, ty = gx0 + colI * (cw + gapX), gy0 + rowI * (ch + gapY)
      if ux >= tx and ux <= tx + cw and uy >= ty and uy <= ty + ch then
        if sel == i then love.keypressed("return") else sel = i end
        return
      end
    end
    if uy > UH - 24 then love.keypressed("d") end
  elseif state == "bracket" then
    if uy > UH - 24 and ux > UW * 0.40 and ux < UW * 0.65 then love.keypressed("t")
    elseif uy > UH - 24 and ux >= UW * 0.65 then love.keypressed("d")
    else love.keypressed("return") end
  elseif state == "prematch" then
    for i = 1, 5 do
      local iy = 58 + (i - 1) * 29
      if ux >= 18 and ux <= 188 and uy >= iy and uy <= iy + 24 then
        preSel = i; love.keypressed("return"); return
      end
    end
  elseif state == "powerpicker" then
    for i = 1, #POWER_ABILITIES do
      local tx = 12 + (i - 1) * 136
      if ux >= tx and ux <= tx + 126 and uy >= 70 and uy <= 190 then powerPickIdx = i; return end
    end
    if uy > UH - 26 then confirmPowerPicker() end
  elseif state == "match" and match and match.phase == "intro" then
    match:skipIntro(); M.Commentary.skipCurrent()
  elseif state == "match" and replay.active then
    replay:skip()
  if match and match.notifyOutOfPlayReplayEnd then match:notifyOutOfPlayReplayEnd() end
  elseif state == "subs" then
    if ux < 238 and uy >= 38 and uy < 204 then
      subFocus, subCursor = 1, math.max(1, math.min(11, math.floor((uy - 38) / 15) + 1))
      if subStep == 1 then love.keypressed("return") end
    elseif ux >= 238 and uy >= 38 and uy < 190 then
      subFocus, subBenchIndex = 2, math.max(1, math.min(#match.bench[1], math.floor((uy - 38) / 29) + 1))
      if subStep == 2 then love.keypressed("return") end
    elseif uy >= 206 then love.keypressed("c") end
  elseif state == "match" and paused then
    for i = 1, 8 do
      local iy = 34 + (i - 1) * 22
      if ux >= 16 and ux <= 190 and uy >= iy and uy <= iy + 21 then
        pauseSel = i; love.keypressed("return"); return
      end
    end
  elseif state == "match" and comp.managerMode and not paused and not matchResult then
    if uy <= 32 and ux >= UW * 0.32 and ux <= UW * 0.68 then
      if ux < UW * 0.50 then love.keypressed("left") else love.keypressed("right") end
    end
  elseif state == "match" and matchResult then
    love.keypressed("return")
  elseif state == "mgmt" then
    if uy > UH - 22 then love.keypressed("escape")
    elseif uy < 60 and ux > UW * 0.45 then love.keypressed("f")
    else love.keypressed("right") end
  elseif state == "out" or state == "champion" then
    love.keypressed("return")
  elseif state == "kickoff_result" then
    love.keypressed("return")
  end
end

function love.touchpressed(id, x, y)
  if state == "devlab" and DevLab.touchpressed then DevLab.touchpressed(id, x, y); return end
  if state == "touch_preview" then
    if TouchPreview.touchpressed(id, x, y) == "exit" then state = prevState or "title" end
    return
  end
  if not Touch.enabled then return end
  if state == "training_play" and comp.training then
    local sw, sh = love.graphics.getDimensions()
    local ox, oy, s = canvasRect(VW, VH)
    if M.TrainingUI.handlePlayTap(x, y, sw, sh, Touch.mobile, ox, oy, s) then return end
    Touch.touchpressed(id, x, y)
  elseif state == "match" and not comp.managerMode and not paused and not matchResult and not replay.active and match and match.phase ~= "intro" then
    Touch.touchpressed(id, x, y)
  else
    handleMenuTap(x, y)
  end
end

function love.touchmoved(id, x, y)
  if state == "devlab" and DevLab.touchmoved then DevLab.touchmoved(id, x, y); return end
  if state == "touch_preview" then TouchPreview.touchmoved(id, x, y); return end
  if (state == "match" or state == "training_play") and not paused then Touch.touchmoved(id, x, y) end
end

function love.touchreleased(id)
  if state == "devlab" and DevLab.touchreleased then DevLab.touchreleased(id); return end
  if state == "touch_preview" then TouchPreview.touchreleased(id); return end
  Touch.touchreleased(id)
end

function love.mousepressed(x, y, btn)
  if state == "devlab" then DevLab.mousepressed(x, y, btn); return end
  if state == "touch_preview" and btn == 1 then
    if TouchPreview.touchpressed("mouse", x, y) == "exit" then state = prevState or "title" end
    return
  end
  if state == "training_play" and comp.training and btn == 1 then
    local sw, sh = love.graphics.getDimensions()
    local ox, oy, s = canvasRect(VW, VH)
    if M.TrainingUI.handlePlayTap(x, y, sw, sh, Touch.mobile, ox, oy, s) then return end
  end
  if Touch.enabled and not Touch.mobile and btn == 1 then
    if (state == "match" or state == "training_play") and not paused and not matchResult then Touch.touchpressed("mouse", x, y)
    else handleMenuTap(x, y) end
  elseif btn == 1 and (state == "training_menu" or state == "training_lessons" or state == "training_done") then
    handleMenuTap(x, y)
  end
end

function love.mousemoved(x, y)
  if state == "devlab" and DevLab.mousemoved then DevLab.mousemoved(x, y); return end
  if state == "touch_preview" and love.mouse.isDown(1) then TouchPreview.touchmoved("mouse", x, y); return end
  if Touch.enabled and not Touch.mobile and (state == "match" or state == "training_play") and not paused then Touch.touchmoved("mouse", x, y) end
end

function love.mousereleased(x, y, btn)
  if state == "devlab" then DevLab.mousereleased(x, y, btn); return end
  if state == "touch_preview" and btn == 1 then TouchPreview.touchreleased("mouse"); return end
  if Touch.enabled and not Touch.mobile and btn == 1 then Touch.touchreleased("mouse") end
end

local function down(...) for _, k in ipairs{ ... } do if love.keyboard.isDown(k) then return true end end end

function love.update(dt)
  dt = math.min(dt, 1/30)
  if dev.on and dev.slow then dt = dt * 0.3 end
  tick = tick + dt
  M.MenuUI.update(dt)
  Audio.update(dt, state, match, replay and replay.active or false)
  if state == "devlab" then DevLab.update(dt); return end
  if state == "touch_preview" then TouchPreview.update(dt); return end
  if state == "boot" or state == "loading" then runJobs(dt); return end
  if state == "training_play" and comp.training then
    local sess = comp.training
    local tm = sess.match
    local input = {
      mx = (down("right") and 1 or 0) - (down("left") and 1 or 0),
      my = (down("down") and 1 or 0) - (down("up") and 1 or 0),
      sprint = down("lshift", "rshift"),
      ctrl = down("lctrl", "rctrl"),
      pressDown = down("s"),
      passDown = down("s") or ev.passPressed,
      passPressed = ev.passPressed,
      passUp = ev.passUp,
      gkRush = down("x"),
      shootDown = down("a") or ev.shootPressed,
      shootPressed = ev.shootPressed,
      tacklePressed = false,
      throughDown = down("x"), throughUp = ev.throughUp,
      pass = ev.pass, lob = ev.lob, through = ev.through,
      shootUp = ev.shootUp, switch = ev.switch,
    }
    ev = {}
    local wantPause
    input, wantPause = Touch.consumeInput(input, tm)
    if wantPause then Touch.highlightBtn = nil; Touch.reset(); state = "training_menu"; return end
    local lesson = M.Training.currentLesson(sess)
    Touch.highlightBtn = (lesson and not sess.lessonSuccess) and lesson.highlightBtn or nil
    M.Training.update(sess, dt, input)
    Audio.drainMatch(tm, cam.x + VW / 2, cam.y + VH / 2)
    -- Smooth camera tracking ball + controlled player
    local fx = tm.ball.x * 0.68 + ((tm.ctrl and tm.ctrl.x) or tm.ball.x) * 0.32
    local fy = tm.ball.y * 0.68 + ((tm.ctrl and tm.ctrl.y) or tm.ball.y) * 0.32
    local tx = math.max(-96, math.min(Match.W + 96 - VW, fx - VW / 2))
    local ty = math.max(-84, math.min(Match.H + 84 - VH, fy - VH / 2))
    cam.x = cam.x + (tx - cam.x) * math.min(1, dt * 6.5)
    cam.y = cam.y + (ty - cam.y) * math.min(1, dt * 6.5)
    return
  end
  if state ~= "match" or paused then ev = {}; return end

  if replay.active then
    ev = {}
    cam.powerKick = nil
    cam.shakeT = 0
    cam.impact = 0
    replay:update(dt)
    if not replay.active and match and match.notifyOutOfPlayReplayEnd then
      match:notifyOutOfPlayReplayEnd()
    end
    local fx, fy, targetZoom = replay:cameraTarget(match)
    if fx and fy then
      cam.zoom = (cam.zoom or 1) + ((targetZoom or 1) - (cam.zoom or 1)) * math.min(1, dt * 5)
      local tx, ty = fx - VW/2, fy - VH/2
      cam.x = cam.x + (tx - cam.x) * math.min(1, dt * 6.5)
      cam.y = cam.y + (ty - cam.y) * math.min(1, dt * 6.5)
      cam.x = math.max(-96, math.min(Match.W + 96 - VW, cam.x))
      cam.y = math.max(-84, math.min(Match.H + 84 - VH, cam.y))
    end
    return
  end

  if comp.managerMode then
    ev = {}
    local steps = comp.simSpeed or 1
    for i = 1, steps do
      match:update(dt, {})
      if i == steps or match.phase == "goal" or match.phase == "over" then
        Audio.drainMatch(match, cam.x + VW / 2, cam.y + VH / 2)
    M.Commentary.observe(match, dt, Audio.muted and 0 or Audio.master)
      else
        match.audioEvents = {}
      end
      if match.phase == "over" then break end
    end
  else
    local input = {
      mx = (down("right") and 1 or 0) - (down("left") and 1 or 0),
      my = (down("down") and 1 or 0) - (down("up") and 1 or 0),
      sprint = down("lshift", "rshift"),
      ctrl = down("lctrl", "rctrl"),
      pressDown = down("s"),
      passDown = down("s") or ev.passPressed,
      passPressed = ev.passPressed,
      passUp = ev.passUp,
      gkRush = down("x"),
      shootDown = down("a") or ev.shootPressed,
      shootPressed = ev.shootPressed,
      tacklePressed = false,
      throughDown = down("x"), throughUp = ev.throughUp,
      pass = ev.pass, lob = ev.lob, through = ev.through,
      shootUp = ev.shootUp, switch = ev.switch, power = ev.power,
      ability = ev.ability,
    }
    ev = {}
    local wantPause
    input, wantPause = Touch.consumeInput(input, match)
    if wantPause then paused = not paused; Touch.reset(); pauseSel = 1; return end
    match:update(dt, input)
    Audio.drainMatch(match, cam.x + VW / 2, cam.y + VH / 2)
    M.Commentary.observe(match, dt, Audio.muted and 0 or Audio.master)
  end
  if match.phase == "play" and match:minute() >= 75 and not cam.lateTension then
    cam.lateTension = true
    Audio.play("tension", 0.48)
  end
  if match.powerKickAudio then
    local kind = match.powerKickAudio
    match.powerKickAudio = nil
    cam.shakeT = 0.28
    cam.shakePower = (kind == "spinner") and 2.1 or 2.8
    if kind == "spinner" then
      Audio.play("power_charge", 0.78, 1.32, match.ball.x, match.ball.y, cam.x + VW / 2, cam.y + VH / 2)
      Audio.play("shot", 0.90, 1.24, match.ball.x, match.ball.y, cam.x + VW / 2, cam.y + VH / 2)
    else
      Audio.play("power_charge", 0.88, 0.92, match.ball.x, match.ball.y, cam.x + VW / 2, cam.y + VH / 2)
      Audio.play("power_impact", 0.95, 0.80, match.ball.x, match.ball.y, cam.x + VW / 2, cam.y + VH / 2)
    end
  end
  if match.ball.hitFrame then Audio.play("post", 0.72) end
  if (match.goalSequence or 0) > (cam.goalSequence or 0) then
    cam.goalSequence = match.goalSequence
    local minute = match:minute()
    if minute > 70 then
      cam.shakeT = 0.42
      cam.shakePower = math.min(3.4, 1.8 + (minute - 70) * 0.075)
      cam.impact = 0.035 + math.min(0.025, (minute - 70) * 0.001)
    end
  end
  if match.ball.powerKickGoal and not cam.powerKick then
    cam.powerKick = { t = 0, postGoal = 0, impactPlayed = false }
  end
  if cam.powerKick then
    cam.powerKick.t = cam.powerKick.t + dt
    if match.phase == "goal" then cam.powerKick.postGoal = cam.powerKick.postGoal + dt end
    if not cam.powerKick.impactPlayed and cam.powerKick.t >= 0.20 then
      cam.powerKick.impactPlayed = true
      Audio.play("power_impact", 0.95)
    end
    if cam.powerKick.postGoal >= 1.0 or (not match.ball.powerKickGoal and match.phase ~= "goal") then
      cam.powerKick = nil
    end
  end
  cam.shakeT = math.max(0, (cam.shakeT or 0) - dt)
  cam.impact = math.max(0, (cam.impact or 0) - dt * 0.10)
  if match.phase ~= "intro" then replay:record(match, dt) end
  if match.phase == "over" and not matchResult then finishMatch() end
  if matchResult then
    matchResult.celeT = (matchResult.celeT or 0) + dt
    if comp.wcMode and comp.wc and comp.wc:simPending() then
      comp.wc:stepSimQueue(1)
    end
  end

  -- Smart broadcast camera:
  -- 1) Pre-Game Intro Show: aerial stadium sweep -> tunnel walkout -> Home/Away lineups
  -- 2) Goal Celebration: focus & follow the scorer all the way to the corner flag!
  -- 3) Live Play: ball + controlled player + look-ahead inside stadium bowl
  local fx, fy, lerpSpd = match.ball.x, match.ball.y, 4.5
  if match.phase == "intro" then
    local t = match.introT or 0
    if t < 4.0 then
      local k = t / 4.0
      fx = 240 + k * (Match.W - 480)
      fy = Match.H * 0.42 + math.sin(k * math.pi) * 90
      lerpSpd = 3.2
    elseif t < 8.5 then
      fx, fy, lerpSpd = Match.W / 2, 130, 3.8
    elseif t < 11.75 then
      fx, fy, lerpSpd = Match.W / 2 - 220, Match.H / 2 - 20, 4.2
    else
      fx, fy, lerpSpd = Match.W / 2 - 10, Match.H / 2 - 20, 4.2
    end
  elseif match.phase == "shootout" then
    fx, fy, lerpSpd = Match.W - 140, Match.H / 2, 5.5
  elseif match.phase == "setpiece" and match.setpiece and match.setpiece.stage and match.humans > 0 and match.setpiece.team == 1 then
    local sp = match.setpiece
    local ax, ay = sp.aimX or 1, sp.aimY or 0
    if sp.stage == "place" then
      local reach = 45 + (sp.lockedPower or 0.65) * 65
      fx, fy, lerpSpd = sp.x + ax * reach, sp.y + ay * reach, 5.5
    else
      -- Segment 1 (aim) & Segment 2a (power): showcase the ball clearly with a gentle lead in aim direction
      fx, fy, lerpSpd = sp.x + ax * 26, sp.y + ay * 20, 6.5
    end
  elseif match.phase == "out_of_play" and match.outOfPlay then
    local oop = match.outOfPlay
    local isMiss = (oop.cause == "close_miss" or oop.cause == "shot_wide" or oop.cause == "over_bar" or oop.cause == "post_out")
    if isMiss and oop.actor then
      if oop.timer < 0.85 then
        fx = oop.exitX * 0.65 + oop.actor.x * 0.35
        fy = oop.exitY * 0.65 + oop.actor.y * 0.35
        lerpSpd = 2.8
      else
        fx, fy, lerpSpd = oop.actor.x, oop.actor.y, 2.6
      end
    else
      -- Smooth broadcast hold on boundary action & players moving into corner/throw-in/goal-kick shape
      fx = oop.exitX * 0.60 + oop.sx * 0.40
      fy = oop.exitY * 0.60 + oop.sy * 0.40
      lerpSpd = 2.5
    end
  elseif match.phase == "over" then
    -- Post-match on-pitch celebration camera: pan smoothly over the celebrating winning team at center pitch!
    fx, fy, lerpSpd = Match.W / 2, Match.H / 2, 2.2
  elseif match.phase == "goal" and match.scorerPlayer then
    local sp = match.scorerPlayer
    local c = match.celeCorner
    fx = c and (sp.x * 0.80 + c.x * 0.20) or sp.x
    fy = c and (sp.y * 0.80 + c.y * 0.20) or sp.y
    lerpSpd = 6.0
  else
    local b = match.ball
    fx, fy = b.x + b.vx*0.28, b.y + b.vy*0.22
    if match.ctrl and match.phase == "play" then
      fx = fx * 0.78 + match.ctrl.x * 0.22
      fy = fy * 0.80 + match.ctrl.y * 0.20
    end
  end
  local powerKickTrack = cam.powerKick and (match.ball.powerKickGoal or match.phase == "goal")
  if powerKickTrack then
    if cam.powerKick.t < 0.16 and match.phase == "play" and match.ctrl then
      fx, fy = match.ctrl.x, match.ctrl.y
      lerpSpd = 11
    else
      -- Render draws the ball at y - z, so center the camera on its projected position.
      fx, fy, lerpSpd = match.ball.x, match.ball.y - (match.ball.z or 0), 9
    end
  elseif (match.powerKickCinematic or 0) > 0 and match.ctrl then
    fx, fy, lerpSpd = match.ctrl.x, match.ctrl.y, 12
  end
  local tx, ty = fx - VW/2, fy - VH/2
  cam.x = cam.x + (tx - cam.x)*math.min(1, dt*lerpSpd)
  cam.y = cam.y + (ty - cam.y)*math.min(1, dt*lerpSpd)
  cam.x = math.max(-96, math.min(Match.W + 96 - VW, cam.x))
  cam.y = math.max(-84, math.min(Match.H + 84 - VH, cam.y))
  local oopZoom = (match.phase == "out_of_play" and match.outOfPlay
    and (match.outOfPlay.cause == "close_miss" or match.outOfPlay.cause == "shot_wide"
      or match.outOfPlay.cause == "over_bar" or match.outOfPlay.cause == "post_out")
    and match.outOfPlay.timer >= 0.85) and 1.07 or 1
  local zoomTarget = powerKickTrack and (cam.powerKick.t < 0.16 and 1.20 or 1.08)
    or (((match.powerKickCinematic or 0) > 0) and 1.20 or oopZoom)
  cam.zoom = (cam.zoom or 1) + (zoomTarget - (cam.zoom or 1)) * math.min(1, dt * 8)
end

---------------------------------------------------------------- drawing
local function printc(text, y, font, col)
  local sw = love.graphics.getWidth()
  love.graphics.setFont(font)
  love.graphics.setColor(col or { 1, 1, 1, 1 }); love.graphics.printf(text, 0, math.floor(y), sw, "center")
  love.graphics.setColor(1, 1, 1, 1)
end

local function bg()
  local sw, sh = love.graphics.getDimensions()
  love.graphics.setLineStyle("rough")
  love.graphics.clear(0.06, 0.09, 0.16)
  local stripeW = math.floor(sw / 16)
  for i = 0, 16, 2 do
    love.graphics.setColor(0.08, 0.12, 0.20, 1)
    love.graphics.rectangle("fill", i * stripeW, 0, stripeW, sh)
  end
  love.graphics.setColor(1, 1, 1, 1)
end

local function teamColor(t) return Color.hex(t.home.jersey) end

local function drawTeamSprite(t, x, y, scale, view)
  local idx; for i, tt in ipairs(Teams) do if tt == t then idx = i end end
  local a = previews[idx]
  if a then a:draw("idle", tick, x, y, scale, view or "front") end
end

local function drawKitPreview(kit, x, y)
  love.graphics.setColor(Color.hex(kit.jersey)); love.graphics.rectangle("fill", x + 5, y, 22, 16)
  love.graphics.rectangle("fill", x, y + 2, 6, 11); love.graphics.rectangle("fill", x + 26, y + 2, 6, 11)
  if kit.jerseyStyle ~= "plain" then
    love.graphics.setColor(Color.hex(kit.jersey2 or kit.jersey))
    if kit.jerseyStyle == "hoops" then love.graphics.rectangle("fill", x + 5, y + 5, 22, 4)
    elseif kit.jerseyStyle == "sleeves" then love.graphics.rectangle("fill", x, y + 2, 6, 11); love.graphics.rectangle("fill", x + 26, y + 2, 6, 11)
    else love.graphics.rectangle("fill", x + 14, y, 4, 16) end
  end
  love.graphics.setColor(Color.hex(kit.shorts or kit.jersey)); love.graphics.rectangle("fill", x + 7, y + 17, 8, 8); love.graphics.rectangle("fill", x + 17, y + 17, 8, 8)
  love.graphics.setColor(Color.hex(kit.socks or kit.jersey)); love.graphics.rectangle("fill", x + 8, y + 26, 5, 8); love.graphics.rectangle("fill", x + 19, y + 26, 5, 8)
  love.graphics.setColor(1, 1, 1, 1)
end

local function drawUiCanvas(drawFn)
  M.MenuUI.begin()
  love.graphics.setCanvas(uiCanvas)
  love.graphics.clear(0.04, 0.06, 0.12)
  love.graphics.setLineStyle("rough"); love.graphics.setLineWidth(1)
  drawFn()
  love.graphics.setCanvas()
  local ox, oy, s = canvasRect(UW, UH)
  love.graphics.clear(0.03, 0.04, 0.08)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(uiCanvas, ox, oy, 0, s, s)
end

-- Pixel night stadium backdrop for the SUPER SOCCER style Home Screen (426x240)
local function drawHomeStadiumPix()
  if M.Brand.drawCover("main_menu", 0, 0, UW, UH, { scrim = "left", dark = 0.85, alignX = 0.75 }) then
    return true
  end
  if homeBgImg then
    love.graphics.setColor(1, 1, 1, 1)
    local iw, ih = homeBgImg:getDimensions()
    love.graphics.draw(homeBgImg, 0, 0, 0, UW / iw, UH / ih)
    -- Subtle bottom dark vignette for crisp menu text contrast
    love.graphics.setColor(0.03, 0.05, 0.10, 0.32)
    love.graphics.rectangle("fill", 0, 120, 260, 120)
    -- Diagonal dark right-side controls overlay (just like SUPER SOCCER!)
    love.graphics.setColor(0.03, 0.05, 0.10, 0.82)
    love.graphics.polygon("fill", 296, 0, UW, 0, UW, UH, 220, UH)
    love.graphics.setColor(0.20, 0.85, 0.95, 0.65)
    love.graphics.line(296, 0, 220, UH)
    return
  end
  -- Procedural fallback if assets/home_bg.png is absent
  love.graphics.setColor(0.07, 0.09, 0.19, 1); love.graphics.rectangle("fill", 0, 0, UW, 110)
  love.graphics.setColor(0.10, 0.15, 0.28, 1); love.graphics.rectangle("fill", 0, 56, UW, 54)
  -- Pixel moon & twinkling stars
  love.graphics.setColor(0.96, 0.98, 1, 1); love.graphics.circle("fill", 192, 22, 11)
  love.graphics.setColor(0.96, 0.98, 1, 0.25); love.graphics.circle("fill", 192, 22, 16)
  for _, st in ipairs{ {24,14},{78,18},{120,10},{152,24},{236,14},{268,26},{310,12},{370,18} } do
    love.graphics.setColor(1, 1, 0.85, (math.floor(tick*3 + st[1]) % 2 == 0) and 1 or 0.4)
    love.graphics.rectangle("fill", st[1], st[2], 2, 2)
  end
  -- City skyline silhouettes with lit yellow windows
  local blds = { {18,52,24,42},{56,60,20,34},{214,56,22,38},{242,46,20,48},{266,64,24,30},{330,52,26,42} }
  for _, b in ipairs(blds) do
    love.graphics.setColor(0.05, 0.07, 0.14, 1); love.graphics.rectangle("fill", b[1], b[2], b[3], b[4])
    love.graphics.setColor(0.98, 0.86, 0.24, 1)
    for wy = b[2] + 4, b[2] + b[4] - 8, 7 do
      for wx = b[1] + 4, b[1] + b[3] - 6, 6 do
        if (wx + wy) % 3 ~= 0 then love.graphics.rectangle("fill", wx, wy, 2, 3) end
      end
    end
  end
  -- Glowing pixel floodlight towers
  for _, fx in ipairs{ 34, 344 } do
    love.graphics.setColor(0.18, 0.26, 0.36, 1); love.graphics.rectangle("fill", fx, 46, 5, 50)
    love.graphics.setColor(0.24, 0.86, 0.90, 0.35); love.graphics.circle("fill", fx + 2, 34, 24)
    love.graphics.setColor(0.92, 1, 1, 1); love.graphics.rectangle("fill", fx - 12, 24, 28, 16)
    love.graphics.setColor(0.18, 0.34, 0.44, 1)
    for gx = fx - 10, fx + 12, 5 do love.graphics.rectangle("fill", gx, 24, 1, 16) end
    for gy = 28, 36, 4 do love.graphics.rectangle("fill", fx - 12, gy, 28, 1) end
  end
  -- Stadium tiered stands
  love.graphics.setColor(0.08, 0.34, 0.44, 1); love.graphics.rectangle("fill", 0, 94, UW, 26)
  for y = 96, 116, 4 do
    love.graphics.setColor((y % 8 == 0) and { 0.12, 0.48, 0.56, 1 } or { 0.06, 0.24, 0.34, 1 })
    love.graphics.rectangle("fill", 0, y, UW, 2)
  end
  -- Perspective mowed pixel pitch
  love.graphics.setColor(0.12, 0.58, 0.24, 1); love.graphics.rectangle("fill", 0, 120, UW, 120)
  for i = 0, 10, 2 do
    love.graphics.setColor(0.16, 0.68, 0.28, 1)
    love.graphics.rectangle("fill", 0, 120 + i * 11, UW, 11)
  end
  -- White pixel pitch lines & goal
  love.graphics.setColor(0.96, 0.98, 0.96, 0.95)
  love.graphics.polygon("line", 52, 122, 374, 122, 420, 232, 6, 232)
  love.graphics.line(18, 168, 408, 168)
  love.graphics.ellipse("line", 213, 168, 44, 14)
  love.graphics.rectangle("line", 150, 122, 126, 24)
  -- Track border with red/cyan stadium lights
  love.graphics.setColor(0.12, 0.14, 0.22, 1); love.graphics.polygon("fill", 0, 224, UW, 224, UW, 240, 0, 240)
  love.graphics.setColor(0.92, 0.20, 0.26, 1); love.graphics.rectangle("fill", 0, 222, UW, 2)
  -- Diagonal dark right-side controls overlay (just like SUPER SOCCER!)
  love.graphics.setColor(0.03, 0.05, 0.10, 0.84)
  love.graphics.polygon("fill", 296, 0, UW, 0, UW, UH, 220, UH)
  love.graphics.setColor(0.20, 0.85, 0.95, 0.55)
  love.graphics.line(296, 0, 220, UH)
end

local function drawBracketPix()
  Pix.ditherBg(UW, UH)
  Pix.arcadeTitle((bracket.title or "NEPAL CUP") .. " · " .. bracket:name():upper(), 0, 10, 2, "center", UW)
  local ms = bracket:matches()
  local rowW, rowH = 360, 38
  local y0 = (#ms == 1) and 92 or 40
  for i, m in ipairs(ms) do
    local x = math.floor((UW - rowW) / 2)
    local y = y0 + (i - 1) * (rowH + 6)
    Pix.box(x, y, rowW, rowH, { 0.07, 0.11, 0.19, 1 }, { 0.35, 0.55, 0.78, 1 })
    for side, t in ipairs{ m.a, m.b } do
      local isL = (side == 1)
      love.graphics.setColor(teamColor(t))
      love.graphics.rectangle("fill", isL and (x + 2) or (x + rowW - 8), y + 2, 6, rowH - 4)
      local dim = (m.result and m.result.winner ~= t)
      local colT = dim and { 0.45, 0.50, 0.60, 1 } or { 1, 1, 1, 1 }
      local tx = isL and (x + 12) or (x + rowW/2 + 24)
      local tw = rowW/2 - 36
      Pix.print(Pix.fit(t.name, tw, 1, 1), tx, y + 6, 1, colT, isL and "left" or "right", tw, true)
      Pix.print(("S%d A%d D%d"):format(t.rating.spd, t.rating.sht, t.rating.def), tx, y + 18, 1, { 0.55, 0.85, 1, 1 }, isL and "left" or "right", tw)
      if t == user then
        local bx = isL and tx or (tx + tw - 24)
        love.graphics.setColor(0.98, 0.84, 0.16, 1); love.graphics.rectangle("fill", bx, y + 27, 24, 9)
        Pix.print("YOU", bx, y + 28, 1, { 0.06, 0.08, 0.14, 1 }, "center", 24)
      end
    end
    local mid = m.result and ("%d-%d"):format(m.result.ga, m.result.gb) or "VS"
    Pix.arcadeTitle(mid, x, y + 11, 2, "center", rowW)
  end
  local diffName = Match.DIFFICULTIES[Match.DIFF_KEYS[diffIdx]].name:upper()
  local halfMin = math.floor((bracket.halfSecs or 120) / 60)
  Pix.box(0, UH - 20, UW, 20, { 0.05, 0.08, 0.14, 1 }, nil)
  Pix.print("ENTER:PLAY  T:MGMT  D:" .. diffName .. "  " .. halfMin .. "M HALF", 0, UH - 13, 1, { 1, 0.92, 0.25, 1 }, "center", UW)
end

local function drawHUD()
  if paused then
    drawUiCanvas(function() Hud.drawPausePix(match, pauseSel, diffIdx, #replay.buf >= 12) end)
    return
  end
  if match.phase == "setpiece" and match.setpiece and match.setpiece.stage and match.humans > 0 and match.setpiece.team == 1 then
    local sp = match.setpiece
    local title = (sp.kind == "corner") and "CORNER KICK" or "FREE KICK"
    local stepTxt, col = "1/3 AIM DIRECTION  -  TAP SHOOT", { 1, 0.92, 0.25, 1 }
    if sp.stage == "power" then
      stepTxt = ("2/3 POWER %d%%  -  TAP SHOOT"):format(math.floor((sp.power or 0) * 100 + 0.5))
      col = { 0.22, 0.94, 1, 1 }
    elseif sp.stage == "place" then
      stepTxt = "3/3 FINAL PLACEMENT  -  TAP SHOOT"
      col = { 0.25, 0.98, 0.60, 1 }
    end
    local ox, oy, sc = canvasRect(UW, UH)
    love.graphics.push()
    love.graphics.translate(ox, oy)
    love.graphics.scale(sc, sc)
    love.graphics.setLineStyle("rough"); love.graphics.setLineWidth(1)
    Pix.box(UW / 2 - 118, 22, 236, 22, { 0.05, 0.08, 0.14, 0.90 }, col)
    Pix.print(title, 0, 25, 1, { 0.92, 0.96, 1, 1 }, "center", UW, true)
    Pix.print(stepTxt, 0, 34, 1, col, "center", UW, true)
    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
  end
  if dev.on then
    local b = match.ball
    local lines = {
      "DEV MODE  (F1 off)",
      ("fps %d  phase %s  period %d  clock %.1f/%.0f"):format(love.timer.getFPS(), match.phase, match.period, match.clock, match.limit),
      ("ball %.0f,%.0f z%.0f  owner %s"):format(b.x, b.y, b.z, b.owner and (b.owner.team .. "/" .. b.owner.role) or "-"),
      ("stadium: %s   slow-mo:%s  AI frozen:%s  debug:%s"):format(Stadium.themes[match.themeIndex].name,
        tostring(dev.slow), tostring(match.devFreezeAI or false), tostring(match.devDebug or false)),
      "F2 slow-mo  F3 goal(you)  F4 goal(them)  F5 skip to period end",
      "F6 freeze AI  F7 hitboxes  F8 next stadium  F9 reset ball  F10 dev lab",
    }
    love.graphics.setColor(0, 0, 0, 0.7); love.graphics.rectangle("fill", 8, 90, 560, 24 + #lines*20)
    love.graphics.setFont(fonts.s); love.graphics.setColor(0.4, 1, 0.5, 1)
    for i, l in ipairs(lines) do love.graphics.print(l, 16, 96 + (i-1)*20) end
    love.graphics.setColor(1, 1, 1, 1)
  end
end

local function drawSubstitutionsPix()
  love.graphics.setColor(0.04, 0.07, 0.13, 1); love.graphics.rectangle("fill", 0, 0, UW, UH)
  Pix.box(0, 0, UW, 25, { 0.07, 0.11, 0.19, 1 }, nil)
  Pix.arcadeTitle("SUBSTITUTIONS", 8, 5, 2, "left")
  Pix.print((match.substitutionsUsed[1] or 0) .. "/3 USED   " .. (#match.bench[1]) .. " ON BENCH",
    UW - 8, 9, 1, { 1, 0.92, 0.25, 1 }, "right", 184, true)
  Pix.box(6, 31, 226, 173, { 0.07, 0.11, 0.18, 1 }, { 0.35, 0.54, 0.76, 1 })
  Pix.box(238, 31, 182, 173, { 0.07, 0.11, 0.18, 1 }, { 0.35, 0.54, 0.76, 1 })
  Pix.print("STARTING XI", 12, 36, 1, { 0.42, 0.90, 1, 1 }, "left", nil, true)
  Pix.print("BENCH", 245, 36, 1, { 0.42, 0.90, 1, 1 }, "left", nil, true)
  for i = 1, Match.TEAM_SIZE do
    local p, y = match:get(1, i), 49 + (i - 1) * 13
    local selected = (subFocus == 1 and subCursor == i) or (subOutSlot == i)
    if selected then
      love.graphics.setColor(subOutSlot == i and { 0.13, 0.48, 0.28, 1 } or { 0.12, 0.34, 0.55, 1 })
      love.graphics.rectangle("fill", 9, y - 1, 220, 13)
    end
    local col = p.dismissed and { 0.50, 0.52, 0.58, 1 } or { 0.94, 0.96, 1, 1 }
    Pix.print(("%2d %s"):format(p.num or i, p.role), 12, y + 2, 1, { 0.35, 0.88, 1, 1 })
    Pix.print(Pix.fit(p.name or "PLAYER", 158, 1, 1), 58, y + 2, 1, col)
    Pix.print(tostring(p.ovr or math.floor((p.pas + p.defStat + p.shtStat) / 3)), 222, y + 2, 1,
      { 1, 0.90, 0.30, 1 }, "right", 18)
  end
  for i, p in ipairs(match.bench[1]) do
    local y = 51 + (i - 1) * 29
    if subFocus == 2 and subBenchIndex == i then
      love.graphics.setColor({ 0.12, 0.34, 0.55, 1 }); love.graphics.rectangle("fill", 241, y - 3, 176, 25)
    end
    Pix.print(("%2d %s"):format(p.num or 0, p.role), 245, y, 1, { 0.35, 0.88, 1, 1 })
    Pix.print(Pix.fit(p.name or "RESERVE", 166, 1, 1), 245, y + 10, 1, { 0.94, 0.96, 1, 1 })
    Pix.print(("SPD %d  PAS %d  DEF %d"):format(p.spd or 0, p.pas or 0, p.defStat or 0),
      245, y + 19, 1, { 0.68, 0.76, 0.88, 1 })
  end
  local msg = subMessage ~= "" and subMessage or (match:substitutionWindow() and "SELECT STARTER, THEN BENCH PLAYER" or "WAIT FOR A MATCH STOPPAGE")
  Pix.box(6, 208, UW - 12, 15, { 0.05, 0.08, 0.14, 1 }, { 0.20, 0.38, 0.58, 1 })
  Pix.print(Pix.fit(msg:upper(), UW - 24, 1, 1), 12, 212, 1, { 1, 0.92, 0.25, 1 }, "left", UW - 24, true)
  Pix.print("ARROWS SELECT  TAB SIDE  ENTER PICK/CONFIRM  ESC BACK", 0, 230, 1,
    { 0.70, 0.82, 0.96, 1 }, "center", UW)
end

function love.draw()
  local sw, sh = love.graphics.getDimensions()
  if state == "devlab" then DevLab.draw(); return end
  if state == "touch_preview" then TouchPreview.draw(); return end
  if state == "boot" or state == "loading" then
    drawUiCanvas(function()
      Pix.ditherBg(UW, UH)
      Pix.arcadeTitle(state == "boot" and "PIXEL SOCCER" or "WARMING UP", 0, 72, 3, "center", UW)
      local done = (jobTotal > 0) and (1 - #jobs / jobTotal) or 1
      Pix.box(UW/2 - 100, 126, 200, 14, { 0.05, 0.08, 0.14, 1 }, { 0.35, 0.78, 0.96, 1 })
      love.graphics.setColor(1, 0.90, 0.22, 1)
      love.graphics.rectangle("fill", UW/2 - 98, 128, math.floor(196 * done), 10)
      Pix.print("LOADING PIXEL ASSETS...", 0, 150, 1, { 0.92, 0.96, 1, 1 }, "center", UW, true)
    end)
  elseif state == "settings" then
    drawUiCanvas(function()
      Pix.ditherBg(UW, UH)
      Pix.arcadeTitle("AUDIO SETTINGS", 0, 20, 2, "center", UW)
      local opts = Audio.settings()
      local rows = {
        { "MASTER VOLUME", opts.master, "master" },
        { "MUSIC VOLUME", opts.music, "music" },
        { "CROWD AMBIENCE", opts.crowd, "crowd" },
        { "BALL / GAMEPLAY", opts.ball, "ball" },
        { "REFEREE WHISTLES", opts.referee, "referee" },
        { "PLAYERS & GK", opts.players, "players" },
        { "COMMENTARY VOL", opts.commentary, "commentary" },
        { "COMM VOICE", 0, "voice" },
        { "COMMENTARY", opts.commentaryEnabled and 1 or 0, "comm_on" },
      }
      for i, row in ipairs(rows) do
        local y = 38 + (i - 1) * 19
        local active = settingsSel == i
        Pix.box(42, y, 342, 18, active and { 0.12, 0.30, 0.48, 1 } or { 0.06, 0.09, 0.16, 0.96 },
          active and { 1, 0.88, 0.24, 1 } or { 0.30, 0.48, 0.70, 1 })
        Pix.print(row[1], 50, y + 5, 1, { 0.94, 0.96, 1, 1 }, "left", nil, true)
        if row[3] == "voice" then
          local vDef = M.Commentary.VOICES[opts.commentaryVoice] or M.Commentary.VOICES.peter
          local lbl = vDef.name .. " [" .. (opts.commentaryLang or "en"):upper() .. "]"
          Pix.print(lbl, 165, y + 5, 1, { 0.35, 0.94, 1, 1 }, "right", 210, true)
          if M.MenuUI.isMobile() then
            M.MenuUI.button("set_v", 170, y + 1, 90, 16, vDef.name, function()
              local vk = M.Commentary.VOICE_KEYS; local cur = 1
              for idx, v in ipairs(vk) do if v == Audio.commentaryVoice then cur = idx end end
              Audio.set("commentaryVoice", vk[(cur % #vk) + 1])
            end)
            M.MenuUI.button("set_l", 266, y + 1, 48, 16, (opts.commentaryLang or "en"):upper(), function()
              local lk = M.Commentary.LANG_KEYS; local cur = 1
              for idx, v in ipairs(lk) do if v == Audio.commentaryLang then cur = idx end end
              Audio.set("commentaryLang", lk[(cur % #lk) + 1])
            end)
          end
        elseif row[3] == "comm_on" then
          local cTxt = opts.commentaryEnabled and "ON" or "OFF"
          local mTxt = opts.muted and "MUTED" or "ON"
          Pix.print("COMM: " .. cTxt .. "  |  MUTE: " .. mTxt, 165, y + 5, 1,
            opts.commentaryEnabled and { 0.35, 0.96, 0.55, 1 } or { 1, 0.42, 0.42, 1 }, "right", 210, true)
          if M.MenuUI.isMobile() then
            M.MenuUI.button("set_con", 170, y + 1, 88, 16, "COMM: " .. cTxt, function()
              Audio.set("commentaryEnabled", not Audio.commentaryEnabled)
            end)
            M.MenuUI.button("set_mute", 264, y + 1, 88, 16, opts.muted and "UNMUTE" or "MUTE ALL",
              function() Audio.set("muted", not Audio.muted) end, { style = "accent" })
          end
        else
          local value = ("%d%%"):format(math.floor((row[2] or 0) * 100 + 0.5))
          if M.MenuUI.isMobile() then
            M.MenuUI.button("set_m_" .. i, 212, y + 1, 20, 16, "-", function() Audio.adjust(row[3], -0.1) end)
            M.MenuUI.button("set_p_" .. i, 314, y + 1, 20, 16, "+", function() Audio.adjust(row[3], 0.1) end)
            Pix.box(236, y + 4, 74, 10, { 0.03, 0.05, 0.10, 1 }, { 0.28, 0.42, 0.58, 1 })
            love.graphics.setColor(0.18, 0.76, 0.92, 1)
            love.graphics.rectangle("fill", 238, y + 6, math.floor(70 * (row[2] or 0)), 6)
          else
            Pix.box(235, y + 4, 96, 10, { 0.03, 0.05, 0.10, 1 }, { 0.28, 0.42, 0.58, 1 })
            love.graphics.setColor(0.18, 0.76, 0.92, 1)
            love.graphics.rectangle("fill", 238, y + 6, math.floor(90 * (row[2] or 0)), 6)
          end
          Pix.print(value, 340, y + 5, 1, { 1, 0.92, 0.28, 1 }, "right", 34, true)
        end
      end
      M.MenuUI.navBar("ARROWS: ADJUST  L: LANG  M: MUTE  ESC: BACK",
        "< BACK", function() love.keypressed("escape") end)
    end)
  elseif state == "title" then
    drawUiCanvas(function()
      local premium = drawHomeStadiumPix()
      if not (premium and M.Brand.drawLogo("primary", 14, 18, 250, 78, 0, 0.5)) then
        Pix.arcadeTitle("PIXEL", 28, 22, 4, "left")
        Pix.arcadeTitle("SOCCER", 24, 58, 4, "left")
        Pix.print("WORLD EDITION 26", 30, 94, 1, { 0.98, 0.88, 0.28, 1 }, "left", nil, true)
      end

      -- NEPALI TV pixel badge top-right
      Pix.box(UW - 76, 8, 68, 12, { 0.94, 0.96, 0.98, 1 }, { 0.04, 0.05, 0.09, 1 })
      Pix.print("NEPALI TV", UW - 76, 11, 1, { 0.06, 0.08, 0.14, 1 }, "center", 68)
      Pix.box(UW - 36, 22, 28, 10, { 0.863, 0.078, 0.235, 1 }, nil)
      Pix.print("LIVE", UW - 36, 24, 1, { 1, 1, 1, 1 }, "center", 28)

      if M.MenuUI.isMobile() then
        -- Mobile-First Main Menu: 5 large, generously spaced touch cards (including Training Ground!)
        local cards = {
          { id = "m_wc",  lbl = "WORLD CUP",    sub = "32 / 48 NATIONS",   style = "accent",  idx = 1 },
          { id = "m_lg",  lbl = "WORLD LEAGUE", sub = "8 / 16 / 20 TEAMS", style = "primary", idx = 2 },
          { id = "m_ko",  lbl = "KICK OFF",     sub = "QUICK MATCH",       style = "default", idx = 3 },
          { id = "m_tr",  lbl = "TRAINING",     sub = "TUTORIAL & PRACTICE", style = "primary", idx = 4 },
          { id = "m_set", lbl = "SETTINGS",     sub = "AUDIO & OPTIONS",   style = "default", idx = 5 },
        }
        for i, c in ipairs(cards) do
          local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
          local bw = (i == 5) and 388 or 190
          local bx = (i == 5) and 18 or (18 + col * 198)
          local by, bh = 104 + row * 44, 38
          M.MenuUI.button(c.id, bx, by, bw, bh, c.lbl, function()
            titleSel = c.idx; love.keypressed("return")
          end, { style = c.style, scale = 1 })
          Pix.print(c.sub, bx, by + 25, 1, { 0.80, 0.92, 1, 0.90 }, "center", bw)
        end
      else
        -- Desktop Classic SNES Arcade Menu + Keycap Controls
        local bob = math.floor(math.sin(tick * 6) * 2)
        local ys = { 108, 130, 152, 174, 196 }
        Pix.ballIcon(18, (ys[titleSel] or 108) - 1 + bob, 2)
        Pix.arcadeTitle("WORLD CUP", 44, ys[1], 2, "left", nil,
          titleSel == 1 and { 0.40, 0.82, 1, 1 } or { 0.60, 0.66, 0.76, 1 },
          titleSel == 1 and { 0.12, 0.44, 0.94, 1 } or { 0.18, 0.24, 0.34, 1 })
        Pix.arcadeTitle("WORLD LEAGUE", 44, ys[2], 2, "left", nil,
          titleSel == 2 and { 1.00, 0.86, 0.26, 1 } or { 0.60, 0.66, 0.76, 1 },
          titleSel == 2 and { 0.78, 0.36, 0.06, 1 } or { 0.18, 0.24, 0.34, 1 })
        Pix.arcadeTitle("KICK OFF", 44, ys[3], 2, "left", nil,
          titleSel == 3 and { 0.40, 0.94, 0.58, 1 } or { 0.60, 0.66, 0.76, 1 },
          titleSel == 3 and { 0.10, 0.42, 0.22, 1 } or { 0.18, 0.24, 0.34, 1 })
        Pix.arcadeTitle("TRAINING", 44, ys[4], 2, "left", nil,
          titleSel == 4 and { 0.38, 0.98, 0.84, 1 } or { 0.60, 0.66, 0.76, 1 },
          titleSel == 4 and { 0.06, 0.48, 0.44, 1 } or { 0.18, 0.24, 0.34, 1 })
        Pix.arcadeTitle("SETTINGS", 44, ys[5], 2, "left", nil,
          titleSel == 5 and { 0.86, 0.70, 1.00, 1 } or { 0.60, 0.66, 0.76, 1 },
          titleSel == 5 and { 0.38, 0.18, 0.62, 1 } or { 0.18, 0.24, 0.34, 1 })
        if math.floor(tick * 2) % 2 == 0 then
          Pix.print("UP/DOWN SELECT  ENTER", 28, 220, 1, { 1, 0.94, 0.30, 1 }, "left", nil, true)
        end

        Pix.print("CONTROLS", 296, 86, 1, { 0.55, 0.88, 1, 1 }, "center", 116, true)
        Pix.keycap("^", 322, 106, 18, 16)
        Pix.keycap("<", 301, 125, 18, 16)
        Pix.keycap("V", 322, 125, 18, 16)
        Pix.keycap(">", 343, 125, 18, 16)
        Pix.keycap("S", 374, 106, 18, 16, { 0.84, 0.14, 0.22, 1 })
        Pix.keycap("D", 396, 114, 18, 16, { 0.84, 0.14, 0.22, 1 })
        Pix.keycap("A", 374, 126, 18, 16, { 0.84, 0.14, 0.22, 1 })
        Pix.keycap("X", 396, 134, 18, 16, { 0.84, 0.14, 0.22, 1 })
        Pix.print("S:PASS  A:SHOOT", 282, 164, 1, { 0.92, 0.96, 1, 1 }, "center", 136, true)
        Pix.print("D:LOB  HOLD X:THRU", 282, 178, 1, { 0.92, 0.96, 1, 1 }, "center", 136, true)
        Pix.print("SHIFT:SPRINT",    282, 192, 1, { 1, 0.90, 0.30, 1 }, "center", 136, true)
      end
    end)
  elseif state == "prematch" and preMatchDef then
    -- Redesigned 16-bit MATCHDAY Pre-Game screen (clean dark-navy broadcast + zero-overlap sprites!)
    drawUiCanvas(function()
      love.graphics.setColor(0.05, 0.08, 0.14, 1); love.graphics.rectangle("fill", 0, 0, UW, UH)
      love.graphics.setColor(0.08, 0.12, 0.20, 0.6)
      for y = 0, UH, 4 do love.graphics.rectangle("fill", 0, y, UW, 2) end

      local a, b = preMatchDef.a, preMatchDef.b
      if b == user then a, b = b, a end
      local cA, cB = teamColor(a), teamColor(b)
      local tacA = (Match.TACTICS[a.tactic] and Match.TACTICS[a.tactic].name or "COUNTER"):sub(1, 9):upper()
      local tacB = (Match.TACTICS[b.tactic] and Match.TACTICS[b.tactic].name or "COUNTER"):sub(1, 9):upper()

      -- Top broadcast fixture header bar
      Pix.box(0, 0, UW, 40, { 0.07, 0.11, 0.19, 1 }, nil)
      love.graphics.setColor(0.863, 0.078, 0.235, 1); love.graphics.rectangle("fill", 0, 39, UW/2, 2)
      love.graphics.setColor(0.000, 0.220, 0.576, 1); love.graphics.rectangle("fill", UW/2, 39, UW/2, 2)
      Pix.print(Pix.fit("NEPAL CUP  -  " .. bracket:name():upper(), UW - 12, 1)[1], 0, 4, 1, { 0.65, 0.84, 1, 1 }, "center", UW)

      -- Home vs Away banner strips
      love.graphics.setColor(cA); love.graphics.rectangle("fill", 12, 15, 174, 19)
      love.graphics.setColor(cB); love.graphics.rectangle("fill", UW - 186, 15, 174, 19)
      local an = Pix.fit(a.name:upper(), 132, 1, 1)
      local bn = Pix.fit(b.name:upper(), 132, 1, 1)
      Pix.print(an, 16, 21, 1, { 1, 1, 1, 1 }, "left", 132, true)
      Pix.print(tostring(Hud.teamOvr(a)), 154, 21, 1, { 1, 0.94, 0.25, 1 }, "right", 28, true)
      Pix.print(tostring(Hud.teamOvr(b)), UW - 182, 21, 1, { 1, 0.94, 0.25, 1 }, "left", 28, true)
      Pix.print(bn, UW - 148, 21, 1, { 1, 1, 1, 1 }, "right", 132, true)
      Pix.arcadeTitle("VS", 0, 17, 2, "center", UW)

      -- Left Panel: 5 crisp chunky action rows with < > indicators
      local pItems = {
        "KICK OFF",
        "GAME PLAN (XI)",
        "FORM  <" .. (user.formation or "4-4-2") .. ">",
        "PITCH <" .. Stadium.themes[themeIdx].name:sub(1, 8):upper() .. ">",
        "LEVEL <" .. Match.DIFFICULTIES[Match.DIFF_KEYS[diffIdx]].name:sub(1, 8):upper() .. ">",
      }
      Pix.box(12, 48, 184, 164, { 0.07, 0.11, 0.18, 1 }, { 0.35, 0.54, 0.76, 1 }, { 0.863, 0.078, 0.235, 1 })
      for i, lbl in ipairs(pItems) do
        local iy = 58 + (i - 1) * 29
        local act = (i == preSel)
        local isKick = (i == 1)
        local fill = act and (isKick and { 0.12, 0.46, 0.26, 1 } or { 0.12, 0.36, 0.58, 1 }) or { 0.10, 0.15, 0.24, 1 }
        local bdr  = act and { 1, 0.92, 0.22, 1 } or { 0.20, 0.28, 0.42, 1 }
        Pix.box(18, iy, 172, 24, fill, bdr)
        if act then Pix.ballIcon(21, iy + 7, 1) end
        local fitted = Pix.fit(lbl, act and 146 or 162, 1, 1)
        Pix.print(fitted, act and 35 or 26, iy + 9, 1, act and { 1, 0.94, 0.30, 1 } or { 0.92, 0.96, 1, 1 }, "left", nil, true)
      end

      -- Right Panel: Clean Stadium Preview Box with properly scaled Home & Away players (scale=2, zero overlap!)
      local rx, ry, rw, rh = 204, 48, 210, 164
      Pix.box(rx, ry, rw, rh, { 0.07, 0.11, 0.18, 1 }, { 0.35, 0.54, 0.76, 1 })
      -- Mini night stadium sky + mowed green pixel turf strip inside right panel
      love.graphics.setColor(0.06, 0.10, 0.20, 1); love.graphics.rectangle("fill", rx + 2, ry + 2, rw - 4, 86)
      love.graphics.setColor(0.14, 0.48, 0.22, 1); love.graphics.rectangle("fill", rx + 2, ry + 88, rw - 4, 34)
      love.graphics.setColor(0.18, 0.56, 0.26, 1); love.graphics.rectangle("fill", rx + 2, ry + 100, rw - 4, 10)
      love.graphics.setColor(1, 1, 1, 0.65); love.graphics.rectangle("fill", rx + 2, ry + 88, rw - 4, 1)
      -- Ground shadows under both players
      love.graphics.setColor(0, 0, 0, 0.35)
      love.graphics.ellipse("fill", rx + 54, ry + 111, 16, 5)
      love.graphics.ellipse("fill", rx + 156, ry + 111, 16, 5)
      -- Home & Away player badges
      Pix.box(rx + 18, ry + 8, 72, 14, cA, { 0.04, 0.05, 0.09, 1 })
      Pix.print("HOME  " .. a.short, rx + 18, ry + 12, 1, { 1, 1, 1, 1 }, "center", 72, true)
      Pix.box(rx + 120, ry + 8, 72, 14, cB, { 0.04, 0.05, 0.09, 1 })
      Pix.print("AWAY  " .. b.short, rx + 120, ry + 12, 1, { 1, 1, 1, 1 }, "center", 72, true)
      -- Crisp 2x pixel player sprites facing each other (zero overlap!)
      love.graphics.setColor(1, 1, 1, 1)
      drawTeamSprite(a, rx + 54, ry + 110, 2, "right")
      drawTeamSprite(b, rx + 156, ry + 110, 2, "left")
      -- Clean stats footer inside right panel
      love.graphics.setColor(0.05, 0.08, 0.14, 1); love.graphics.rectangle("fill", rx + 2, ry + 122, rw - 4, 40)
      love.graphics.setColor(0.24, 0.36, 0.54, 1); love.graphics.line(rx + rw/2, ry + 126, rx + rw/2, ry + 158)
      Pix.print(a.formation or "4-4-2", rx + 4, ry + 128, 1, { 1, 0.94, 0.30, 1 }, "center", 100, true)
      Pix.print(tacA,                   rx + 4, ry + 142, 1, { 0.45, 0.90, 1, 1 }, "center", 100)
      Pix.print(b.formation or "4-4-2", rx + 106, ry + 128, 1, { 1, 0.94, 0.30, 1 }, "center", 100, true)
      Pix.print(tacB,                   rx + 106, ry + 142, 1, { 0.45, 0.90, 1, 1 }, "center", 100)

      Pix.box(0, UH - 18, UW, 18, { 0.04, 0.07, 0.13, 1 }, nil)
      Pix.print("ARROWS:NAV  L/R:EDIT  ENTER:OK  ESC:BACK", 0, UH - 12, 1, { 1, 0.92, 0.25, 1 }, "center", UW)
    end)
  elseif state == "kickoff" then
    drawUiCanvas(function()
      local ttl = (kickoffStage == "opponent") and "SELECT OPPONENT" or "SELECT YOUR NATION"
      local diffName = Match.DIFFICULTIES[Match.DIFF_KEYS[diffIdx]].name:upper()
      local ruleLbl = Match.DRAW_RULES[Match.DRAW_RULE_KEYS[kickoffDrawIdx]].name
      local halfLbl = (Match.HALF_OPTIONS[comp.kickoffHalfIdx] and Match.HALF_OPTIONS[comp.kickoffHalfIdx].lbl) or "2 MIN"
      M.WorldUI.drawNationPicker(ttl, comp.contIdx, currentKickoffPool(), comp.nationSel,
        "TAB:CONT  X:RANDOM  R:" .. ruleLbl .. "  H:" .. halfLbl .. "  D:" .. diffName .. "  ENTER:OK")
      M.MenuUI.button("rand_kickoff", UW - 74, 4, 68, 15, "RANDOM", function() love.keypressed("x") end, { style = "accent" })
    end)
  elseif state == "worldcup_setup" then
    drawUiCanvas(function()
      M.WorldUI.drawWorldCupSetup(comp.wcCfg, comp.wcSel, M.WC.hasSave(), M.Nations.all())
      M.MenuUI.button("rand_wc", UW - 74, 4, 68, 15, "RANDOM", function() love.keypressed("x") end, { style = "accent" })
    end)
  elseif state == "worldcup" and comp.wc then
    drawUiCanvas(function() M.WorldUI.drawWorldCupHub(comp.wc, comp.wcTab, comp.wcGroupView) end)
  elseif state == "select" then
    -- Authentic 16-bit SELECT TEAM screen (dithered teal-blue + red 1P tag + yellow border!)
    drawUiCanvas(function()
      Pix.ditherBg(UW, UH)
      local title = (state == "kickoff" and kickoffStage == "opponent") and "SELECT OPPONENT" or "SELECT TEAM"
      Pix.arcadeTitle(title, 0, 14, 3, "center", UW)

      local cw, ch, gapX, gapY = 82, 54, 16, 18
      local gx0 = math.floor((UW - (4 * cw + 3 * gapX)) / 2)
      local gy0 = 62
      for i, t in ipairs(Teams) do
        local colI, rowI = (i - 1) % 4, math.floor((i - 1) / 4)
        local x, y = gx0 + colI * (cw + gapX), gy0 + rowI * (ch + gapY)
        local active = (i == sel)
        local c1, c2 = teamColor(t), Color.hex(t.home.jersey2)
        -- Chunky club flag/banner card
        Pix.box(x, y, cw, ch, { 0.07, 0.11, 0.18, 1 }, active and { 1, 0.94, 0.20, 1 } or { 0.04, 0.05, 0.09, 1 })
        if active then
          love.graphics.setColor(1, 0.94, 0.20, 1)
          love.graphics.rectangle("line", x - 1.5, y - 1.5, cw + 3, ch + 3)
          -- Iconic red 1P pixel tag sitting on top-left of selected club card!
          Pix.box(x + 2, y - 14, 24, 13, { 0.86, 0.12, 0.18, 1 }, { 0.04, 0.05, 0.09, 1 })
          Pix.print("1P", x + 2, y - 11, 1, { 1, 1, 1, 1 }, "center", 24, true)
        end
        -- Club color bands inside card
        love.graphics.setColor(c1); love.graphics.rectangle("fill", x + 2, y + 2, cw - 4, 10)
        love.graphics.setColor(c2); love.graphics.rectangle("fill", x + 2, y + 12, cw - 4, 4)
        love.graphics.setColor(1, 1, 1, 1)
        drawTeamSprite(t, x + math.floor(cw / 2), y + 46, 1.5, active and ((math.floor(tick*2) % 2 == 0) and "front" or "right") or "front")
        Pix.print(t.short, x + 4, y + 3, 1, { 1, 1, 1, 1 }, "left", nil, true)
      end

      -- Selected club details bar at bottom
      local st = Teams[sel]
      local tacName = (Match.TACTICS[st.tactic] and Match.TACTICS[st.tactic].name or "Counter"):upper()
      local diffName = Match.DIFFICULTIES[Match.DIFF_KEYS[diffIdx]].name:upper()
      Pix.box(16, 190, UW - 32, 26, { 0.06, 0.10, 0.18, 1 }, { 0.20, 0.88, 0.96, 1 })
      Pix.print(Pix.fit(st.name:upper(), 220, 1, 1), 24, 195, 1, { 1, 0.94, 0.25, 1 }, "left", nil, true)
      Pix.print(tacName .. "  " .. (st.formation or "4-4-2"), 24, 206, 1, { 0.35, 0.90, 1, 1 })
      Pix.print(("SPD:%d SHT:%d DEF:%d"):format(st.rating.spd, st.rating.sht, st.rating.def), UW - 160, 199, 1, { 1, 1, 1, 1 }, "right", 136, true)

      Pix.box(0, UH - 18, UW, 18, { 0.04, 0.07, 0.13, 1 }, nil)
      local ruleLbl = Match.DRAW_RULES[Match.DRAW_RULE_KEYS[kickoffDrawIdx]].name
      local halfLbl = (Match.HALF_OPTIONS[comp.kickoffHalfIdx] and Match.HALF_OPTIONS[comp.kickoffHalfIdx].lbl) or "2 MIN"
      local footer = (state == "kickoff" and kickoffStage == "opponent") and ("R:" .. ruleLbl .. "  H:" .. halfLbl .. "  D:" .. diffName .. "  ENTER:OK")
        or ((state == "kickoff") and ("R:" .. ruleLbl .. "  H:" .. halfLbl .. "  D:" .. diffName .. "  ENTER:NEXT") or "ARROWS:PICK  R:RANDOM  D:LVL(" .. diffName .. ")  ENTER:OK")
      Pix.print(Pix.fit(footer, UW - 8, 1, 1), 4, UH - 12, 1, { 1, 0.92, 0.25, 1 }, "center", UW - 8)
      M.MenuUI.button("rand_sel", UW - 74, 4, 68, 15, "RANDOM", function() love.keypressed("x") end, { style = "accent" })
    end)
  elseif state == "worldcup_setup" then
    local hasSave = M.WC.hasSave()
    local rowH = hasSave and 22 or 24
    local row = math.floor((uy - 46) / (rowH + 4)) + 1
    local maxRow = hasSave and 6 or 5
    if row >= 1 and row <= maxRow then
      comp.wcSel = row
      if row >= 5 then love.keypressed("return")
      elseif ux > UW * 0.55 then love.keypressed("right")
      else love.keypressed("left") end
    elseif uy > UH - 20 then state = "title" end
  elseif state == "worldcup" and comp.wc then
    if uy >= 22 and uy <= 38 then
      local n = (comp.wc.stage == "over") and 5 or 4
      comp.wcTab = math.max(1, math.min(n, math.floor((ux - 8) / ((UW - 16) / n)) + 1))
    elseif comp.wcTab == 1 and uy >= 40 and uy <= 58 then
      if ux < UW / 2 then love.keypressed("left") else love.keypressed("right") end
    else
      love.keypressed("return")
    end
  elseif state == "tourney_setup" then
    drawUiCanvas(function()
      M.LeagueUI.drawTourneySetup(comp.tourneyCfg, comp.tourneySel, Bracket.hasSave(), Teams)
      M.MenuUI.button("rand_tr", UW - 74, 4, 68, 15, "RANDOM", function() love.keypressed("x") end, { style = "accent" })
    end)
  elseif state == "league_setup" then
    drawUiCanvas(function()
      M.LeagueUI.drawLeagueSetup(comp.leagueCfg, comp.leagueSetupSel, M.League.hasSave(), Teams)
      M.MenuUI.button("rand_lg", UW - 74, 4, 68, 15, "RANDOM", function() love.keypressed("x") end, { style = "accent" })
    end)
  elseif state == "league" and comp.league then
    drawUiCanvas(function() M.LeagueUI.drawLeagueHub(comp.league, comp.leagueTab, comp.leagueWeekView) end)
  elseif state == "envselect" then
    drawUiCanvas(function()
      M.EnvUI.draw(comp.weatherIdx, comp.venueIdx, comp.stadiumIdx, comp.envSection, tick)
      M.MenuUI.button("rand_env", UW - 74, 4, 68, 15, "RANDOM", function() love.keypressed("r") end, { style = "accent" })
    end)
  elseif state == "playstyle" then
    drawUiCanvas(function() M.LeagueUI.drawPlayStyle(comp.playStyleSel) end)
  elseif state == "bracket" then
    drawUiCanvas(drawBracketPix)
  elseif state == "subs" then
    drawUiCanvas(drawSubstitutionsPix)
  elseif state == "kickoff_result" then
    drawUiCanvas(function()
      Pix.ditherBg(UW, UH)
      Pix.arcadeTitle("FULL TIME", 0, 28, 3, "center", UW)
      Pix.arcadeTitle((current.a.short .. "  " .. matchResult.ga .. " - " .. matchResult.gb .. "  " .. current.b.short),
        0, 82, 2, "center", UW)
      Pix.print(Pix.fit(matchResult.winner and (matchResult.winner.name:upper() .. " WIN") or "MATCH DRAWN", UW - 12, 1, 1),
        0, 120, 1, { 1, 0.92, 0.30, 1 }, "center", UW, true)
      if M.MenuUI.isMobile() then
        M.MenuUI.navBar("", "< MENU", function() love.keypressed("escape") end,
          "PLAY AGAIN >", function() love.keypressed("return") end)
      else
        Pix.print("ENTER / R: PLAY AGAIN", 0, 164, 1, { 0.42, 0.92, 1, 1 }, "center", UW, true)
        Pix.print("ESC: MAIN MENU", 0, 184, 1, { 0.92, 0.96, 1, 1 }, "center", UW, true)
      end
    end)
  elseif state == "mgmt" then
    drawUiCanvas(function() Hud.drawMgmtPix(user, (prevState == "match") and match or nil) end)
  elseif state == "kitselect" then
    drawUiCanvas(function()
      Pix.ditherBg(UW, UH)
      Pix.arcadeTitle("HOME / AWAY KITS", 0, 8, 2, "center", UW)
      if not selectedKits or not kitContext then return end
      local names = { "HOME  " .. kitContext.a.short .. "  OUTFIELD", "AWAY  " .. kitContext.b.short .. "  OUTFIELD",
        "HOME  GOALKEEPER", "AWAY  GOALKEEPER" }
      local kits = { selectedKits.home, selectedKits.away, selectedKits.gkHome, selectedKits.gkAway }
      local values = { selectedKits.homeIndex == 1 and "HOME KIT" or "AWAY KIT",
        selectedKits.awayIndex == 1 and "HOME KIT" or "AWAY KIT",
        selectedKits.gkHome.label, selectedKits.gkAway.label }
      for i = 1, 4 do
        local y = 43 + (i - 1) * 34
        local active = kitRow == i
        Pix.box(12, y, 402, 31, active and { 0.12, 0.30, 0.48, 1 } or { 0.06, 0.09, 0.16, 0.96 },
          active and { 1, 0.88, 0.24, 1 } or { 0.30, 0.48, 0.70, 1 })
        Pix.print(names[i], 20, y + 5, 1, { 0.94, 0.96, 1, 1 }, "left", 190, true)
        Pix.print(values[i], 210, y + 7, 1, { 1, 0.91, 0.30, 1 }, "right", 76, true)
        drawKitPreview(kits[i], 318, y - 1)
      end
      Pix.print("REFEREE", 22, 188, 1, { 0.58, 0.90, 1, 1 }, "left", 100, true)
      Pix.print(selectedKits.referee.label, 210, 188, 1, { 1, 0.91, 0.30, 1 }, "right", 76, true)
      drawKitPreview(selectedKits.referee, 318, 181)
      if kitMessage ~= "" then
        Pix.print(kitMessage, 0, 207, 1, { 1, 0.45, 0.42, 1 }, "center", UW, true)
      elseif selectedKits.adjusted then
        Pix.print("AUTO-CHANGED TO AVOID A COLOUR CLASH", 0, 207, 1, { 0.42, 1, 0.62, 1 }, "center", UW, true)
      else
        Pix.print("KIT PAIRS CHECKED FOR SHIRT, SHORTS & SOCKS", 0, 207, 1, { 0.72, 0.84, 0.96, 1 }, "center", UW, true)
      end
      M.MenuUI.navBar("UP/DOWN: ROW  LEFT/RIGHT: CHANGE  ENTER: NEXT",
        "< BACK", function() love.keypressed("escape") end,
        "NEXT >", function() love.keypressed("return") end)
    end)
  elseif state == "powerpicker" then
    drawUiCanvas(function()
      Pix.ditherBg(UW, UH)
      Pix.arcadeTitle("CHOOSE YOUR POWER", 0, 16, 2, "center", UW)
      Pix.print("SELECT ONE ABILITY  -  CONFIRM BEFORE KICK-OFF", 0, 43, 1, { 0.74, 0.84, 0.98, 1 }, "center", UW, true)
      for i, ability in ipairs(POWER_ABILITIES) do
        local x, y, w, h = 12 + (i - 1) * 136, 70, 126, 120
        local selected = i == powerPickIdx
        Pix.box(x, y, w, h, selected and { 0.13, 0.27, 0.44, 1 } or { 0.06, 0.09, 0.16, 0.96 },
          selected and { 1, 0.86, 0.22, 1 } or { 0.30, 0.48, 0.70, 1 })
        love.graphics.setColor(i == 1 and { 1, 0.76, 0.18, 1 } or (i == 2 and { 0.34, 0.88, 1, 1 } or { 0.56, 0.86, 1, 1 }))
        if i == 1 then
          -- Power Shot rocket icon
          love.graphics.circle("fill", x + w / 2, y + 27, 8)
          love.graphics.setColor(0.12, 0.12, 0.18, 1); love.graphics.circle("line", x + w / 2, y + 27, 8)
          love.graphics.setColor(1, 0.45, 0.16, 1)
          love.graphics.line(x + w / 2 - 22, y + 27, x + w / 2 - 12, y + 27)
          love.graphics.line(x + w / 2 - 19, y + 23, x + w / 2 - 11, y + 23)
          love.graphics.line(x + w / 2 - 19, y + 31, x + w / 2 - 11, y + 31)
        elseif i == 2 then
          -- Spinner Shot banana-curve vortex icon
          love.graphics.setLineWidth(2)
          love.graphics.arc("line", "open", x + w / 2 - 2, y + 29, 13, -math.pi * 0.85, math.pi * 0.20)
          love.graphics.setColor(0.84, 0.42, 1, 1)
          love.graphics.circle("fill", x + w / 2 + 9, y + 23, 5)
          love.graphics.setColor(1, 1, 1, 1)
          love.graphics.circle("line", x + w / 2 + 9, y + 23, 5)
          love.graphics.setLineWidth(1)
        else
          -- Freezer ice crystal icon
          love.graphics.setLineWidth(2)
          love.graphics.line(x + w/2, y+14, x+w/2, y+40); love.graphics.line(x+w/2-11, y+20, x+w/2+11, y+34)
          love.graphics.line(x+w/2+11, y+20, x+w/2-11, y+34); love.graphics.setLineWidth(1)
        end
        love.graphics.setColor(1, 1, 1, 1)
        Pix.print(Pix.fit(ability.name, w - 12, 1, 1), x + 6, y + 47, 1, { 1, 0.94, 0.48, 1 }, "center", w - 12, true)
        Pix.printWrapped(ability.desc, x + 8, y + 63, 1, { 0.88, 0.92, 1, 1 }, "center", w - 16, 4, true)
        if selected then Pix.print("SELECTED", x, y + 105, 1, { 0.48, 1, 0.62, 1 }, "center", w, true) end
      end
      M.MenuUI.navBar("LEFT/RIGHT: CHOOSE     ENTER: CONFIRM     ESC: BACK",
        "< BACK", function() love.keypressed("escape") end,
        "CONFIRM >", function() confirmPowerPicker() end)
    end)
  elseif state == "match" then
    love.graphics.setCanvas(canvas)
    love.graphics.clear(0.07, 0.09, 0.14)
    love.graphics.push()
    local shake = (cam.shakeT or 0) > 0 and (cam.shakePower or 0) * ((cam.shakeT or 0) / 0.42) or 0
    local shakeX = math.sin(tick * 91) * shake
    local shakeY = math.cos(tick * 113) * shake * 0.72
    local zoom = (cam.zoom or 1) + (cam.impact or 0)
    love.graphics.translate(VW / 2, VH / 2)
    love.graphics.scale(zoom, zoom)
    love.graphics.translate(-VW / 2 - math.floor(cam.x) + shakeX, -VH / 2 - math.floor(cam.y) + shakeY)
    local rv = replay.active and replay:view(match) or nil
    Render.drawWorld(rv or match, actors, match.time, cam.x, cam.y, VW, VH)
    love.graphics.pop()
    -- Draw crisp 16-bit pixel broadcast HUD, 15s intro show, replay overlay & full-time result!
    if not paused then
      if match.phase == "intro" then
        Hud.drawIntroPix(match, Stadium.themes[match.themeIndex].name, VW, VH, tick)
      else
        Hud.drawBroadcastPix(match, VW, VH, replay, tick)
        if match.freezeRemaining > 0 then
          Pix.box(VW / 2 - 72, 34, 144, 16, { 0.08, 0.22, 0.32, 0.94 }, { 0.35, 0.85, 1, 1 })
          Pix.print(("FROZEN %.1fs"):format(match.freezeRemaining), VW / 2 - 68, 39, 1, { 0.66, 0.94, 1, 1 }, "center", 136, true)
        end
        if comp.managerMode and not matchResult then
          local mw = 148
          local mx = math.floor((VW - mw) / 2)
          Pix.box(mx, 8, mw, 18, { 0.05, 0.08, 0.15, 0.92 }, { 0.30, 0.86, 0.62, 1 })
          Pix.print("<< SLOW", mx + 5, 14, 1, { 0.62, 0.88, 1, 1 }, "left", 48)
          Pix.print((comp.simSpeed or 1) .. "X", mx, 14, 1, { 1, 0.94, 0.30, 1 }, "center", mw, true)
          Pix.print("FWD >>", mx + mw - 53, 14, 1, { 0.48, 0.98, 0.64, 1 }, "right", 48)
        end
        if matchResult then
          if (matchResult.celeT or 0) < 2.2 then
            local msg = matchResult.winner and (matchResult.winner.name:upper() .. " CELEBRATE VICTORY!") or "FULL TIME · MATCH DRAWN"
            local bw = math.min(VW - 36, math.max(196, Pix.width(msg, 1) + 28))
            local bx = math.floor((VW - bw) / 2)
            Pix.box(bx, VH - 42, bw, 22, { 0.05, 0.08, 0.16, 0.90 }, { 1, 0.86, 0.24, 1 })
            Pix.print(Pix.fit(msg, bw - 12, 1, 1), bx + 6, VH - 35, 1, { 1, 0.94, 0.38, 1 }, "center", bw - 12, true)
            if comp.wcMode and comp.wc and comp.wc:simPending() then
              local done, tot = comp.wc:simProgress()
              Pix.print(("UPDATING MATCHES %d/%d..."):format(done, tot), 0, VH - 16, 1, { 0.72, 0.90, 1, 1 }, "center", VW, true)
            end
          else
            Hud.drawMatchResultPix(match, current, matchResult, user, VW, VH)
          end
        end
      end
    end
    love.graphics.setCanvas()
    love.graphics.clear(0.04, 0.07, 0.13)
    love.graphics.setColor(1, 1, 1, 1)
    if Touch.mobile then
      local sw, sh = love.graphics.getDimensions()
      love.graphics.draw(canvas, 0, 0, 0, sw / VW, sh / VH)
    else
      local ox, oy, s = canvasRect(VW, VH)
      love.graphics.draw(canvas, ox, oy, 0, s, s)
    end
    drawHUD()
    if not comp.managerMode and not paused and not matchResult and not replay.active and match.phase ~= "intro" then Touch.draw(match) end
  elseif state == "training_menu" then
    drawUiCanvas(function()
      local prog = M.Training.loadProgress()
      M.TrainingUI.drawMenu(prog, UW, UH, M.MenuUI,
        function() comp.startTraining("tutorial", M.Training.nextIncompleteIndex(prog)) end,
        function() state = "training_lessons" end,
        function() comp.startTraining("freeroam", 1) end,
        function() state = "title" end)
    end)
  elseif state == "training_lessons" then
    drawUiCanvas(function()
      local prog = M.Training.loadProgress()
      M.TrainingUI.drawLessons(prog, UW, UH, M.MenuUI,
        function(idx) comp.startTraining("tutorial", idx) end,
        function() state = "training_menu" end)
    end)
  elseif state == "training_done" then
    drawUiCanvas(function()
      local prog = M.Training.loadProgress()
      M.TrainingUI.drawDone(prog, UW, UH, M.MenuUI,
        function() comp.startTraining("freeroam", 1) end,
        function() state = "training_lessons" end,
        function() state = "title" end)
    end)
  elseif state == "training_play" and comp.training then
    local sess = comp.training
    local tm = sess.match
    love.graphics.setCanvas(canvas)
    love.graphics.clear(0.07, 0.09, 0.14)
    love.graphics.push()
    love.graphics.translate(-math.floor(cam.x), -math.floor(cam.y))
    Render.drawWorld(tm, actors, tm.time, cam.x, cam.y, VW, VH)
    love.graphics.pop()
    M.TrainingUI.drawOverlay(sess, VW, VH, tick,
      function() Touch.highlightBtn = nil; Touch.reset(); state = "training_menu" end,
      function() Touch.highlightBtn = nil; Touch.reset(); state = "training_done" end)
    love.graphics.setCanvas()
    love.graphics.clear(0.04, 0.07, 0.13)
    love.graphics.setColor(1, 1, 1, 1)
    if Touch.mobile then
      local sw, sh = love.graphics.getDimensions()
      love.graphics.draw(canvas, 0, 0, 0, sw / VW, sh / VH)
    else
      local ox, oy, s = canvasRect(VW, VH)
      love.graphics.draw(canvas, ox, oy, 0, s, s)
    end
    Touch.draw(tm)
  elseif state == "out" then
    drawUiCanvas(function()
      Pix.ditherBg(UW, UH)
      Pix.arcadeTitle("ELIMINATED", 0, 74, 3, "center", UW, { 1, 0.52, 0.42, 1 }, { 0.85, 0.14, 0.18, 1 })
      Pix.print("BETTER LUCK NEXT CUP", 0, 126, 1, { 0.92, 0.96, 1, 1 }, "center", UW, true)
      M.MenuUI.navBar("PRESS ENTER FOR MENU", nil, nil, "CONTINUE >", function() love.keypressed("return") end)
    end)
  elseif state == "champion" then
    drawUiCanvas(function()
      M.TrophyUI.draw({
        champion = champion,
        title = comp.trophyTitle or "CHAMPIONS!",
        subtitle = comp.trophySub or "CHAMPIONSHIP WINNERS",
        style = comp.trophyStyle or "cup",
      }, tick, UW, UH, drawTeamSprite, function()
        M.MenuUI.navBar("PRESS ENTER TO CONTINUE", nil, nil, "CONTINUE >", function() love.keypressed("return") end)
      end)
    end)
  end
end
