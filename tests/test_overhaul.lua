-- tests/test_overhaul.lua
-- Automated headless verification for the src/ overhaul, utilities,
-- and all 11 Developer Mode sections + safety guards.

local function check(cond, name)
  if cond then
    print("PASS " .. name)
  else
    print("FAIL " .. name)
    os.exit(1)
  end
end

-- 1. Utilities
local MathUtils = require("src.utilities.math_utils")
local Formatting = require("src.utilities.formatting")
check(MathUtils.clamp(15, 0, 10) == 10, "utilities: clamp upper bound")
check(MathUtils.lerp(0, 100, 0.25) == 25, "utilities: lerp")
check(math.abs(MathUtils.distance2D(0, 0, 3, 4) - 5) < 1e-6, "utilities: distance2D")
local lx, ly, ft = MathUtils.predictLandingPoint(100, 200, 0, 100, 0, 100, 500)
check(ft > 0 and lx > 100 and ly == 200, "utilities: predictLandingPoint")
check(Formatting.formatClock(125) == "02:05", "utilities: formatClock")

-- 2. Developer Mode Dashboard & Release Guard
local DevState = require("src.developer.dashboard.dev_state")
local DevScenarios = require("src.developer.scenarios.dev_scenarios")
local DevInspectors = require("src.developer.inspectors.dev_inspectors")
local DevLabs = require("src.developer.labs.dev_labs")
local DevMode = require("src.developer.dashboard.dev_mode")

check(#DevMode.SECTIONS == 11, "devmode: all 11 dashboard sections registered")
DevState.releaseBuild = true
check(DevMode.init() == false, "devmode: releaseBuild=true blocks activation")
DevState.releaseBuild = false
check(DevMode.init() == true, "devmode: init succeeds in dev build")

-- 3. Match Testing Lab (all 14 presets)
check(#DevScenarios.PRESETS == 14, "devmode: all 14 match scenario presets exist")
local st = DevMode.getState()
for i = 1, #DevScenarios.PRESETS do
  local preset = DevScenarios.PRESETS[i]
  local m = DevScenarios.startScenario(preset.id, st.scenarioConfig)
  check(m ~= nil and m.isDevScenario == true and m.devScenarioId == preset.id,
    "devmode/scenario: " .. preset.id .. " initializes isolated real Match")
end

-- 4. Player Inspector + Temporary Overrides + Reset
local match = DevScenarios.startScenario("attack_half", st.scenarioConfig)
local p = match.players[1]
local origPace = p.attr and p.attr.pace
DevInspectors.setTemporaryPlayerAttribute(st, p, "pace", 99)
check(p.attr.pace == 99, "devmode/player-inspector: temporary attribute override applied")
local pSnap = DevInspectors.inspectPlayer(match, p, st)
check(pSnap.isTemporaryModified == true, "devmode/player-inspector: flags temporary modification")
DevState.resetPlayerOverrides(st, p)
check(p.attr.pace == origPace, "devmode/player-inspector: Reset Player restores original value")

-- 5. Ball Physics Lab (all 8 test actions + Reset)
check(#DevInspectors.BALL_ACTIONS == 8, "devmode/ball-lab: all 8 test actions registered")
for i = 1, #DevInspectors.BALL_ACTIONS do
  local act = DevInspectors.BALL_ACTIONS[i]
  DevInspectors.triggerBallAction(match, st, act.id)
  local bSnap = DevInspectors.inspectBall(match, st)
  check(bSnap.horizontalSpeed > 0, "devmode/ball-lab: action " .. act.id .. " launches real ball")
end
st.physics.gravity = 900
DevState.resetPhysicsDefaults(st)
check(st.physics.gravity == DevState.DEFAULT_PHYSICS.gravity, "devmode/ball-lab: Reset Physics Defaults works")

-- 6. AI Debugger (reasoning, pause, force action, role change, reset)
local aiP = match.players[12]
local origRole = aiP.role
local rep = DevInspectors.inspectAI(match, aiP, st)
check(rep and type(rep.reason) == "string" and #rep.reason > 10, "devmode/ai-debugger: produces plain-English reason")
DevInspectors.setAIPaused(st, aiP, true)
DevInspectors.forceAIAction(st, aiP, "clear")
DevInspectors.setAIRole(st, aiP, "FWD")
check(aiP.devAIPaused == true and aiP.devForcedAction == "clear" and aiP.role == "FWD", "devmode/ai-debugger: temporary AI controls apply")
DevState.resetAIOverride(st, aiP)
check(aiP.devAIPaused == nil and aiP.devForcedAction == nil and aiP.role == origRole, "devmode/ai-debugger: Reset AI State restores cleanly")

-- 7. Set-Piece Lab (all 5 types)
for i = 1, #DevScenarios.SET_PIECE_TYPES do
  local sp = DevScenarios.SET_PIECE_TYPES[i]
  DevScenarios.setupSetPiece(match, sp.id, 1, 860, 350)
  local info = DevScenarios.inspectSetPiece(match)
  check(info.ballX ~= nil and info.targetAngleDeg ~= nil, "devmode/set-piece-lab: " .. sp.id .. " geometry valid")
end

-- 8. Stadium/Presentation, Audio, Performance Monitor & Global Reset
DevLabs.triggerPresentationReaction(st, "confetti")
check(st.presentation.confettiActive == true, "devmode/stadium-lab: confetti reaction toggles")
DevLabs.triggerAudioTest(st, "kickoff_whistle", nil)
check(st.audio.lastEvent == "whistle_kickoff", "devmode/audio-lab: records triggered sound & event")
DevLabs.updatePerformance(st, 0.12, 1.2, 2.4, match)
check(st.perf.activePlayers == #match.players and st.perf.memoryKB > 0, "devmode/perf-monitor: samples telemetry")
DevState.resetTestEnvironment(st)
check(st.presentation.confettiActive == false and st.audio.lastEvent == "Reset", "devmode: Reset Test Environment restores cleanly")

print("ALL OVERHAUL & DEVELOPER MODE TESTS PASSED!")
