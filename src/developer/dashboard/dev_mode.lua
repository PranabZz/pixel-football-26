-- src/developer/dev_mode.lua
-- Professional In-Game Developer Mode Dashboard (12 Sections).
-- Entry point:
--   - CLI:  love . --dev
--   - Key:  F10 (disabled automatically if DevState.releaseBuild == true)
-- Layout:
--   - Desktop (width >= 720): persistent left sidebar + live content panel.
--   - Mobile  (width < 720):  touch-friendly top bar + collapsible section drawer.

local DevState      = require("src.developer.dashboard.dev_state")
local DevScenarios  = require("src.developer.scenarios.dev_scenarios")
local DevInspectors = require("src.developer.inspectors.dev_inspectors")
local DevLabs       = require("src.developer.labs.dev_labs")
local RulesLab      = require("src.developer.labs.rules_lab")
local SetupInspector = require("src.developer.inspectors.setup_inspector")
local Match         = require("src.gameplay.match.match")
local Audio         = require("src.audio.audio_manager")
local Formatting    = require("src.utilities.formatting")

local DevMode = {}

-- Developer Mode Dashboard sections (12 = rules & curve lab, 13 = setup / unlock / skill inspectors).
DevMode.SECTIONS = {
  { id = "match_testing",  title = "1. Match Testing",       desc = "Launch 14 real match situations without playing a full game." },
  { id = "player_inspect", title = "2. Player Inspector",    desc = "Inspect any player live and apply temporary attribute tweaks." },
  { id = "ball_physics",   title = "3. Ball Physics Lab",    desc = "Test real ballistics, curl, loft, gravity, and trajectory visuals." },
  { id = "ai_debugger",    title = "4. AI Debugger",         desc = "Inspect AI decisions, scores, and apply temporary AI overrides." },
  { id = "set_piece_lab",  title = "5. Set-Piece Lab",       desc = "Place and test real free kicks, corners, penalties, goal kicks & throw-ins." },
  { id = "training_lab",   title = "6. Training & Gameplay", desc = "Run live training drills and gameplay experiments." },
  { id = "stadium_lab",    title = "7. Stadium & Present.",  desc = "Preview stadiums, weather, lighting, crowd reactions & confetti." },
  { id = "audio_lab",      title = "8. Audio Testing",       desc = "Trigger individual whistles, crowd, net & commentary SFX." },
  { id = "perf_monitor",   title = "9. Performance Monitor", desc = "Lightweight FPS, frame time, memory & entity telemetry." },
  { id = "state_inspect",  title = "10. Game State",         desc = "Inspect live match clock, phase, score, set-piece & isolation state." },
  { id = "settings",       title = "11. Settings & Reset",   desc = "Configure debug overlays, release guard & reset test environment." },
  { id = "rules_lab",      title = "12. Rules & Curve Lab",  desc = "Red cards, subs, formations & curve-shot paths on the real match engine. Touch inspector: F12." },
  { id = "setup_inspect",  title = "13. Setup & Skills",     desc = "Team selection, kits, match format, World Cup power unlock (sandbox) and skill-move inspectors." },
}

local state = DevState.new()
local uiButtons = {} -- Rebuilt each frame for clean mouse & touch hit-testing
local uiFonts = nil

--- Access the internal Developer Mode state (for tests and inspection).
function DevMode.getState()
  return state
end

--- Initialize Developer Mode and ensure an isolated sandbox match exists.
--- @param fonts table Optional LÖVE font table from main.lua.
function DevMode.init(fonts)
  if not DevState.isAllowed() then
    state.enabled = false
    return false
  end
  uiFonts = fonts
  state.enabled = true
  if not state.activeMatch then
    state.activeMatch = DevScenarios.startScenario(state.activeScenarioId, state.scenarioConfig)
  end
  return true
end

--- Select one of the 11 dashboard sections by index (1..11).
function DevMode.selectSection(index)
  if index >= 1 and index <= #DevMode.SECTIONS then
    state.activeSection = index
    state.mobileDrawerOpen = false
  end
end

--- Update Developer Mode (steps the isolated sandbox match & performance monitor).
function DevMode.update(dt)
  if not state.enabled then return end
  local t0 = (love and love.timer and love.timer.getTime) and love.timer.getTime() or 0

  if state.activeMatch then
    -- Step real Match simulation (isolated via isDevScenario = true)
    pcall(Match.update, state.activeMatch, math.min(dt or (1 / 60), 0.05), {})
    -- Record ball trail for Ball Physics Lab visual debugging
    local b = state.activeMatch.ball
    if b then
      local trail = state.ballTrail
      trail[#trail + 1] = { x = b.x, y = b.y, z = b.z or 0 }
      if #trail > 48 then table.remove(trail, 1) end
    end
  end

  local t1 = (love and love.timer and love.timer.getTime) and love.timer.getTime() or t0
  DevLabs.updatePerformance(state, dt, (t1 - t0) * 1000, state.perf.renderMs, state.activeMatch)
end

-- Helper to register a clickable/touchable button during draw()
local function drawButton(x, y, w, h, label, active, onClick)
  uiButtons[#uiButtons + 1] = { x = x, y = y, w = w, h = h, onClick = onClick }
  if active then
    love.graphics.setColor(0.16, 0.48, 0.85, 1)
  else
    love.graphics.setColor(0.18, 0.21, 0.28, 1)
  end
  love.graphics.rectangle("fill", x, y, w, h, 4, 4)
  love.graphics.setColor(0.45, 0.55, 0.72, 0.8)
  love.graphics.rectangle("line", x, y, w, h, 4, 4)
  love.graphics.setColor(0.95, 0.97, 1.0, 1)
  love.graphics.print(label, x + 8, y + math.floor((h - 14) * 0.5))
end

--- Render the Developer Mode Dashboard (desktop sidebar or mobile drawer).
function DevMode.draw()
  if not state.enabled or not love or not love.graphics then return end
  local r0 = (love.timer and love.timer.getTime) and love.timer.getTime() or 0
  uiButtons = {}

  local screenW, screenH = love.graphics.getDimensions()
  local isMobileLayout = screenW < 720
  local sidebarW = isMobileLayout and 0 or 210
  local contentX = sidebarW + 14
  local contentW = screenW - contentX - 14

  -- Dark engineering toolkit background
  love.graphics.clear(0.08, 0.10, 0.14, 1)

  -- Desktop sidebar or Mobile top navigation bar
  if not isMobileLayout then
    love.graphics.setColor(0.11, 0.13, 0.18, 1)
    love.graphics.rectangle("fill", 0, 0, sidebarW, screenH)
    love.graphics.setColor(0.95, 0.82, 0.28, 1)
    love.graphics.print("DEVELOPER MODE", 12, 12)
    love.graphics.setColor(0.65, 0.72, 0.82, 1)
    love.graphics.print("F10 / ESC to exit", 12, 30)

    for i = 1, #DevMode.SECTIONS do
      local sec = DevMode.SECTIONS[i]
      drawButton(10, 52 + (i - 1) * 34, sidebarW - 20, 28, sec.title, state.activeSection == i, function()
        DevMode.selectSection(i)
      end)
    end
  else
    love.graphics.setColor(0.11, 0.13, 0.18, 1)
    love.graphics.rectangle("fill", 0, 0, screenW, 44)
    drawButton(8, 8, 96, 28, state.mobileDrawerOpen and "CLOSE MENU" or "SECTIONS", state.mobileDrawerOpen, function()
      state.mobileDrawerOpen = not state.mobileDrawerOpen
    end)
    love.graphics.setColor(0.95, 0.82, 0.28, 1)
    love.graphics.print(DevMode.SECTIONS[state.activeSection].title, 114, 15)
  end

  -- Section Header
  local sec = DevMode.SECTIONS[state.activeSection]
  local topY = isMobileLayout and 54 or 14
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.print(sec.title, contentX, topY)
  love.graphics.setColor(0.72, 0.78, 0.88, 1)
  love.graphics.print(sec.desc, contentX, topY + 20)

  -- Global Reset Test Environment button in top-right
  drawButton(screenW - 188, topY, 174, 26, "Reset Test Environment", false, function()
    DevState.resetTestEnvironment(state)
    state.activeMatch = DevScenarios.startScenario(state.activeScenarioId, state.scenarioConfig)
  end)

  local bodyY = topY + 50
  local match = state.activeMatch

  -- Render active section controls & telemetry
  if state.activeSection == 1 then
    -- 1. Match Testing Lab (14 scenarios)
    local cols = isMobileLayout and 2 or 3
    local btnW = math.floor((contentW - (cols - 1) * 8) / cols)
    for i = 1, #DevScenarios.PRESETS do
      local preset = DevScenarios.PRESETS[i]
      local col = (i - 1) % cols
      local row = math.floor((i - 1) / cols)
      drawButton(contentX + col * (btnW + 8), bodyY + row * 34, btnW, 28, preset.name, state.activeScenarioId == preset.id, function()
        state.activeScenarioId = preset.id
        state.activeMatch = DevScenarios.startScenario(preset.id, state.scenarioConfig)
      end)
    end
  elseif state.activeSection == 2 and match then
    -- 2. Player Inspector
    local player = match.players[state.selectedPlayerIndex] or match.players[1]
    local snap = DevInspectors.inspectPlayer(match, player, state)
    drawButton(contentX, bodyY, 110, 26, "< Prev Player", false, function()
      state.selectedPlayerIndex = ((state.selectedPlayerIndex - 2) % #match.players) + 1
    end)
    drawButton(contentX + 118, bodyY, 110, 26, "Next Player >", false, function()
      state.selectedPlayerIndex = (state.selectedPlayerIndex % #match.players) + 1
    end)
    drawButton(contentX + 236, bodyY, 110, 26, "Reset Player", false, function()
      DevState.resetPlayerOverrides(state, player)
    end)
    drawButton(contentX + 354, bodyY, 130, 26, "Reset All Attrs", false, function()
      DevState.resetAllPlayerOverrides(state)
    end)
    if snap then
      love.graphics.setColor(0.9, 0.95, 1, 1)
      love.graphics.print(string.format("%s (%s) | Role: %s | Pos: %s | Speed: %.1f | Stamina: %d%% %s",
        snap.name, snap.teamName, snap.role, Formatting.formatPoint2D(snap.x, snap.y),
        snap.speed, snap.stamina, snap.isTemporaryModified and "[TEMP MODIFIED]" or ""), contentX, bodyY + 36)
    end
  elseif state.activeSection == 3 and match then
    -- 3. Ball Physics Lab
    local bSnap = DevInspectors.inspectBall(match, state)
    if bSnap then
      love.graphics.setColor(0.9, 0.95, 1, 1)
      love.graphics.print(string.format("Ball: %s | V=(%.1f, %.1f, %.1f) | Spin=%.2f | State=%s | Last=%s",
        Formatting.formatPoint3D(bSnap.x, bSnap.y, bSnap.z), bSnap.vx, bSnap.vy, bSnap.vz,
        bSnap.spin, bSnap.state, state.lastBallAction), contentX, bodyY)
    end
    for i = 1, #DevInspectors.BALL_ACTIONS do
      local act = DevInspectors.BALL_ACTIONS[i]
      local col = (i - 1) % 4
      local row = math.floor((i - 1) / 4)
      drawButton(contentX + col * 145, bodyY + 28 + row * 34, 138, 28, act.label, state.lastBallAction == act.id, function()
        DevInspectors.triggerBallAction(match, state, act.id)
      end)
    end
    drawButton(contentX, bodyY + 104, 175, 28, "Reset Physics Defaults", false, function()
      DevState.resetPhysicsDefaults(state)
    end)
  elseif state.activeSection == 4 and match then
    -- 4. AI Debugger
    local aiPlayer = match.players[state.selectedAIPlayerIndex] or match.players[1]
    local rep = DevInspectors.inspectAI(match, aiPlayer, state)
    drawButton(contentX, bodyY, 110, 26, "< Prev AI", false, function()
      state.selectedAIPlayerIndex = ((state.selectedAIPlayerIndex - 2) % #match.players) + 1
    end)
    drawButton(contentX + 118, bodyY, 110, 26, "Next AI >", false, function()
      state.selectedAIPlayerIndex = (state.selectedAIPlayerIndex % #match.players) + 1
    end)
    drawButton(contentX + 236, bodyY, 120, 26, rep and rep.isPaused and "Resume AI" or "Pause AI", rep and rep.isPaused, function()
      DevInspectors.setAIPaused(state, aiPlayer, not (rep and rep.isPaused))
    end)
    drawButton(contentX + 364, bodyY, 120, 26, "Reset AI State", false, function()
      DevState.resetAIOverride(state, aiPlayer)
    end)
    if rep then
      love.graphics.setColor(0.9, 0.95, 1, 1)
      love.graphics.print(string.format("%s [%s] -> %s | Shoot=%.2f Pass=%.2f Clear=%.2f",
        rep.name, rep.tacticalRole, rep.intendedAction, rep.scores.shoot, rep.scores.pass, rep.scores.clear), contentX, bodyY + 36)
      love.graphics.setColor(0.75, 0.92, 0.78, 1)
      love.graphics.print("Reason: " .. rep.reason, contentX, bodyY + 56)
    end
  elseif state.activeSection == 5 and match then
    -- 5. Set-Piece Lab
    for i = 1, #DevScenarios.SET_PIECE_TYPES do
      local sp = DevScenarios.SET_PIECE_TYPES[i]
      drawButton(contentX + (i - 1) * 116, bodyY, 110, 28, sp.name, state.setPieceType == sp.id, function()
        state.setPieceType = sp.id
        DevScenarios.setupSetPiece(match, sp.id, state.setPieceTeam, state.setPieceX, state.setPieceY)
      end)
    end
    local info = DevScenarios.inspectSetPiece(match)
    love.graphics.setColor(0.9, 0.95, 1, 1)
    love.graphics.print(string.format("Kind: %s | Team: %d | Wall: %d | Target Angle: %.1f deg",
      info.kind or "none", info.attackingTeam or 1, info.wallCount or 0, info.targetAngleDeg or 0), contentX, bodyY + 40)
  elseif state.activeSection == 8 then
    -- 8. Audio Testing Lab
    love.graphics.setColor(0.9, 0.95, 1, 1)
    love.graphics.print("Last Sound: " .. state.audio.lastSound .. "  |  Event: " .. state.audio.lastEvent, contentX, bodyY)
    for i = 1, #DevLabs.AUDIO_TRIGGERS do
      local trg = DevLabs.AUDIO_TRIGGERS[i]
      local col = (i - 1) % 3
      local row = math.floor((i - 1) / 3)
      drawButton(contentX + col * 175, bodyY + 28 + row * 34, 168, 28, trg.label, false, function()
        DevLabs.triggerAudioTest(state, trg.id, Audio)
      end)
    end
  elseif state.activeSection == 9 then
    -- 9. Performance Monitor + Rolling Graph
    local perf = state.perf
    love.graphics.setColor(0.9, 0.95, 1, 1)
    love.graphics.print(string.format("FPS: %d | Frame: %.2fms | Update: %.2fms | Render: %.2fms | Mem: %d KB",
      perf.fps, perf.frameMs, perf.updateMs, perf.renderMs, perf.memoryKB), contentX, bodyY)
    love.graphics.print(string.format("Players: %d | Particles: %d | Sounds: %d | Textures: %d",
      perf.activePlayers, perf.activeParticles, perf.activeSounds, perf.loadedTextures), contentX, bodyY + 22)
    -- Rolling FPS bar graph
    local gx, gy, gw, gh = contentX, bodyY + 54, math.min(contentW, 360), 80
    love.graphics.setColor(0.12, 0.15, 0.22, 1)
    love.graphics.rectangle("fill", gx, gy, gw, gh)
    local barW = gw / perf.sampleCount
    for i = 1, perf.sampleCount do
      local sample = perf.fpsSamples[i] or 60
      local h = math.min(gh, (sample / 75) * gh)
      love.graphics.setColor(0.25, 0.82, 0.45, 0.9)
      love.graphics.rectangle("fill", gx + (i - 1) * barW, gy + gh - h, math.max(1, barW - 1), h)
    end
  elseif state.activeSection == 12 and match then
    RulesLab.draw(match, contentX, bodyY, contentW, drawButton)
  elseif state.activeSection == 13 then
    SetupInspector.draw(match, contentX, bodyY, contentW, drawButton)
  elseif state.activeSection == 10 then
    -- 10. Game State Inspector
    local gs = DevInspectors.inspectGameState(match, state)
    love.graphics.setColor(0.9, 0.95, 1, 1)
    love.graphics.print(string.format("Phase: %s | Clock: %s | Half: %d | Score: %s | Isolated: %s",
      gs.phase or "?", gs.clock or "00:00", gs.half or 1, gs.score or "0-0", tostring(gs.isIsolatedDevScenario)), contentX, bodyY)
  else
    -- Sections 6, 7, 11 summary & quick controls
    love.graphics.setColor(0.85, 0.90, 0.98, 1)
    love.graphics.print("Active Scenario: " .. tostring(state.activeScenarioId) .. " | Stadium: " .. state.presentation.stadiumId .. " | Weather: " .. state.presentation.weatherId, contentX, bodyY)
  end

  -- Mobile drawer overlay
  if isMobileLayout and state.mobileDrawerOpen then
    love.graphics.setColor(0.09, 0.11, 0.16, 0.97)
    love.graphics.rectangle("fill", 0, 44, math.min(260, screenW), screenH - 44)
    for i = 1, #DevMode.SECTIONS do
      drawButton(10, 52 + (i - 1) * 32, 236, 26, DevMode.SECTIONS[i].title, state.activeSection == i, function()
        DevMode.selectSection(i)
      end)
    end
  end

  local r1 = (love.timer and love.timer.getTime) and love.timer.getTime() or r0
  state.perf.renderMs = (r1 - r0) * 1000
end

local function handlePointerPress(x, y)
  for i = #uiButtons, 1, -1 do
    local b = uiButtons[i]
    if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
      if b.onClick then b.onClick() end
      return true
    end
  end
  return false
end

function DevMode.mousepressed(x, y, btn)
  if btn == 1 then handlePointerPress(x, y) end
end
function DevMode.mousemoved() end
function DevMode.mousereleased() end
function DevMode.touchpressed(_, x, y) handlePointerPress(x, y) end
function DevMode.touchmoved() end
function DevMode.touchreleased() end

function DevMode.keypressed(k)
  if k == "tab" then
    DevMode.selectSection((state.activeSection % #DevMode.SECTIONS) + 1)
  elseif tonumber(k) and tonumber(k) >= 1 and tonumber(k) <= 9 then
    DevMode.selectSection(tonumber(k))
  elseif k == "0" then
    DevMode.selectSection(10)
  elseif k == "-" then
    DevMode.selectSection(11)
  elseif k == "r" then
    state.activeMatch = DevScenarios.startScenario(state.activeScenarioId, state.scenarioConfig)
  end
end
function DevMode.keyreleased() end

return DevMode
