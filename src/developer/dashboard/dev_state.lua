-- src/developer/dev_state.lua
-- Isolated state container and safety layer for Developer Mode.
-- Guarantees:
--   1. Disabled by default; never alters normal gameplay when inactive.
--   2. Release-build guard (DevState.releaseBuild = true blocks activation).
--   3. All player attribute, ball physics, and AI edits are strictly temporary
--      and reversible via Reset functions — permanent team/player data is never mutated.

local DevState = {}

-- Set to true in release builds to prevent Developer Mode from opening.
DevState.releaseBuild = false

-- Default ball physics parameters used by the Ball Physics Lab.
DevState.DEFAULT_PHYSICS = {
  shotPower = 0.78,      -- Normalized kick power [0.1 .. 1.0]
  launchElevation = 0.25,-- Normalized vertical loft [0.0 .. 1.0]
  directionDeg = 0,      -- Kick aim angle in degrees (-180 .. 180)
  curve = 0.0,           -- Lateral curl [-1.0 .. 1.0]
  spin = 0.0,            -- Magnus spin rate (rad/s equivalent)
  gravity = 520,         -- Downward acceleration (px/s^2)
  airResistance = 0.992, -- Per-tick aerodynamic drag factor
  groundFriction = 0.965,-- Per-tick grass rolling friction factor
  bounceStrength = 0.54, -- Vertical restitution coefficient [0.1 .. 0.95]
}

-- Human-readable explanations for every Ball Physics Lab parameter.
DevState.PHYSICS_HELP = {
  shotPower = "Scales initial horizontal launch speed of the ball.",
  launchElevation = "Controls vertical launch velocity (vz) for chips and lobs.",
  directionDeg = "Aim angle in degrees (0 = right, 90 = down, -90 = up).",
  curve = "Adds lateral Magnus bend to the ball's flight path.",
  spin = "Rotational spin rate applied on contact; amplifies swerve.",
  gravity = "Downward acceleration (px/s^2). Higher = faster drop.",
  airResistance = "Drag multiplier while airborne. Lower = ball slows faster.",
  groundFriction = "Rolling drag on grass. Lower = ball stops sooner.",
  bounceStrength = "Energy retained on ground bounce (0.54 = 54% of vertical speed).",
}

-- Visual debug overlay flags for Ball Physics & Match labs.
DevState.DEFAULT_VISUALS = {
  trajectoryLine = true,
  predictedLanding = true,
  ballShadow = true,
  heightIndicator = true,
  velocityVector = true,
  collisionPoints = false,
  interactionRadius = false,
}

--- Check whether Developer Mode is permitted in this build.
--- @return boolean
function DevState.isAllowed()
  return not DevState.releaseBuild
end

--- Create a fresh, isolated Developer Mode state table.
--- @return table state
function DevState.new()
  local state = {
    enabled = false,
    activeSection = 1, -- 1..11 matching the 11 dashboard sections
    mobileDrawerOpen = false,
    activeMatch = nil,
    activeScenarioId = "kickoff",
    -- Match Testing Lab configuration
    scenarioConfig = {
      homeTeamIndex = 1,
      awayTeamIndex = 2,
      controlledTeam = 1, -- 1 = Home, 2 = Away, 0 = AI vs AI
      matchTimeSeconds = 0,
      homeScore = 0,
      awayScore = 0,
      weatherId = "sunny",
      stadiumId = "arena",
    },
    -- Player Inspector state
    selectedPlayerIndex = 1,
    -- Map of player -> { originalAttr = { ... }, overrides = { ... } }
    playerOverrides = {},
    -- Ball Physics Lab state
    physics = {},
    visuals = {},
    ballTrail = {},
    lastBallAction = "None",
    -- AI Debugger state
    selectedAIPlayerIndex = 12,
    aiOverrides = {}, -- Map of player -> { paused=bool, forcedAction=str|nil, role=str|nil, originalRole=str }
    -- Set-Piece Lab state
    setPieceType = "free_kick", -- free_kick | corner | goal_kick | throw_in | penalty
    setPieceTeam = 1,
    setPieceX = 820,
    setPieceY = 350,
    -- Stadium & Presentation Lab state
    presentation = {
      stadiumId = "arena",
      weatherId = "sunny",
      timeOfDay = "day",       -- day | sunset | night
      lighting = 1.0,
      crowdDensity = 1.0,
      lastReaction = "Idle",
      confettiActive = false,
      replayPreview = false,
      broadcastIntroPreview = false,
    },
    -- Audio Testing Lab state
    audio = {
      volumes = {
        master = 0.85,
        crowd = 0.75,
        sfx = 0.90,
        referee = 0.95,
        commentary = 0.85,
      },
      lastSound = "None",
      lastEvent = "None",
    },
    -- Performance Monitor ring buffer (fixed 60 samples, zero per-frame table alloc)
    perf = {
      sampleCount = 60,
      index = 1,
      fpsSamples = {},
      frameMsSamples = {},
      fps = 60,
      frameMs = 16.67,
      updateMs = 0,
      renderMs = 0,
      memoryKB = 0,
      activePlayers = 0,
      activeParticles = 0,
      activeSounds = 0,
      loadedTextures = 0,
      gameState = "devlab",
      sampleTimer = 0,
    },
  }
  DevState.resetPhysicsDefaults(state)
  for i = 1, state.perf.sampleCount do
    state.perf.fpsSamples[i] = 60
    state.perf.frameMsSamples[i] = 16.67
  end
  return state
end

--- Restore all Ball Physics Lab parameters and visual toggles to defaults.
--- @param state table Developer Mode state.
function DevState.resetPhysicsDefaults(state)
  for key, value in pairs(DevState.DEFAULT_PHYSICS) do
    state.physics[key] = value
  end
  for key, value in pairs(DevState.DEFAULT_VISUALS) do
    state.visuals[key] = value
  end
  state.ballTrail = {}
  state.lastBallAction = "Reset to defaults"
end

--- Restore a single player's temporarily modified attributes to their original values.
--- @param state table Developer Mode state.
--- @param player table Player entity from Match.
function DevState.resetPlayerOverrides(state, player)
  if not player then return end
  local record = state.playerOverrides[player]
  if not record then return end
  if player.attr and record.originalAttr then
    for key in pairs(record.overrides or {}) do
      if key ~= "stamina" then
        player.attr[key] = record.originalAttr[key]
      end
    end
    for key, value in pairs(record.originalAttr) do
      player.attr[key] = value
    end
  end
  if record.originalStamina ~= nil then
    player.stamina = record.originalStamina
  end
  state.playerOverrides[player] = nil
end

--- Restore every temporarily modified player back to their original attributes.
--- @param state table Developer Mode state.
function DevState.resetAllPlayerOverrides(state)
  local players = {}
  for player in pairs(state.playerOverrides) do
    players[#players + 1] = player
  end
  for i = 1, #players do
    DevState.resetPlayerOverrides(state, players[i])
  end
end

--- Restore a single AI player's temporary overrides (pause, forced action, role).
--- @param state table Developer Mode state.
--- @param player table Player entity.
function DevState.resetAIOverride(state, player)
  if not player then return end
  local record = state.aiOverrides[player]
  if not record then return end
  if record.originalRole ~= nil then
    player.role = record.originalRole
  end
  player.devAIPaused = nil
  player.devForcedAction = nil
  state.aiOverrides[player] = nil
end

--- Reset the entire Developer Mode test environment safely.
--- @param state table Developer Mode state.
function DevState.resetTestEnvironment(state)
  DevState.resetAllPlayerOverrides(state)
  local aiPlayers = {}
  for player in pairs(state.aiOverrides) do
    aiPlayers[#aiPlayers + 1] = player
  end
  for i = 1, #aiPlayers do
    DevState.resetAIOverride(state, aiPlayers[i])
  end
  DevState.resetPhysicsDefaults(state)
  state.presentation.timeOfDay = "day"
  state.presentation.lighting = 1.0
  state.presentation.crowdDensity = 1.0
  state.presentation.confettiActive = false
  state.presentation.replayPreview = false
  state.presentation.broadcastIntroPreview = false
  state.presentation.lastReaction = "Reset"
  state.audio.lastSound = "None"
  state.audio.lastEvent = "Reset"
end

return DevState
