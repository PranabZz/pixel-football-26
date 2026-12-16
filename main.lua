-- PIXEL CUP 8 — arcade pixel football, 8-team knockout cup.
-- Move: Arrow keys   Sprint: Shift   Switch: Q/C   Powerup: Space   Pause: P
-- On ball:  S pass | Ctrl+S lob pass | D lob | Hold/release X through ball | A shoot | Ctrl+A lob shot
-- Off ball: S press | D slide tackle | A standing tackle | X GK rush out
local E        = require("engine")
local Kits     = require("src.data.kits")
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
  SquadUI    = require("src.ui.squad_ui"),
  Roster     = require("src.data.roster"),
  TitleUI    = require("src.ui.title_ui"),
  TeamSelectUI = require("src.ui.team_select_ui"),
  KitSelectUI  = require("src.ui.kit_select_ui"),
  TeamSel      = require("src.ui.team_selection"),
  Kit        = require("src.ui.kit"),
  PowerProg    = require("src.gameplay.abilities.powers.progression"),
  PowerProfile = require("src.data.power_profile"),
  Career       = require("src.career.career"),
  CareerUI     = require("src.ui.career_ui"),
  LanUI        = require("src.ui.lan_ui"),
  Anim         = require("src.ui.anim"),
  UI           = require("src.ui.components"),
  PowerLabUI   = require("src.ui.power_lab_ui"),
  ProgressionUI = require("src.ui.progression_ui"),
  ProfileUI    = require("src.ui.profile_ui"),
  SettingsUI   = require("src.ui.settings_ui"),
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
local Cine         = require("src.presentation.cinematics.power_cinematic")
local Moments      = require("src.presentation.cinematics.match_moments")
local moment       = nil   -- active red-card sequence (presentation; holds the sim briefly)
local powerCine    = nil   -- active power-up activation cinematic (presentation; holds the sim until the strike)
local dev          = { on = false, slow = false }   -- DEV MODE (F1). See .claude/skills/dev-tools
local devTapCount, devTapT = 0, 0                   -- Deliberate 5-tap unlock on PIXEL TV badge for Mobile Controls Preview

local VW, VH   = 640, 360            -- low-res pixel canvas (exact 2x at 720p, 3x at 1080p)
local HALF     = 60                  -- seconds per half (match is shown as 90')
local MATCH_ANIMS = {
  "idle", "run", "dribble", "pass", "lob", "kick", "header", "bicycle", "slide", "stand_tackle",
  "celebrate", "celebrate_siuuu", "celebrate_slide", "celebrate_airplane", "celebrate_backflip", "celebrate_cold",
  "sad", "keeper_dive",
  "skill_stepover", "skill_feint", "skill_roll", "skill_dragback", "skill_turn", "skill_knock",
}
local NUMBERS  = { 1, 2, 4, 5, 3, 7, 6, 8, 11, 9, 10 }

local state, prevState, jobs, jobTotal, afterJobs = "boot", "title", {}, 0, nil
local cache, fonts = {}, {}
local ev = {}
local sel, diffIdx, themeIdx, pauseSel, titleSel, user = 1, 2, 1, 1, 1, nil
local kickoffStage, kickoffUser, kickoffOpponent, kickoffMode, kickoffDrawIdx = nil, nil, nil, false, 1
-- Squad / player-profile screens: which team, cursor row, attribute tab, where BACK returns.
local squadView = { team = nil, cursor = 1, group = 1, back = "kickoff", opp = nil }
-- Main menu: 1 = PLAY hero card, 2..7 = grid (2 columns x 3 rows).
local comp = {
  kickoffHalfIdx = 1,
  leagueMode = false, league = nil, leagueTab = 1, leagueWeekView = 1,
  wcMode = false, wc = nil, wcTab = 1, wcGroupView = 1,
  wcCfg = { size = 32, nationIdx = 1, halfIdx = 1, diffIdx = 2 }, wcSel = 1,
  contIdx = 1, nationSel = 1, query = "", searching = false,
  managerMode = false, simSpeed = 1,
  playStyleSel = 1, pendingStyle = nil,
  weatherIdx = 1, venueIdx = 1, stadiumIdx = 7, lightIdx = 1, envSection = 1, pendingEnv = nil,
  leagueCfg = { size = 8, playMode = "player", teamIdx = 1, halfIdx = 1, diffIdx = 2 },
  leagueSetupSel = 1,
}
local subFocus, subCursor, subOutSlot, subBenchIndex, subStep, subMessage = 1, 2, nil, 1, 1, ""
local pendingPowerMatch, powerPickIdx = nil, 1
local settingsSel = 1
local kitContext, selectedKits, kitRow, kitMessage = nil, nil, 1, ""
local POWER_ABILITIES = {
  { id = "power_kick",   name = "POWER SHOT",   desc = "Build 5 passes, then a rising rocket. Levels up as you play. 2 uses; keepers can save it." },
  { id = "spinner_shot", name = "SPINNER SHOT", desc = "Whip an extreme banana-curve strike into the top corner. One use." },
  { id = "freezer",      name = "FREEZER",      desc = "Freeze the full opposing team, including its keeper, for 15 seconds." },
}
local match, actors, cam, paused, canvas, uiCanvas = nil, nil, { x = 0, y = 0, shakeT = 0, shakePower = 0, impact = 0, goalSequence = 0 }, false, nil, nil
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
  local sq = team.squad and team.squad[slot]
  if slot == 1 or (sq and sq.role == "GK") then   -- starting and substitute keepers wear the keeper kit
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


---------------------------------------------------------------- match setup

local function currentKickoffPool()
  local tab = M.WorldUI.CONT_TABS[comp.contIdx] or M.WorldUI.CONT_TABS[1]
  return M.TeamSelectUI.filter(M.Nations.byContinent(tab.id), comp.query)
end

-- Match rules for the mode (src/competitions/match_format.lua): read by the setup screen and prepareMatch.
function M.matchFormat(isKickoff, isLeague, isWC, isCareer)
  return require("src.competitions.match_format").of({
    kickoff = isKickoff, league = isLeague and comp.league or nil, wc = isWC and comp.wc or nil,
    career = isCareer and comp.career or nil,
    halfSecs = Match.HALF_OPTIONS[comp.kickoffHalfIdx] and Match.HALF_OPTIONS[comp.kickoffHalfIdx].secs,
    drawRule = Match.DRAW_RULE_KEYS[kickoffDrawIdx], diffKey = Match.DIFF_KEYS[diffIdx], defaultHalf = HALF,
  })
end

local function prepareMatch(m, isKickoff, ability, chosenKits, isLeague, isWC, isCareer)
  powerCine, moment, M.subNotice = nil, nil, nil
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
    local fmt = M.matchFormat(isKickoff, isLeague, isWC, isCareer)
    local halfSecs, drawRule, diffKey, roundName, knockout = fmt.halfSecs, fmt.drawRule, fmt.diffKey, fmt.roundName, fmt.knockout
    if M.pvp then halfSecs, drawRule, diffKey, knockout = M.pvp.half, "draw", "normal", false end
    local isMgr = (isLeague and comp.league and comp.league.playMode == "manager") and true or false
    local wKey = M.Env.WEATHER_KEYS[comp.weatherIdx] or "sunny"
    local vKey = M.Env.VENUE_KEYS[comp.venueIdx] or "packed_stadium"
    local sKey = M.Env.STADIUM_KEYS[comp.stadiumIdx] or "global_crown"
    local stadInfo = M.Env.STADIUMS and M.Env.STADIUMS[sKey]
    local stadName = (stadInfo and stadInfo.name) or "NATIONAL ARENA"
    local bcOpts = { compId = "friendly", stage = M.pvp and "LOCAL PVP" or "INTERNATIONAL FRIENDLY", stadiumName = stadName }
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
    elseif isCareer and comp.career then
      local c = comp.career
      local hRank, hRow = c:position(m.homeId)
      local aRank, aRow = c:position(m.awayId)
      bcOpts = { compId = "career", compName = c:userLeague().name, stage = fmt.roundName,
        homeRank = hRank, homePts = hRow.pts, awayRank = aRank, awayPts = aRow.pts, stadiumName = stadName }
    end
    -- Arcade powers: World Cup (once unlocked), Club Career and Kick-Off. AI always gets its loadout; the
    -- human's slots come from the saved Power Lab loadout. Kick-Off friendlies earn no power XP.
    local powers, persona
    if isWC and comp.wc and comp.wc:powersUnlocked() and not isMgr then powers, persona, ability = M.careerPowers(a, b, diffKey) end
    if isCareer or (isKickoff and not isMgr and not M.pvp) then powers, persona, ability = M.careerPowers(a, b, diffKey) end
    match = Match.new(a, b, {
      powers = powers, powerPersona = persona,
      humans = isMgr and 0 or ((M.pvp and M.pvp.role == "host") and 2 or 1), half = halfSecs, knockout = knockout,
      drawRule = drawRule,
      kickoff = math.random(2),
      difficulty = diffKey, powerups = false, selectedAbility = isMgr and nil or ability,
      weather = wKey, venue = vKey,
      intro = not M.pvp, roundName = roundName,
      broadcast = M.Broadcast.buildMeta(bcOpts),
    })
    match.stadiumId = sKey
    match.kitSelection, match.refereeKit = chosenKits, chosenKits.referee
    M.Commentary.resetMatch()
    if Audio.Crowd then Audio.Crowd.resetMatch() end
    cam.goalSequence, cam.shakeT, cam.shakePower, cam.impact, cam.powerKick = 0, 0, 0, 0, nil
    cam.lateTension = false
    Render.build(match, M.Env.getStadium(sKey).themeIdx or themeIdx, vKey, wKey, sKey, M.Env.LIGHTING_KEYS[comp.lightIdx] or "day")
    replay:reset()
    M.director, M.dirScale = M.Director.new(match), 1
    Touch.reset()
    cam.x, cam.y = -60, -40
    matchResult, paused, pauseSel = nil, false, 1
    kickoffMode = isKickoff or false
    comp.leagueMode = isLeague or false
    comp.wcMode = isWC or false
    comp.careerMode = isCareer or false
    comp.managerMode = isMgr
    comp.simSpeed = 1
    state = "match"
  end
  state = "loading"
end

-- Leave a training session: save its stats, back to the section list it came from.
comp.leaveTraining = function()
  if comp.training then M.Training.endSession(comp.training) end
  Touch.highlightBtn = nil; Touch.reset()
  state = comp.trainSection and "training_list" or "training_menu"
end
comp.trainingCallbacks = {
  exit = function() comp.leaveTraining() end,
  done = function() comp.trainSection = "academy"; comp.leaveTraining() end,
}

-- mode: "tutorial" (arg = lesson index) | "game" (arg = game id) | "drill" (arg = drill id, level) | "freeroam" (arg = preset id)
comp.startTraining = function(mode, arg, level)
  local a = M.Nations.all()[1]
  local b = M.Nations.all()[2]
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
    comp.training = M.Training.createSession(mode, { teamA = a, teamB = b, level = level,
      lessonIdx = (mode == "tutorial") and arg or nil, gameId = (mode == "game") and arg or nil,
      drillId = (mode == "drill") and arg or nil, scenarioId = (mode == "freeroam") and arg or nil })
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

local beginKitSelection
-- World Cup picker: only once the saved tournament says the user has scored > 10 goals (Kick-Off / Career use the Power Lab loadout directly).
local function openPowerPicker(m, isKickoff, isLeague, isWC)
  if isKickoff and kickoffUser then
    local home, away = {}, {}
    for k, v in pairs(kickoffUser) do home[k] = v end
    for k, v in pairs(kickoffOpponent) do away[k] = v end
    user, themeIdx = home, Stadium.themeFor(kickoffUser)
    m = { a = home, b = away }
  end
  local req = { match = m, kickoff = isKickoff, league = isLeague, wc = isWC }
  if isWC and comp.wcMode and comp.wc and comp.wc:powersUnlocked() then
    pendingPowerMatch, powerPickIdx, state = req, 1, "powerpicker"
  else
    pendingPowerMatch = req
    beginKitSelection(req, nil)
  end
end

function beginKitSelection(req, ability)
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
  if kitRow == 1 then choice.home = (choice.home - 1 + dir) % 3 + 1
  elseif kitRow == 2 then choice.away = (choice.away - 1 + dir) % 3 + 1
  elseif kitRow == 3 then choice.gkHome = (choice.gkHome - 1 + dir) % #Kits.keeperOptions + 1
  elseif kitRow == 4 then choice.gkAway = (choice.gkAway - 1 + dir) % #Kits.keeperOptions + 1 end
  selectedKits = Kits.select(kitContext.a, kitContext.b, choice)
  kitMessage = Kits.valid(selectedKits) and "" or "COLOURS CLASH — TRY A DIFFERENT KIT"
end

-- Kit preview sprite (idle only, cached): the same playerCfg the match bakes, so the preview IS the match kit.
M.kitPreviewCache = {}
function M.kitPreviewActor(team, kit, isGK)
  local key = table.concat({ team.id or team.name, kit.jersey, kit.jersey2 or "", kit.shorts or "", kit.socks or "",
    kit.jerseyStyle or "", isGK and "gk" or "f" }, "|")
  local a = M.kitPreviewCache[key]
  if not a then
    a = E.bake(playerCfg(team, kit, isGK and 1 or 10, kit), "football", { "idle" })
    M.kitPreviewCache[key] = a
  end
  return a
end

-- Power Lab sprite for one squad player (same look as in the match: playerCfg by squad slot).
function M.specialistActor(team, slot)
  local key = "spec|" .. (team.id or 0) .. "|" .. slot
  local a = M.kitPreviewCache[key]
  if not a then
    a = E.bake(playerCfg(team, team.home, slot, team.home), "football", { "idle" })   -- specialists are never keepers
    M.kitPreviewCache[key] = a
  end
  return a
end

-- Power Lab: every nation plus the Club Career club (if a career exists), opening on the last team played.
function M.openPowerLab()
  local teams = {}
  local c = comp.career or (M.Career.hasSave() and M.Career.load() or nil)
  if c and c.club then teams[#teams + 1] = c:team(c.club.id) end
  for _, t in ipairs(M.Nations.all()) do teams[#teams + 1] = t end
  M.PowerLabUI.open(teams, M.PowerProfile.get().lastTeam or (teams[1] and teams[1].id), M.specialistActor)
end

local function confirmPowerPicker()
  if not pendingPowerMatch then return end
  beginKitSelection(pendingPowerMatch, POWER_ABILITIES[powerPickIdx].id)
end

-- MATCH SETUP rows. Friendlies also expose length / difficulty / draw rule (competitions fix those in their setup).
local function envRows()
  local pe = comp.pendingEnv
  local E = M.Env
  local rows = {
    { id = "stadium", label = "STADIUM", value = E.getStadium(E.STADIUM_KEYS[comp.stadiumIdx]).name },
    { id = "venue",   label = "VENUE",   value = E.getVenue(E.VENUE_KEYS[comp.venueIdx]).short or "" },
    { id = "weather", label = "WEATHER", value = E.getWeather(E.WEATHER_KEYS[comp.weatherIdx]).name },
    { id = "light",   label = "TIME", value = E.getLighting(E.LIGHTING_KEYS[comp.lightIdx]).name },
  }
  if pe and pe.req.kickoff then
    rows[#rows + 1] = { id = "length", label = "HALVES",
      value = (Match.HALF_OPTIONS[comp.kickoffHalfIdx] or Match.HALF_OPTIONS[1]).lbl or "" }
    rows[#rows + 1] = { id = "difficulty", label = "LEVEL", value = Match.DIFFICULTIES[Match.DIFF_KEYS[diffIdx]].name:upper() }
    rows[#rows + 1] = { id = "draw", label = "IF DRAWN", value = Match.DRAW_RULES[Match.DRAW_RULE_KEYS[kickoffDrawIdx]].name:upper() }
  end
  return rows
end

local function stepEnvRow(id, dir)
  local E = M.Env
  local function cyc(v, n) return (v - 1 + dir) % n + 1 end
  if id == "stadium" then comp.stadiumIdx = cyc(comp.stadiumIdx, #E.STADIUM_KEYS)
  elseif id == "venue" then comp.venueIdx = cyc(comp.venueIdx, #E.VENUE_KEYS)
  elseif id == "weather" then comp.weatherIdx = cyc(comp.weatherIdx, #E.WEATHER_KEYS)
  elseif id == "light" then comp.lightIdx = cyc(comp.lightIdx, #E.LIGHTING_KEYS)
  elseif id == "length" then comp.kickoffHalfIdx = cyc(comp.kickoffHalfIdx, #Match.HALF_OPTIONS)
  elseif id == "difficulty" then diffIdx = cyc(diffIdx, #Match.DIFF_KEYS)
  elseif id == "draw" then kickoffDrawIdx = cyc(kickoffDrawIdx, #Match.DRAW_RULE_KEYS) end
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
  comp.weatherIdx, comp.venueIdx, comp.stadiumIdx, comp.lightIdx = roll.wIdx, roll.vIdx, roll.sIdx, roll.lIdx
  if ctx.request and ctx.request.career then   -- career: the home club's own stadium
    local home = comp.career:record(ctx.request.match.homeId)
    for i, key in ipairs(M.Env.STADIUM_KEYS) do if home and key == home.stadium then comp.stadiumIdx = i end end
  end
  comp.pendingEnv = { req = ctx.request, ability = ctx.ability, kits = selectedKits }
  comp.envSection = 1
  state = "envselect"
end

local function finishMatch()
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
    winner, pens = require("src.competitions.bracket").penalties(current.a, current.b), true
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
    M.recordWorldCupPowers(m, ga, gb)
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
  elseif comp.careerMode and comp.career then
    M.recordCareerResult(m, ga, gb)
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


-- Kick-Off team picking: rules live in src/ui/team_selection.lua; main keeps the three variables.
function M.pickKickoffTeam(t)
  local st = M.TeamSel.pick({ user = kickoffUser, opp = kickoffOpponent, side = kickoffStage }, t)
  kickoffUser, kickoffOpponent, kickoffStage = st.user, st.opp, st.side
end

-- CONFIRM TEAMS (openPowerPicker copies both teams, so a mirror match is safe).
function M.confirmKickoffTeams()
  if not M.TeamSel.canConfirm({ user = kickoffUser, opp = kickoffOpponent }) then return false end
  openPowerPicker({ a = kickoffUser, b = kickoffOpponent }, true)
  return true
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

-- Player database lives in LÖVE's save folder (players_db.lua); see src/data/db/store.lua.
local loveFs = {
  read = function(name) if love.filesystem.getInfo(name) then return love.filesystem.read(name) end end,
  write = function(name, data) return love.filesystem.write(name, data) end,
}

function love.load(args)
  love.graphics.setDefaultFilter("nearest", "nearest")
  local store = M.Roster.boot(loveFs)
  for _, w in ipairs(store.warnings) do print("[player db] " .. w) end
  Touch.init()
  M.SkillInput.load()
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
  math.randomseed(os.time())
  Audio.init()
  local savedW, savedV, savedS, savedL = M.Env.load()
  for i, k in ipairs(M.Env.LIGHTING_KEYS) do if k == savedL then comp.lightIdx = i end end
  for i, k in ipairs(M.Env.WEATHER_KEYS) do if k == savedW then comp.weatherIdx = i end end
  for i, k in ipairs(M.Env.VENUE_KEYS) do if k == savedV then comp.venueIdx = i end end
  for i, k in ipairs(M.Env.STADIUM_KEYS) do if k == savedS then comp.stadiumIdx = i end end
  for _, a in ipairs(args or {}) do
    if a == "--dev" then DevLab.init(fonts); state = "devlab"; return end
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

function love.keypressed(k, _, isrepeat)
  if (k == "lshift" or k == "rshift") and not isrepeat and not paused and (state == "match" or state == "training_play")
    and M.SkillInput.tap("keyboard", love.timer.getTime()) then
    ev.skill = "keyboard"
  end
  if devKey(k) then return end
  if state == "devlab" then
    if k == "escape" then toggleDevLab() else DevLab.keypressed(k) end
    return
  end
  if state == "touch_preview" then
    if TouchPreview.keypressed(k) == "exit" then state = prevState or "title" end
    return
  end
  if M.careerKey(k) then return end
  if state == "lan" then
    if M.LanUI.key(k) == "back" then M.LanUI.close(); state = "title" end
    return
  end
  if state == "mgmt" then
    if k == "escape" then state = prevState or "title"
    else Hud.mgmtKey(k, user, (prevState == "match") and match or nil) end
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
      pendingPowerMatch = nil; state = fromLeague and "league" or (fromKickoff and "kickoff" or "title")
    elseif k == "left" or k == "up" then powerPickIdx = (powerPickIdx - 2) % #POWER_ABILITIES + 1
    elseif k == "right" or k == "down" then powerPickIdx = powerPickIdx % #POWER_ABILITIES + 1
    elseif k == "return" or k == "kpenter" or k == "space" then confirmPowerPicker() end
    return
  end
  if state == "kitselect" then
    if k == "escape" then
      kitContext = nil
      if state == "kitselect" and pendingPowerMatch and pendingPowerMatch.wc and comp.wc and comp.wc:powersUnlocked() then
        state = "powerpicker"
      else
        local r = pendingPowerMatch
        pendingPowerMatch = nil
        state = (r and r.league) and "league" or ((r and r.wc) and "worldcup" or ((r and r.kickoff) and "kickoff"
          or ((r and r.career) and "career" or "title")))
      end
    elseif k == "up" or k == "down" then kitRow = ({ 3, 4, 1, 2 })[kitRow]          -- outfield <-> keeper
    elseif k == "tab" then kitRow = ({ 2, 1, 4, 3 })[kitRow]                         -- your team <-> opponent
    elseif k == "a" then selectedKits = Kits.select(kitContext.a, kitContext.b); kitMessage = ""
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
      comp.weatherIdx, comp.venueIdx, comp.stadiumIdx, comp.lightIdx = roll.wIdx, roll.vIdx, roll.sIdx, roll.lIdx
    elseif k == "up" or k == "down" or k == "tab" then
      local n = #envRows()
      comp.envSection = (comp.envSection - 1 + (k == "up" and -1 or 1)) % n + 1
    elseif k == "left" or k == "right" then
      local row = envRows()[comp.envSection]
      if row then stepEnvRow(row.id, (k == "right") and 1 or -1) end
    elseif k == "return" or k == "kpenter" or k == "space" then
      local pe = comp.pendingEnv
      if pe then
        M.Env.save(M.Env.WEATHER_KEYS[comp.weatherIdx], M.Env.VENUE_KEYS[comp.venueIdx], M.Env.STADIUM_KEYS[comp.stadiumIdx], M.Env.LIGHTING_KEYS[comp.lightIdx])
        if pe.req.league then
          comp.pendingStyle = pe
          comp.playStyleSel = (comp.league and comp.league.playMode == "manager") and 2 or 1
          state = "playstyle"
        else
          comp.pendingEnv, pendingPowerMatch, kitContext = nil, nil, nil
          prepareMatch(pe.req.match, pe.req.kickoff, pe.ability, pe.kits, false, pe.req.wc, pe.req.career)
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
    elseif k == "up" then settingsSel = (settingsSel - 2) % 10 + 1
    elseif k == "down" then settingsSel = settingsSel % 10 + 1
    elseif k == "left" or k == "right" then
      local dir = (k == "right") and 0.1 or -0.1
      local key = ({ "master", "music", "crowd", "ball", "referee", "players", "commentary" })[settingsSel]
      if key then Audio.adjust(key, dir)
      elseif settingsSel == 8 then
        local vk = M.Commentary.VOICE_KEYS
        local cur = 1
        for i, v in ipairs(vk) do if v == Audio.commentaryVoice then cur = i end end
        Audio.set("commentaryVoice", vk[((cur - 1 + (k == "right" and 1 or -1)) % #vk) + 1])
      elseif settingsSel == 10 then
        local qk, cur = M.Env.CROWD_DETAILS, 1
        for i, v in ipairs(qk) do if v == M.Env.crowdDetail then cur = i end end
        M.Env.setCrowdDetail(qk[((cur - 1 + (k == "right" and 1 or -1)) % #qk) + 1])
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
  if state == "kickoff" and k == "escape" then
    -- Esc unwinds one level: search -> filter -> opponent step -> team step -> main menu
    if comp.searching then comp.searching = false; love.keyboard.setTextInput(false)
    elseif comp.query ~= "" then comp.query, comp.nationSel = "", 1
    else state = "title" end
    return
  end
  if k == "escape" then
    if state == "match" and M.pvp then M.pvpLeave()
    elseif state == "match" then
      if paused then M.pauseAction(M.PauseMenu.key(match, "escape", M.pauseCtx())) else paused = true; pauseSel = 1 end
    elseif state == "training_list" then state = "training_menu"
    elseif state == "training_play" then comp.leaveTraining()
    elseif state == "training_menu" then Touch.highlightBtn = nil; state = "title"
    elseif state == "title" then love.event.quit()
    elseif state == "profile" then state = "squad"
    elseif state == "squad" then state = squadView.back
    else state = "title" end
    return
  end
  local go = (k == "return" or k == "kpenter" or k == "space")
  if state == "title" and (k == "up" or k == "down" or k == "left" or k == "right") then
    titleSel = M.TitleUI.move(titleSel, k)
  elseif state == "title" and go then
    local id = M.TitleUI.ITEMS[titleSel].id
    -- A saved World Cup / League opens setup on its RESUME row, so ENTER continues where you left off.
    if id == "wc" then comp.wcSel = M.WC.hasSave() and 6 or 1; state = "worldcup_setup"
    elseif id == "lg" then comp.leagueSetupSel = M.League.hasSave() and 7 or 1; state = "league_setup"
    elseif id == "ko" then kickoffStage, comp.contIdx, comp.nationSel, comp.query = "team", 1, 1, ""; state = "kickoff"
    elseif id == "tr" then M.TrainingUI.sel = 1; state = "training_menu"
    elseif id == "cc" then M.openCareer()
    elseif id == "pvp" then M.openLan()
    elseif id == "powers" then M.openPowerLab(); state = "power_lab"
    elseif id == "progression" then state = "progression"
    elseif id == "profile" then state = "user_profile"
    elseif id == "dev" then toggleDevLab()
    else settingsSel = 1; state = "settings" end
  elseif state == "power_lab" then
    if M.PowerLabUI.key(k) == "back" then state = "title" end
  elseif state == "progression" then
    if M.ProgressionUI.key(k) == "back" then state = "title" end
  elseif state == "user_profile" then
    if M.ProfileUI.key(k) == "back" then state = "title" end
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
          comp.wcTab = (loaded.stage == "over") and 6 or 1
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
    local maxTab = M.WorldUI.wcTabCount(wc)
    local num = tonumber(k)
    if k == "tab" then comp.wcTab = comp.wcTab % maxTab + 1
    elseif num and num >= 1 and num <= maxTab then comp.wcTab = num
    elseif k == "left" then
      if comp.wcTab == 2 then comp.wcGroupView = (comp.wcGroupView - 2) % #wc.groups + 1
      else comp.wcTab = (comp.wcTab - 2) % maxTab + 1 end
    elseif k == "right" then
      if comp.wcTab == 2 then comp.wcGroupView = comp.wcGroupView % #wc.groups + 1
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
          if wc.stage == "over" then comp.wcTab = 6 end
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
      local n = M.WorldUI.wcTabCount(comp.wc)
      comp.wcTab = math.max(1, math.min(n, math.floor((ux - 8) / ((UW - 16) / n)) + 1))
    elseif comp.wcTab == 2 and uy >= 40 and uy <= 58 then
      if ux < UW / 2 then love.keypressed("left") else love.keypressed("right") end
    else
      love.keypressed("return")
    end
  elseif state == "league_setup" then
    local hasSave = M.League.hasSave()
    local maxRow = hasSave and 7 or 6
    local lc = comp.leagueCfg
    local pool = M.Nations.all()
    if k == "up" then comp.leagueSetupSel = (comp.leagueSetupSel - 2) % maxRow + 1
    elseif k == "down" then comp.leagueSetupSel = comp.leagueSetupSel % maxRow + 1
    elseif k == "left" or k == "right" then
      local dir = (k == "right") and 1 or -1
      if comp.leagueSetupSel == 1 then
        local sizes = { 8, 16, 20 }
        local ci = 1
        for i, n in ipairs(sizes) do if n == (lc.size or 8) then ci = i; break end end
        lc.size, lc.teamIdx = sizes[(ci - 1 + dir) % #sizes + 1], 1
      elseif comp.leagueSetupSel == 2 then lc.playMode = (lc.playMode == "manager") and "player" or "manager"
      elseif comp.leagueSetupSel == 3 then lc.teamIdx = (lc.teamIdx - 1 + dir) % #pool + 1
      elseif comp.leagueSetupSel == 4 then lc.halfIdx = (lc.halfIdx - 1 + dir) % #Match.HALF_OPTIONS + 1
      elseif comp.leagueSetupSel == 5 then lc.diffIdx = (lc.diffIdx - 1 + dir) % #Match.DIFF_KEYS + 1 end
    elseif k == "r" or k == "x" then
      lc.teamIdx = math.random(#pool)
    elseif go then
      if hasSave and comp.leagueSetupSel == 7 then
        local loaded = M.League.load(M.Nations.all())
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
          size = lc.size or 8,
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
  elseif state == "kickoff" then
    local pool = currentKickoffPool()
    local cols = M.TeamSelectUI.grid()
    local per = M.TeamSelectUI.perPage()
    if comp.searching then
      -- typing goes through love.textinput; only editing / leaving keys are handled here
      if k == "backspace" then comp.query = comp.query:sub(1, -2); comp.nationSel = 1
      elseif go or k == "down" or k == "tab" then comp.searching = false; love.keyboard.setTextInput(false) end
      return
    end
    if #pool == 0 and not (k == "slash" or k == "/" or k == "tab") then
      if k == "backspace" then comp.query = "" end
      return
    end
    if k == "tab" then comp.contIdx = comp.contIdx % #M.WorldUI.CONT_TABS + 1; comp.nationSel = 1
    elseif k == "/" or k == "slash" then comp.searching = true; love.keyboard.setTextInput(true)
    elseif k == "backspace" then comp.query = ""; comp.nationSel = 1
    elseif k == "pagedown" then comp.nationSel = math.min(#pool, (math.floor((comp.nationSel - 1) / per) + 1) * per + 1)
    elseif k == "pageup" then comp.nationSel = math.max(1, (math.floor((comp.nationSel - 1) / per) - 1) * per + 1)
    elseif k == "left" then comp.nationSel = (comp.nationSel - 2) % #pool + 1
    elseif k == "right" then comp.nationSel = comp.nationSel % #pool + 1
    elseif k == "up" then comp.nationSel = (comp.nationSel - 1 - cols) % #pool + 1
    elseif k == "down" then comp.nationSel = (comp.nationSel - 1 + cols) % #pool + 1
    elseif k == "d" then diffIdx = diffIdx % #Match.DIFF_KEYS + 1
    elseif k == "r" then kickoffDrawIdx = kickoffDrawIdx % #Match.DRAW_RULE_KEYS + 1
    elseif k == "x" then
      comp.nationSel = math.random(#pool)
    elseif k == "h" then comp.kickoffHalfIdx = comp.kickoffHalfIdx % #Match.HALF_OPTIONS + 1
    elseif k == "i" then
      local t = pool[comp.nationSel] or pool[1]
      squadView.team, squadView.cursor, squadView.back = t, 1, "kickoff"
      squadView.opp = (kickoffStage == "opponent") and kickoffUser or nil
      state = "squad"
    elseif k == "s" then kickoffStage = (kickoffStage == "team") and "opponent" or "team"
    elseif k == "c" then M.confirmKickoffTeams()
    elseif go then M.pickKickoffTeam(pool[comp.nationSel] or pool[1]) end
  elseif state == "squad" and squadView.team then
    local n = #squadView.team.squad
    if k == "up" then squadView.cursor = (squadView.cursor - 2) % n + 1
    elseif k == "down" then squadView.cursor = squadView.cursor % n + 1
    elseif go then squadView.group = 1; state = "profile" end
  elseif state == "profile" and squadView.team then
    local n = #squadView.team.squad
    if k == "left" then squadView.group = (squadView.group - 2) % 6 + 1
    elseif k == "right" then squadView.group = squadView.group % 6 + 1
    elseif k == "up" then squadView.cursor = (squadView.cursor - 2) % n + 1
    elseif k == "down" then squadView.cursor = squadView.cursor % n + 1 end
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
    if k == "p" and not M.pvp then paused = not paused; Touch.reset(); if paused then pauseSel = 1 end; return end
    if paused then
      M.pauseAction(M.PauseMenu.key(match, k, M.pauseCtx()))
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
    if (k == "f" or k == "g" or k == "h") and not matchResult then
      if match.powers then ev.specialist = M.SPEC_KEYS[k] elseif k == "f" then ev.ability = true end
    end
    if k == "e" and not matchResult then ev.curve = true end     -- curled shot (touch: swipe down on SHOOT)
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
        comp.wcTab = 6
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
      else
        comp.wcTab = 1   -- back to the HUB: next match, record, power-ups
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
    elseif go and matchResult and comp.careerMode then
      state = "career"
    elseif go and matchResult and M.pvp then
      M.pvpEnd()
    elseif go and matchResult and kickoffMode then
      state = "kickoff_result"
    elseif go and matchResult then
      state = "title"
    end
  elseif (state == "training_menu" or state == "training_list") and M.TrainingUI.key(k) then
    return
  elseif state == "training_play" and comp.training then
    local sess = comp.training
    if M.TrainingUI.playKey(sess, k, comp.trainingCallbacks) then return end
    if k == "e" then ev.curve = true end
    if k == "s" then ev.passPressed = true end
    if k == "d" then ev.lob = true end
    if k == "a" then ev.shootPressed = true end
    if k == "q" or k == "c" then ev.switch = true end
  elseif state == "champion" and go then
    state = comp.trophyNext or "title"
    comp.trophyNext = nil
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
  local ux, uy
  if M.MenuUI.hdMode then
    ux, uy = M.UI.toLogical(x, y)
  else
    local ox, oy, s = canvasRect(UW, UH)
    ux, uy = (x - ox) / s, (y - oy) / s
  end
  if state == "title" then
    -- Deliberate hidden developer entry: 5 taps on top-left brand logo within 3s opens Mobile Controls Preview
    local lx, ly = M.MenuUI.hdMode and 380 or 190, M.MenuUI.hdMode and 115 or 64
    if ux <= lx and uy <= ly then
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
  -- Intro skip first: the menu button registry still holds the last setup screen's buttons during the intro
  if state == "match" and match and match.phase == "intro" then match:skipIntro(); M.Commentary.skipCurrent(); return end
  -- Shared mobile-first button registry handles all explicit < BACK, CONFIRM >, steppers & cards first!
  if M.MenuUI.tap(ux, uy) then return end
  if state == "worldcup_setup" then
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
      local n = M.WorldUI.wcTabCount(comp.wc)
      comp.wcTab = math.max(1, math.min(n, math.floor((ux - 8) / ((UW - 16) / n)) + 1))
    elseif comp.wcTab == 2 and uy >= 40 and uy <= 58 then
      if ux < UW / 2 then love.keypressed("left") else love.keypressed("right") end
    else
      love.keypressed("return")
    end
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
  elseif state == "playstyle" then
    if uy >= 60 and uy <= 198 then
      local picked = (ux < UW / 2) and 1 or 2
      if comp.playStyleSel == picked then love.keypressed("return") else comp.playStyleSel = picked end
    elseif uy > UH - 26 then love.keypressed("return") end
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
  elseif state == "match" and paused then
    M.pauseAction(M.PauseMenu.pointer(match, "press", ux, uy, M.pauseCtx()))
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
  elseif state == "champion" then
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
    if M.TrainingUI.handlePlayTap(x, y, sw, sh, Touch.mobile, ox, oy, s, VW, VH) then return end
    Touch.touchpressed(id, x, y)
  elseif state == "match" and not comp.managerMode and not paused and not matchResult and not replay.active and match and match.phase ~= "intro" then
    Touch.touchpressed(id, x, y)
  else
    handleMenuTap(x, y)
  end
end

function love.touchmoved(id, x, y)
  if state == "devlab" and DevLab.touchmoved then DevLab.touchmoved(id, x, y); return end
  if state == "match" and paused then M.pausePointer("move", x, y); return end
  if state == "touch_preview" then TouchPreview.touchmoved(id, x, y); return end
  if (state == "match" or state == "training_play") and not paused then Touch.touchmoved(id, x, y) end
end

function love.touchreleased(id, x, y)
  if state == "devlab" and DevLab.touchreleased then DevLab.touchreleased(id); return end
  if state == "match" and paused then M.pausePointer("release", x or 0, y or 0) end
  if state == "touch_preview" then TouchPreview.touchreleased(id); return end
  Touch.touchreleased(id)
end

-- Text entry (team search). Desktop keyboards and the mobile soft keyboard both arrive here.
function love.textinput(t)
  if state == "career_create" then M.CareerUI.textinput(t) end
  if state == "kickoff" and comp.searching then
    t = t:upper():gsub("[^%w ]", "")
    if #comp.query + #t <= 16 then comp.query, comp.nationSel = comp.query .. t, 1 end
  end
end

function love.mousepressed(x, y, btn, istouch)
  if istouch and Touch.enabled then return end   -- Android also sends touches as mouse presses: handle each tap once
  if state == "devlab" then DevLab.mousepressed(x, y, btn); return end
  if state == "touch_preview" and btn == 1 then
    if TouchPreview.touchpressed("mouse", x, y) == "exit" then state = prevState or "title" end
    return
  end
  if state == "training_play" and comp.training and btn == 1 then
    local sw, sh = love.graphics.getDimensions()
    local ox, oy, s = canvasRect(VW, VH)
    if M.TrainingUI.handlePlayTap(x, y, sw, sh, Touch.mobile, ox, oy, s, VW, VH) then return end
  end
  if btn ~= 1 then return end
  if (state == "match" or state == "training_play") and not paused and not matchResult then
    if Touch.enabled and not Touch.mobile then Touch.touchpressed("mouse", x, y) end
  else
    handleMenuTap(x, y)   -- menus: mouse clicks use the same hit rects as touch
  end
end

function love.mousemoved(x, y)
  if state == "devlab" and DevLab.mousemoved then DevLab.mousemoved(x, y); return end
  if state == "match" and paused and love.mouse.isDown(1) then M.pausePointer("move", x, y); return end
  if state == "touch_preview" and love.mouse.isDown(1) then TouchPreview.touchmoved("mouse", x, y); return end
  if Touch.enabled and not Touch.mobile and (state == "match" or state == "training_play") and not paused then Touch.touchmoved("mouse", x, y); return end
  if M.MenuUI.hdMode then
    local ux, uy = M.UI.toLogical(x, y)
    M.MenuUI.hover(ux, uy)
  else
    local ox, oy, s = canvasRect(UW, UH)
    M.MenuUI.hover((x - ox) / s, (y - oy) / s)
  end
end

function love.mousereleased(x, y, btn)
  if state == "devlab" then DevLab.mousereleased(x, y, btn); return end
  if state == "match" and paused and btn == 1 then M.pausePointer("release", x, y); return end
  if state == "touch_preview" and btn == 1 then TouchPreview.touchreleased("mouse"); return end
  if Touch.enabled and not Touch.mobile and btn == 1 then Touch.touchreleased("mouse") end
end

local function down(...) for _, k in ipairs{ ... } do if love.keyboard.isDown(k) or M.padHeld[k] then return true end end end

function love.update(dt)
  dt = math.min(dt, 1/30)
  if dev.on and dev.slow then dt = dt * 0.3 end
  tick = tick + dt
  M.Anim.update(dt)
  M.MenuUI.update(dt)
  if state == "lan" then M.LanUI.update() end
  if M.pvp then M.pvpService() end
  if paused and state == "match" and match then
    if not M.pauseOpen then M.PauseMenu.open(match); M.pauseOpen = true end
    M.PauseMenu.update(dt)
  else M.pauseOpen = false end
  Audio.update(dt, state, match, replay and replay.active or false)
  if state == "devlab" then DevLab.update(dt); return end
  if state == "touch_preview" then TouchPreview.update(dt); return end
  if state == "boot" or state == "loading" then runJobs(dt); return end
  if state == "training_play" and comp.training then
    local sess = comp.training
    local tm = sess.match
    local input = M.desktopInput(down)
    ev = {}
    local wantPause
    input, wantPause = Touch.consumeInput(input, tm)
    if wantPause then comp.leaveTraining(); return end
    local step = M.Training.currentStep(sess)
    Touch.highlightBtn = (step and sess.phase == "play") and step.btn or nil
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
      M.clampCam(cam, VW, VH)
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
    local input = M.desktopInput(down)
    input.power, input.ability, input.specialist = ev.power, ev.ability, ev.specialist
    ev = {}
    local wantPause
    input, wantPause = Touch.consumeInput(input, match)
    if wantPause then if M.pvp then return M.pvpLeave() end paused = not paused; Touch.reset(); pauseSel = 1; return end
    -- Power-up cinematic: only when the ability WOULD fire (same check as activateAbility), else the match
    -- handles the press as before (shows "keep possession" / "5 passes" messages).
    if not powerCine and input.specialist then powerCine = M.specialistCine(match, input) end
    if not powerCine and input.ability and match.phase == "play" and not match:abilityBlocked() then
      local focus = Cine.focusPlayer(match)
      powerCine = focus and Cine.start(match, match.selectedAbility, focus,
        cam.x + VW / 2, cam.y + VH / 2, cam.zoom or 1, Render.Stadium25D.quality) or nil
      if powerCine then
        input.ability = nil
        Touch.reset()
        Audio.play("power_charge", 0.72, 0.80)
      end
    end
    if not moment and not powerCine and not M.foulBeat(match) then
      moment = Moments.poll(match)
      if moment then Touch.reset() end
    end
    -- substitution notice: never holds play
    if not M.subNotice then
      M.subNotice = Moments.pollNotice(match)
      if M.subNotice then Audio.play("substitution", 0.75); match:queueAudio("crowd_applause", 0.5, M.subNotice.inn) end
    elseif Moments.stepNotice(M.subNotice, dt) then M.subNotice = nil end
    if moment then
      -- red card: already applied; hold play while the walk-off is shown (skip: enter/tap)
      if input.passPressed or input.shootPressed or ev.skipMoment then Moments.skip(moment) end
      if Moments.step(moment, match, dt) then moment = nil end
    elseif powerCine then
      -- controls are ignored during the sequence; the strike itself is the real activateAbility()
      local sc = Cine.step(powerCine, match, dt)
      if Cine.finished(powerCine) then powerCine, match._pose = nil, nil end
      if sc > 0 then match:update(dt * sc, {}) end
    elseif M.pvp then
      M.pvpStep(dt, input)
      if not M.pvp then return end
    else
      match:update(dt * M.dirScale, input)
    end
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
  if match.phase ~= "intro" and not M.pvp and not (powerCine and not powerCine.executed) then replay:record(match, dt) end
  if M.director then
    local sc = M.Director.update(M.director, match, dt)
    M.dirScale = (M.pvp or comp.managerMode or moment or powerCine) and 1 or sc
  end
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
  elseif (match.powerKickCinematic or 0) > 0 and (match.powerKicker or match.ctrl) then
    local k = match.powerKicker or match.ctrl   -- the shooter, human or AI
    fx, fy, lerpSpd = k.x, k.y, 12
  end
  local dfx, dfy, dirZoom, dl
  if M.director and (not powerKickTrack or M.director.state == "GOAL_PRESENTATION") then
    dfx, dfy, dirZoom, dl = M.Director.camera(M.director, match)
  end
  if dfx then fx, fy, lerpSpd = dfx, dfy, dl end
  local tx, ty = fx - VW/2, fy - VH/2
  cam.x = cam.x + (tx - cam.x)*math.min(1, dt*lerpSpd)
  cam.y = cam.y + (ty - cam.y)*math.min(1, dt*lerpSpd)
  M.clampCam(cam, VW, VH)
  local oopZoom = (match.phase == "out_of_play" and match.outOfPlay
    and (match.outOfPlay.cause == "close_miss" or match.outOfPlay.cause == "shot_wide"
      or match.outOfPlay.cause == "over_bar" or match.outOfPlay.cause == "post_out")
    and match.outOfPlay.timer >= 0.85) and 1.07 or 1
  local zoomTarget = powerKickTrack and (cam.powerKick.t < 0.16 and 1.20 or 1.08)
    or (((match.powerKickCinematic or 0) > 0) and 1.20 or oopZoom)
  cam.zoom = (cam.zoom or 1) + ((dirZoom or zoomTarget) - (cam.zoom or 1)) * math.min(1, dt * (dirZoom and 4 or 8))
  cam.rot = 0
  if moment then
    local cx, cy, z = Moments.camera(moment)
    local k = math.min(1, dt * 4)
    cam.x = cam.x + (cx - VW / 2 - cam.x) * k
    cam.y = cam.y + (cy - VH / 2 - cam.y) * k
    cam.zoom = (cam.zoom or 1) + (z - (cam.zoom or 1)) * k
  end
  if powerCine then
    -- cinematic owns the camera: eased push-in from wherever the camera was, then back out (no teleports)
    local cx, cy, z, rot = Cine.camera(powerCine, match)
    cam.x, cam.y, cam.zoom, cam.rot = cx - VW / 2, cy - VH / 2, z, rot
  end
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

local function drawUiCanvas(drawFn, overlay)
  M.MenuUI.begin(false)
  love.graphics.setCanvas(uiCanvas)
  if overlay then love.graphics.clear(0, 0, 0, 0) else love.graphics.clear(0.04, 0.06, 0.12) end
  love.graphics.setLineStyle("rough"); love.graphics.setLineWidth(1)
  drawFn()
  love.graphics.setCanvas()
  local ox, oy, s = canvasRect(UW, UH)
  if overlay then
    local sw, sh = love.graphics.getDimensions()
    love.graphics.setColor(0.02, 0.04, 0.08, 0.72)
    love.graphics.rectangle("fill", 0, 0, sw, sh)
  else
    love.graphics.clear(0.03, 0.04, 0.08)
  end
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(uiCanvas, ox, oy, 0, s, s)
end

-- Crisp 1280x720 HD responsive UI renderer (full-res stadium art, modern typography, nearest-scaled pixel icons).
-- Menus: drawn in 1280x720 logical units onto a pixel canvas (640x360 + extra width/height on other
-- aspect ratios), then upscaled by a whole number with nearest filtering — one pixel grid for every
-- line, letter and icon (src/ui/components.lua UI.grid).
function M.drawHdUI(drawFn, keepBg)
  M.MenuUI.begin(true)
  M.UI.beginFrame()
  local sw, sh = love.graphics.getDimensions()
  local k, cw, ch, ox, oy = M.UI.grid(sw, sh)
  if not M.hdCanvas or M.hdCanvas:getWidth() ~= cw or M.hdCanvas:getHeight() ~= ch then
    M.hdCanvas = love.graphics.newCanvas(cw, ch)
    M.hdCanvas:setFilter("nearest", "nearest")
  end
  love.graphics.push("all")
  love.graphics.setCanvas(M.hdCanvas)
  love.graphics.clear(0, 0, 0, 0)
  love.graphics.translate(ox, oy)
  love.graphics.scale(0.5, 0.5)
  love.graphics.setLineStyle("rough")
  drawFn()
  love.graphics.pop()
  if not keepBg then love.graphics.clear(0.043, 0.067, 0.133) end
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.setBlendMode("alpha", "premultiplied")
  love.graphics.draw(M.hdCanvas, math.floor((sw - cw * k) / 2), math.floor((sh - ch * k) / 2), 0, k, k)
  love.graphics.setBlendMode("alpha")
end


local function drawHUD()
  if paused then
    drawUiCanvas(function() M.PauseMenu.draw(match, tick, M.pauseCtx()) end, true)
    return
  end
  if not moment and match.phase == "setpiece" and match.setpiece and match.setpiece.stage and match.humans > 0 and match.setpiece.team == 1 then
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
    for _, l in ipairs(M.SkillInspector.lines(match, M.SkillInput)) do lines[#lines + 1] = l end
    for _, l in ipairs(match.specDebugLines and match:specDebugLines() or {}) do lines[#lines + 1] = l end
    love.graphics.setColor(0, 0, 0, 0.7); love.graphics.rectangle("fill", 8, 90, 700, 24 + #lines*20)
    love.graphics.setFont(fonts.s); love.graphics.setColor(0.4, 1, 0.5, 1)
    for i, l in ipairs(lines) do love.graphics.print(l, 16, 96 + (i-1)*20) end
    love.graphics.setColor(1, 1, 1, 1)
  end
end


-- Fold a finished World Cup match into account / power progression (every WC match counts, once per fixture).
function M.recordWorldCupPowers(fixture, goalsUser, goalsOpp)
  local wc = comp.wc
  M.recordPowerMatch(("wc-%s-%s-%s-%s-%s"):format(wc.userId, wc.stage, wc.groupDay or 0, fixture.homeId, fixture.awayId),
    goalsUser, goalsOpp)
end

---------------------------------------------------------------- Local Wi-Fi PvP (src/net, src/ui/lan_ui.lua)
-- Device name shown to the other player: OS + 2 random hex digits (no personal data).
function M.openLan()
  M.lanName = M.lanName or (love.system.getOS():upper():gsub("%s", ""):sub(1, 7) .. "-" .. ("%02X"):format(math.random(0, 255)))
  M.LanUI.open(M.lanName)
  M.LanUI.onStart = M.startPvp
  state = "lan"
end

---------------------------------------------------------------- LAN PvP match (src/net/netplay.lua)
-- Host runs the real match with humans = 2 (joiner = team 2) and streams snapshots; the joiner only
-- sends input and shows snapshots. Both build the match through prepareMatch (same kits/sprites/stadium).
M.Net = require("src.net.netplay")
M.Director = require("src.presentation.broadcast.director")
M.Pacing = require("src.gameplay.match.pacing")
M.dirScale = 1
-- Keep the view inside the stadium bounds. Zoom is centred on the screen, so a zoomed camera sees less
-- and may move further: this is what lets the goal-mouth shots actually frame the net.
function M.clampCam(c, vw, vh)
  local z = math.max(1, c.zoom or 1)
  local hx, hy = vw / 2 - vw / (2 * z), vh / 2 - vh / (2 * z)
  c.x = math.max(-96 - hx, math.min(Match.W + 96 - vw + hx, c.x))
  c.y = math.max(-84 - hy, math.min(Match.H + 84 - vh + hy, c.y))
end

-- Red-card moment waits until the foul has been seen and reacted to (recognition + reaction beats).
function M.foulBeat(m)
  local oop = m.outOfPlay
  return m.phase == "out_of_play" and oop and oop.cause == "foul"
    and oop.timer < M.Pacing.foulRecognition + M.Pacing.foulReaction[3] or false
end

function M.startPvp(info)
  local lb = M.LanUI.lobby
  local a, b = M.LanUI.teamById(info.home), M.LanUI.teamById(info.away)
  if not (lb and a and b) then return end
  local E = M.Env
  local function pick(v, n) return ((math.floor(v or 1) - 1) % n) + 1 end
  comp.weatherIdx, comp.venueIdx = pick(info.w, #E.WEATHER_KEYS), pick(info.v, #E.VENUE_KEYS)
  comp.stadiumIdx, comp.lightIdx = pick(info.s, #E.STADIUM_KEYS), pick(info.l, #E.LIGHTING_KEYS)
  M.pvp = { role = (lb.mode == "host") and "host" or "client", lobby = lb, session = lb.session, half = info.half or 120,
    box = M.Net.newInputBox(), audio = {}, sendT = 0 }
  user = a   -- host = side 1 on both devices (prepareMatch puts `user` on side 1)
  prepareMatch({ a = a, b = b }, true, nil, nil, false, false, false)
end

-- Every frame while a PvP match exists (also during loading, so the link never times out).
function M.pvpService() M.pvp.lobby:update() end

function M.pvpEnd(reason)
  M.pvp, matchResult, paused = nil, nil, false
  M.LanUI.notice = reason
  state = "lan"
end

function M.pvpLeave()
  if M.pvp then M.pvp.session:send("leave", {}) end
  M.pvpEnd()
end

function M.pvpStep(dt, input)
  local pv, Net = M.pvp, M.Net
  local s = pv.session
  local st = s.state
  if st ~= "connected" and st ~= "lost" then return M.pvpEnd(s.reason or "lost") end
  for _ = 1, 256 do
    local msg = s:receive()
    if not msg then break end
    local t = msg.type
    if t == "leave" then return M.pvpEnd("left")
    elseif t == "start" or t == "pick" then M.LanUI.handle(msg); if not M.pvp or M.pvp ~= pv then return end
    elseif pv.role == "host" then
      if t == "ready" then pv.peerReady = true
      elseif t == "input" then Net.pushInput(pv.box, Net.decodeInput(msg.fields)) end
    elseif t == "snap" then
      local snap = Net.decodeSnapshot(msg.fields, #match.players)
      if snap then Net.applySnapshot(match, snap, 2) end
    end
  end
  if pv.role == "host" then
    if st == "lost" or not pv.peerReady then
      Net.clearInput(pv.box)
      match.banner = { text = (st == "lost") and ("OPPONENT RECONNECTING " .. (s:secondsLeft() or 0)) or "WAITING FOR OPPONENT", t = 0.5 }
    else
      match:update(dt, input, Net.takeInput(pv.box))
    end
    for _, e in ipairs(match.audioEvents or {}) do pv.audio[#pv.audio + 1] = e end
    pv.sendT = pv.sendT + dt
    if pv.sendT >= Net.SNAP_EVERY then
      pv.sendT = 0
      s:send("snap", Net.encodeSnapshot(match, pv.audio), true)
      pv.audio = {}
    end
  else
    if not pv.sentReady then pv.sentReady = s:send("ready", {}) end
    if st == "connected" then s:send("input", Net.encodeInput(input)) end
    if st == "lost" then match.banner = { text = "RECONNECTING " .. (s:secondsLeft() or 0), t = 0.5 } end
    Net.smooth(match, dt)
  end
end

---------------------------------------------------------------- Club Career (src/career, src/ui/career_ui.lua)
function M.openCareer()
  local c = M.Career.hasSave() and M.Career.load() or nil
  if c then comp.career, M.CareerUI.tab, M.CareerUI.notice = c, 1, nil; state = "career"
  else M.CareerUI.startCreate(); state = "career_create" end
end

-- Career keys (kept out of love.keypressed, which sits at LuaJIT's upvalue limit). true = handled.
function M.careerKey(k)
  if state == "career_create" then
    local act = M.CareerUI.keyCreate(k)
    if act == "back" then
      if love.keyboard.setTextInput then love.keyboard.setTextInput(false) end
      state = "title"
    elseif act == "create" then
      if love.keyboard.setTextInput then love.keyboard.setTextInput(false) end
      comp.career = M.Career.new(M.CareerUI.createOpts(), { seed = os.time() % 1000 })
      comp.career:save()
      M.CareerUI.tab, M.CareerUI.notice = 1, nil
      state = "career"
    end
    return true
  end
  if state ~= "career" or not comp.career then return false end
  local act = M.CareerUI.keyHub(k, comp.career)
  if act == "back" then state = "title"
  elseif act == "play" then M.playCareerMatch()
  elseif act == "endseason" then
    local mv, status = comp.career:endSeason()
    if mv then comp.career:save(); M.CareerUI.seasonNotice(comp.career, mv, status); M.CareerUI.tab = 1 end
  end
  return true
end

function M.playCareerMatch()
  local c = comp.career
  local f = c:userFixture()
  if not f then return end
  user = c:team(c.club.id)
  local fx = { a = c:team(f.homeId), b = c:team(f.awayId), homeId = f.homeId, awayId = f.awayId, fixture = f }
  themeIdx = Stadium.themeFor(fx.a)
  local req = { match = fx, career = true }
  pendingPowerMatch = req
  beginKitSelection(req, nil)
end

-- Career / Kick-Off loadout: up to 3 of the user's unlocked powers + the AI side's own loadout (same system as WC).
-- Specialist powers for a match (World Cup once unlocked, Club Career, Kick-Off): { [1] = the user's three
-- specialists for THIS team (Power Lab choices, repaired if the squad changed), [2] = AI specialists }.
-- The legacy single ability is off whenever specialists are on (third return = nil).
function M.careerPowers(userTeam, opponent, diffKey)
  local profile = M.PowerProfile.get()
  local human = M.PowerProg.specialistLoadout(profile, userTeam)
  local ai, persona = M.PowerProg.aiLoadout(opponent, diffKey, opponent.id or 1)
  if profile.lastTeam ~= userTeam.id then profile.lastTeam = userTeam.id; M.PowerProfile.save(profile) end
  return { human, ai }, { nil, persona }, nil
end

M.SPEC_KEYS = {}
for _, s in ipairs(require("src.gameplay.abilities.powers.catalog").SPECIALISTS) do M.SPEC_KEYS[s.input] = s.role end
local SPEC_CINE = { power_shot = "power_shot", phantom_curve = "spinner_shot" }

-- Shot specialists get the activation cinematic (only when the power WOULD fire); the strike calls the same
-- match:usePower. Other powers fire straight from match:update. Returns the cinematic or nil.
function M.specialistCine(m, input)
  local role = input.specialist
  if m.phase ~= "play" or m:powerBlocked(1, role) then return nil end
  local slot = m:powerSlot(1, role)
  local kind = SPEC_CINE[slot.id]
  if not kind then return nil end
  local c = Cine.start(m, kind, m:specialistPlayer(1, slot), cam.x + VW / 2, cam.y + VH / 2, cam.zoom or 1,
    Render.Stadium25D.quality)
  if not c then return nil end
  c.specialist, input.specialist = role, nil
  Touch.reset()
  Audio.play("power_charge", 0.72, 0.80)
  return c
end

function M.recordCareerResult(fx, ga, gb)
  local c = comp.career
  local homeIsA = (fx.homeId == current.a.id)
  local fp1, fp2 = 0, 0
  for _, p in ipairs(match.players) do
    local pts = (p.yellows or 0) + (p.dismissed and 3 or 0)
    if p.team == 1 then fp1 = fp1 + pts else fp2 = fp2 + pts end
  end
  local hg, ag = homeIsA and ga or gb, homeIsA and gb or ga
  if c:recordUserResult(fx.fixture, hg, ag, match.goalLog, homeIsA and fp1 or fp2, homeIsA and fp2 or fp1) then
    c:save()
    M.recordPowerMatch(("cc-%d-%d-%d"):format(c.season, fx.fixture.week, fx.fixture.id), ga, gb)
  end
end

-- Account + power progression for one finished match (World Cup / Club Career), counted once per key.
function M.recordPowerMatch(key, goalsUser, goalsOpp)
  local s1, s2, trailed = 0, 0, false
  for _, g in ipairs(match.goalLog or {}) do
    if g.team == 1 then s1 = s1 + 1 else s2 = s2 + 1 end
    if s2 > s1 then trailed = true end
  end
  local events = {}
  for _, ev in ipairs(match.powerLog or {}) do if ev.team == 1 then events[#events + 1] = ev end end
  local profile = M.PowerProfile.get()
  comp.powerReport = M.PowerProg.recordMatch(profile, { key = key, goalsFor = goalsUser, goalsAgainst = goalsOpp,
    trailed = trailed, stats = match.stats[1], powerEvents = events })
  if comp.powerReport.counted then M.PowerProfile.save(profile) end
end

-- In-match pause menu (src/ui/pause/*). Context + action mapping live here so love.draw / keypressed
-- only make one call each (they sit at LuaJIT's upvalue limit).
M.PauseMenu = require("src.ui.pause.pause_menu")
M.SkillInput = require("src.input.skill_input")
M.SkillInspector = require("src.developer.inspectors.skill_inspector")
function M.pauseCtx()
  local ks = current and current.kitSelection
  local function hc(h, fb) return h and Color.hex(h) or fb end
  local tc = hc(ks and ks.home and ks.home.jersey, teamColor(match.teams[1]))
  local lum = 0.3 * tc[1] + 0.59 * tc[2] + 0.11 * tc[3]
  return {
    diffName = Match.DIFFICULTIES[Match.DIFF_KEYS[diffIdx]].name:upper(),
    hasReplay = #replay.buf >= 12,
    teamCol = tc, textCol = (lum > 0.62) and { 0.05, 0.05, 0.08, 1 } or { 1, 1, 1, 1 },
    gkCol = hc(ks and ks.gkHome and ks.gkHome.jersey, { 0.95, 0.85, 0.2, 1 }),
    oppCol = hc(ks and ks.away and ks.away.jersey, teamColor(match.teams[2])),
  }
end
-- Keyboard + gamepad -> one input table (match and Training Ground). Touch is merged after this
-- by Touch.consumeInput. Skill moves: ev.skill (double Shift / double RB) or a right-stick flick.
M.padHeld, M.padBtn, M.padFlick = {}, {}, {}
function M.desktopInput(down)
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
    shootUp = ev.shootUp or ev.curve, switch = ev.switch,
    shootMode = ev.curve and "curve" or nil,
  }
  local js = love.joystick and love.joystick.getJoysticks()[1]
  local SI = M.SkillInput
  if js and js:isGamepad() then
    local lx, ly = SI.deadZone(js:getGamepadAxis("leftx"), js:getGamepadAxis("lefty"))
    if lx ~= 0 or ly ~= 0 then input.mx, input.my = lx, ly end
    if js:getGamepadAxis("triggerright") > 0.4 then input.sprint = true end
    local fx, fy = SI.flick(M.padFlick, js:getGamepadAxis("rightx"), js:getGamepadAxis("righty"), love.timer.getTime())
    if fx then input.skillDir, input.skillDevice = { fx, fy }, "controller" end
  end
  if ev.skill then
    local dx, dy = 0, 0
    if ev.skill ~= "pad_r3" then dx, dy = SI.direction(input.mx, input.my) end
    input.skillDir, input.skillDevice = { dx, dy }, (ev.skill == "pad_r3") and "controller" or ev.skill
  end
  return input
end

-- Gamepad buttons replay the matching keyboard key, so every screen and action works unchanged.
local PAD_PLAY = { a = "s", b = "a", x = "d", y = "x", leftshoulder = "q", rightshoulder = "lshift",
  start = "escape", back = "escape", dpup = "up", dpdown = "down", dpleft = "left", dpright = "right" }
local PAD_MENU = { a = "return", b = "escape", x = "space", start = "return", back = "escape",
  dpup = "up", dpdown = "down", dpleft = "left", dpright = "right", leftshoulder = "tab", rightshoulder = "tab" }
local PAD_SPEC = { b = "f", y = "g", x = "h" }
function love.gamepadpressed(_, btn)
  local play = (state == "match" or state == "training_play") and not paused
  if btn == "rightstick" and play then ev.skill = "pad_r3"; return end
  -- hold LT + B / Y / X = attack / midfield / defence specialist (same as F / G / H)
  local js = play and love.joystick.getJoysticks()[1]
  if js and js:isGamepad() and js:getGamepadAxis("triggerleft") > 0.5 and PAD_SPEC[btn] then
    love.keypressed(PAD_SPEC[btn], PAD_SPEC[btn], false); return
  end
  local k = (play and PAD_PLAY or PAD_MENU)[btn]
  if not k then return end
  M.padBtn[btn], M.padHeld[k] = k, true
  love.keypressed(k, k, false)
end
function love.gamepadreleased(_, btn)
  local k = M.padBtn[btn]
  if not k then return end
  M.padBtn[btn], M.padHeld[k] = nil, nil
  love.keyreleased(k)
end

function M.pausePointer(kind, x, y)
  local ox, oy, s = canvasRect(UW, UH)
  M.pauseAction(M.PauseMenu.pointer(match, kind, (x - ox) / s, (y - oy) / s, M.pauseCtx()))
end
function M.pauseAction(a)
  if not a then return end
  if a == "resume" then paused = false; Touch.reset()
  elseif a == "quit" then paused = false; state = comp.wcMode and "worldcup" or (comp.leagueMode and "league" or (comp.careerMode and "career" or "title"))
  elseif a == "replay" then if replay:start(120) then paused = false end
  elseif a == "touch" then prevState = "match"; TouchPreview.enter(true); state = "touch_preview"
  elseif a == "diff+" or a == "diff-" then
    diffIdx = (diffIdx - 1 + ((a == "diff+") and 1 or -1)) % #Match.DIFF_KEYS + 1
    match.difficulty = Match.DIFF_KEYS[diffIdx]
  end
end

-- Main menu cards (kept out of love.draw, which is at LuaJIT's 60-upvalue limit).
function M.drawTitleCards()
  local prof = M.PowerProfile.get()
  local acc = prof.account or { level = 1, xp = 0 }
  local need = M.PowerProg.accountXpToNext(acc.level) or 0
  local unlocked = 0
  for _, rec in pairs(prof.powers or {}) do if rec.unlocked then unlocked = unlocked + 1 end end
  local tr = M.Training.loadProgress()
  local trPct = math.floor(M.Training.overallProgress(tr) * 100 + 0.5)
  local wcSave, lgSave, ccSave = M.WC.hasSave(), M.League.hasSave(), M.Career.hasSave()
  M.TitleUI.draw(titleSel, {
    wcSave = wcSave, lgSave = lgSave, ccSave = ccSave,
    wcLine = "CONTINUE CUP", lgLine = "CONTINUE SEASON", ccLine = "CONTINUE CLUB",
    accountLv = acc.level,
    accountPct = need > 0 and (acc.xp / need) or 1,
    powersUnlocked = unlocked, powersTotal = 20,
    matchesPlayed = (prof.stats and prof.stats.matches) or 0,
    trainPct = trPct,
  }, function(i) titleSel = i; love.keypressed("return") end)
end

function M.drawPowerLab()
  M.PowerLabUI.draw(function() state = "title" end)
end

function M.drawProgression()
  M.ProgressionUI.draw(function() state = "title" end, function() M.openPowerLab(); state = "power_lab" end)
end

function M.drawUserProfile()
  M.ProfileUI.draw({
    wcSave = M.WC.hasSave(), wcLine = M.WC.hasSave() and "Saved World Cup in progress" or nil,
    lgSave = M.League.hasSave(), lgLine = M.League.hasSave() and "Saved League season in progress" or nil,
    ccSave = M.Career.hasSave(), ccLine = M.Career.hasSave() and "Saved Club Career in progress" or nil,
    onOpenWC = function() comp.wcSel = M.WC.hasSave() and 6 or 1; state = "worldcup_setup" end,
    onOpenLG = function() comp.leagueSetupSel = M.League.hasSave() and 7 or 1; state = "league_setup" end,
    onOpenCC = function() M.openCareer() end,
  }, function() state = "title" end, function() state = "progression" end)
end

-- Squad list / player profile screens (data comes from the player database via team.squad).
function M.drawSquadScreens()
  local t = squadView.team
  if not t then return end
  if state == "squad" then
    M.SquadUI.drawSquad(t, squadView.cursor, squadView.opp, function(i) squadView.cursor = i end)
  else
    local p = t.squad[squadView.cursor]
    if p then M.SquadUI.drawProfile(p, t, squadView.group, function(i) squadView.group = i end) end
  end
end

function love.draw()
  local sw, sh = love.graphics.getDimensions()
  if state == "devlab" then DevLab.draw(); return end
  if state == "touch_preview" then TouchPreview.draw(); return end
  if state == "boot" or state == "loading" then
    M.drawHdUI(function()
      local T, Typo, Icons = require("src.ui.theme"), require("src.ui.typography"), require("src.ui.icons")
      M.UI.background("main_menu", T.col.gold, { dark = 0.80, atmosphere = 1.0 })
      if not M.Brand.drawLogo("primary", 390, 140, 500, 140, 0.5, 0.5) then
        Typo.draw(state == "boot" and "PIXEL FOOTBALL 26" or "WARMING UP", 0, 190, "display", T.col.goldHi, { align = "center", w = 1280, bold = true })
      end
      local done = (jobTotal > 0) and (1 - #jobs / jobTotal) or 1
      M.UI.xpBar("boot_load", 390, 356, 500, 18, done, { color = T.col.gold })
      Icons.draw("kickoff", 624, 396, 32, { tint = T.col.greenHi })
      Typo.draw(state == "boot" and "PREPARING STADIUMS & SQUADS..." or "KITTING OUT PLAYERS...", 0, 440, "label", T.col.text2, { align = "center", w = 1280 })
    end)
  elseif state == "settings" then
    M.drawHdUI(function()
      M.SettingsUI.draw(settingsSel, Audio, M.Commentary, function() love.keypressed("escape") end, function(r) settingsSel = r end)
    end)
  elseif state == "title" then
    M.drawHdUI(M.drawTitleCards)
  elseif state == "power_lab" then
    M.drawHdUI(M.drawPowerLab)
  elseif state == "progression" then
    M.drawHdUI(M.drawProgression)
  elseif state == "user_profile" then
    M.drawHdUI(M.drawUserProfile)
  elseif state == "squad" or state == "profile" then
    M.drawHdUI(M.drawSquadScreens)
  elseif state == "kickoff" then
    M.drawHdUI(function()
      local pool = currentKickoffPool()
      local opp = kickoffStage == "opponent"
      local ready = M.TeamSel.canConfirm({ user = kickoffUser, opp = kickoffOpponent })
      M.TeamSelectUI.draw({
        eyebrow = "KICK-OFF  ·  STEP 1 OF 4",
        title = opp and "PICK THE OPPONENT" or "PICK YOUR TEAM",
        list = pool, sel = comp.nationSel, tab = comp.contIdx, query = comp.query, searching = comp.searching,
        userTeam = kickoffUser, oppTeam = kickoffOpponent, side = kickoffStage, canConfirm = ready and true or false,
        primaryLabel = ready and ("CONFIRM " .. (kickoffUser.short or "") .. " v " .. (kickoffOpponent.short or "")) or "CONFIRM TEAMS",
        onPick = function(i) comp.nationSel = i; M.pickKickoffTeam(pool[i]) end,
        onSide = function(side) kickoffStage = side end,
        onTab = function(i) comp.contIdx, comp.nationSel = i, 1 end,
        onSearch = function() comp.searching = true; love.keyboard.setTextInput(true) end,
        onSquad = function() love.keypressed("i") end,
        onRandom = function() love.keypressed("x") end,
        onConfirm = function() M.confirmKickoffTeams() end,
        onBack = function() love.keypressed("escape") end,
        onPage = function() love.keypressed("pagedown"); if comp.nationSel >= #pool then comp.nationSel = 1 end end,
      })
    end)
  elseif state == "worldcup_setup" then
    M.drawHdUI(function()
      M.WorldUI.drawWorldCupSetup(comp.wcCfg, comp.wcSel, M.WC.hasSave(), M.Nations.all())
    end)
  elseif state == "worldcup" and comp.wc then
    comp.wc._onTab = function(i) comp.wcTab = i end
    M.drawHdUI(function() M.WorldUI.drawWorldCupHub(comp.wc, comp.wcTab, comp.wcGroupView, M.PowerProfile.get()) end)
  elseif state == "league_setup" then
    M.drawHdUI(function()
      M.LeagueUI.drawLeagueSetup(comp.leagueCfg, comp.leagueSetupSel, M.League.hasSave())
    end)
  elseif state == "league" and comp.league then
    comp.league._onTab = function(i) comp.leagueTab = i end
    M.drawHdUI(function() M.LeagueUI.drawLeagueHub(comp.league, comp.leagueTab, comp.leagueWeekView) end)
  elseif state == "career_create" then
    M.drawHdUI(function() M.CareerUI.drawCreate(M.kitPreviewActor) end)
  elseif state == "lan" then
    M.drawHdUI(function() M.LanUI.draw(love.timer.getTime()) end)
  elseif state == "career" and comp.career then
    M.drawHdUI(function() M.CareerUI.drawHub(comp.career, M.PowerProfile.get()) end)
  elseif state == "envselect" then
    M.drawHdUI(function()
      local pe = comp.pendingEnv
      local a, b
      if pe then
        a, b = pe.req.match.a or pe.req.match.home, pe.req.match.b or pe.req.match.away
        if b == user then a, b = b, a end
      end
      local rows = envRows()
      M.EnvUI.draw({
        eyebrow = (pe and pe.req.kickoff) and "KICK-OFF  ·  MATCH SETUP" or (pe and pe.req.wc and "WORLD CUP"
          or (pe and pe.req.career and "CLUB CAREER" or "WORLD LEAGUE")),
        rows = rows, sel = math.min(comp.envSection, #rows),
        stadiumId = M.Env.STADIUM_KEYS[comp.stadiumIdx], venueId = M.Env.VENUE_KEYS[comp.venueIdx],
        weatherId = M.Env.WEATHER_KEYS[comp.weatherIdx], lightId = M.Env.LIGHTING_KEYS[comp.lightIdx],
        a = a, b = b,
        format = pe and M.matchFormat(pe.req.kickoff, pe.req.league, pe.req.wc, pe.req.career),
        onFocus = function(i) comp.envSection = i end,
        onStep = function(i, dir) local r = envRows()[i]; if r then stepEnvRow(r.id, dir) end end,
        onStart = function() love.keypressed("return") end,
        onBack = function() love.keypressed("escape") end,
        onRandom = function() love.keypressed("r") end,
      })
    end)
  elseif state == "playstyle" then
    M.drawHdUI(function() M.LeagueUI.drawPlayStyle(comp.playStyleSel) end)
  elseif state == "kickoff_result" then
    M.drawHdUI(function()
      local T, Typo, Icons = require("src.ui.theme"), require("src.ui.typography"), require("src.ui.icons")
      M.UI.background("friendly", T.col.gold, { dark = 0.80, atmosphere = 1.1 })
      M.UI.header("FULL TIME  ·  MATCH RESULT", "FULL TIME", { icon = "worldcup", accent = T.col.gold })
      M.UI.panel(240, 170, 800, 320, { fill = T.col.card, border = T.col.gold, accent = T.col.gold, radius = 18 })
      M.Nations.drawFlag(current.a, 300, 232, 88, 58)
      M.Nations.drawFlag(current.b, 892, 232, 88, 58)
      Typo.draw(current.a.name, 260, 308, "h2", T.col.text, { align = "center", w = 220, fit = true, bold = true })
      Typo.draw(("%d  -  %d"):format(matchResult.ga, matchResult.gb), 480, 236, "numXl", T.col.goldHi, { align = "center", w = 320, bold = true })
      Typo.draw(current.b.name, 800, 308, "h2", T.col.text, { align = "center", w = 220, fit = true, bold = true })
      local verdict = matchResult.winner and (matchResult.winner.name:upper() .. " VICTORY!") or "MATCH DRAWN"
      Typo.draw(verdict, 240, 396, "h1", matchResult.winner and T.col.greenHi or T.col.cyan, { align = "center", w = 800, bold = true })
      M.UI.footer({ { "ENTER / R", "PLAY AGAIN" }, { "ESC", "MAIN MENU" } },
        { "MAIN MENU", function() love.keypressed("escape") end },
        { "PLAY AGAIN", function() love.keypressed("return") end })
    end)
  elseif state == "mgmt" then
    drawUiCanvas(function() Hud.drawMgmtPix(user, (prevState == "match") and match or nil) end)
  elseif state == "kitselect" then
    M.drawHdUI(function()
      if not selectedKits or not kitContext then return end
      M.KitSelectUI.draw({
        a = kitContext.a, b = kitContext.b, sel = selectedKits, row = kitRow,
        conflicts = Kits.conflicts(selectedKits), actorFor = M.kitPreviewActor,
        eyebrow = (kitContext.request and kitContext.request.wc and "WORLD CUP" or (kitContext.request and kitContext.request.league and "WORLD LEAGUE"
          or (kitContext.request and kitContext.request.career and "CLUB CAREER" or "KICK-OFF"))) .. "  ·  KITS",
        onRow = function(r) kitRow = r end,
        onChange = function(_, dir) changeKitChoice(dir) end,
        onAuto = function() love.keypressed("a") end,
        onConfirm = function() love.keypressed("return") end,
        onBack = function() love.keypressed("escape") end,
      })
    end)
  elseif state == "powerpicker" then
    M.drawHdUI(function()
      local T, Typo, Icons = require("src.ui.theme"), require("src.ui.typography"), require("src.ui.icons")
      M.UI.background("worldcup_final", T.mode.powers, { dark = 0.82, atmosphere = 1.1 })
      local top = M.UI.header(((comp.wc and comp.wc:userGoals() or 0) .. " WORLD CUP GOALS  ·  CHOOSE MATCH POWER"), "POWER-UPS UNLOCKED!", {
        icon = "powerlab", accent = T.mode.powers,
      })
      local icons = { "attack", "special", "defence" }
      local accs = { T.category.attack, T.category.special, T.category.movement }
      local cw = 376
      for i, ability in ipairs(POWER_ABILITIES) do
        local x = 44 + (i - 1) * (cw + 32)
        local selected = (i == powerPickIdx)
        M.UI.panel(x, top + 20, cw, 380, {
          fill = selected and T.col.cardHover or T.col.card,
          border = selected and T.col.gold or T.col.lineHi,
          accent = accs[i], focus = selected, radius = 16,
        })
        Icons.badge(icons[i], x + math.floor((cw - 76) / 2), top + 58, 76, accs[i], { radius = 18, iconSize = 48 })
        Typo.draw(ability.name, x, top + 158, "h1", selected and T.col.goldHi or T.col.text, { align = "center", w = cw, bold = true })
        Typo.wrap(ability.desc, x + 28, top + 206, cw - 56, "body", T.col.text2, { align = "center", maxLines = 4 })
        M.UI.button("pp_pick_" .. i, x + 40, top + 332, cw - 80, 44, selected and "SELECTED" or "CHOOSE", function()
          powerPickIdx = i
        end, { style = selected and "primary" or "default" })
      end
      M.UI.footer({ { "L/R", "CHOOSE" }, { "ENTER", "CONFIRM" }, { "ESC", "BACK" } },
        { "BACK", function() love.keypressed("escape") end },
        { "CONFIRM POWER", function() confirmPowerPicker() end })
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
    if (cam.rot or 0) ~= 0 then love.graphics.rotate(cam.rot) end
    love.graphics.scale(zoom, zoom)
    love.graphics.translate(-VW / 2 - math.floor(cam.x) + shakeX, -VH / 2 - math.floor(cam.y) + shakeY)
    local rv = replay.active and replay:view(match) or nil
    Render.drawWorld(rv or match, actors, match.time, cam.x, cam.y, VW, VH)
    if not rv then
      Cine.drawPersistent(match, tick, love.timer.getDelta())
      if powerCine then Cine.drawWorld(powerCine, match, tick) end
    end
    love.graphics.pop()
    local cineHold = powerCine and not powerCine.executed
    -- Draw crisp 16-bit pixel broadcast HUD, 15s intro show, replay overlay & full-time result!
    if not paused then
      if match.phase == "intro" then
        Hud.drawIntroPix(match, Stadium.themes[match.themeIndex].name, VW, VH, tick)
      else
        if not replay.active then Cine.drawPersistentScreen(match, VW, VH) end
        if not cineHold and not moment then Hud.drawBroadcastPix(match, VW, VH, replay, tick) end
        if moment and not replay.active then
          Moments.drawScreen(moment, match, VW, VH)
        end
        if M.subNotice and not replay.active then Moments.drawNotice(M.subNotice, match, VW) end
        if powerCine then
          local fp = powerCine.p
          Cine.drawScreen(powerCine, match, actors[fp.team] and actors[fp.team][fp.actorSlot or fp.slot], VW, VH)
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
    M.drawHdUI(function()
      M.TrainingUI.drawHub(M.Training.loadProgress(),
        function(id) comp.trainSection = id; M.TrainingUI.sel = 1; state = "training_list" end,
        function() state = "title" end)
    end)
  elseif state == "training_list" then
    M.drawHdUI(function()
      M.TrainingUI.drawList(comp.trainSection, M.Training.loadProgress(), {
        lesson = function(i) comp.startTraining("tutorial", i) end,
        game = function(id) comp.startTraining("game", id) end,
        drill = function(id, lv) comp.startTraining("drill", id, lv) end,
        free = function(id) comp.startTraining("freeroam", id) end,
        back = function() M.TrainingUI.sel = 1; state = "training_menu" end,
      })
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
    M.TrainingUI.drawOverlay(sess, VW, VH, tick, comp.trainingCallbacks)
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
  elseif state == "champion" then
    drawUiCanvas(function()
      M.TrophyUI.draw({
        champion = champion,
        title = comp.trophyTitle or "CHAMPIONS!",
        subtitle = comp.trophySub or "CHAMPIONSHIP WINNERS",
        style = comp.trophyStyle or "cup",
      }, tick, UW, UH, nil, function()
        M.MenuUI.navBar("PRESS ENTER TO CONTINUE", nil, nil, "CONTINUE >", function() love.keypressed("return") end)
      end)
    end)
  end
end

-- Screen changes: pixel wipe (coloured by the destination mode) + replayed staggered entrance.
-- Wrapped here because love.draw / love.keypressed sit at LuaJIT's 60-upvalue limit.
M.Transition = require("src.ui.transition")
M.STATE_ACCENT = {
  title = "ko", kickoff = "ko", worldcup_setup = "wc", worldcup = "wc", league_setup = "lg", league = "lg",
  career_create = "cc", career = "cc", lan = "pvp", power_lab = "powers", progression = "progression",
  user_profile = "profile", settings = "set", training_menu = "tr",
}
do
  local drawBody = love.draw
  function love.draw()
    if state ~= M.lastState then
      if M.lastState and state ~= "boot" then
        local T = require("src.ui.theme")
        M.Transition.start(state == "title" and -1 or 1, T.mode[M.STATE_ACCENT[state] or "ko"])
        require("src.ui.anim").restartScreen()
      end
      M.lastState = state
    end
    drawBody()
    local sw, sh = love.graphics.getDimensions()
    M.Transition.draw(sw, sh, 16 * M.UI.grid(sw, sh))
  end
  local updateBody = love.update
  function love.update(dt)
    M.Transition.update(dt)
    return updateBody(dt)
  end
  local keyBody = love.keypressed
  function love.keypressed(k, sc, isrepeat)
    if state ~= "match" and state ~= "training_play" and state ~= "devlab" then   -- menu sound hooks
      if k == "up" or k == "down" or k == "left" or k == "right" then Audio.play("control", 0.28, 1.8)
      elseif k == "return" or k == "kpenter" or k == "space" then Audio.play("kick", 0.38, 1.35) end
    end
    return keyBody(k, sc, isrepeat)
  end
end
