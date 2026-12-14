-- src/developer/dev_labs.lua
-- Stadium & Presentation Lab, Audio Testing Lab, and lightweight Performance Monitor.
-- Pure-Lua safe (works headlessly in tests; calls LÖVE APIs only when available).

local DevLabs = {}

-- Stadium & Presentation Lab options
DevLabs.STADIUMS = { "arena", "classic", "modern", "mountain", "basantapur", "backyard", "empty" }
DevLabs.WEATHERS = { "sunny", "rain", "snow", "overcast", "night_clear", "fog" }
DevLabs.TIMES_OF_DAY = { "day", "sunset", "night" }

-- Audio Testing Lab individual sound triggers
DevLabs.AUDIO_TRIGGERS = {
  { id = "kickoff_whistle",  label = "Kickoff Whistle",      category = "referee",    event = "whistle_kickoff" },
  { id = "foul_whistle",     label = "Foul Whistle",         category = "referee",    event = "whistle_foul" },
  { id = "fulltime_whistle", label = "Full-Time Whistle",    category = "referee",    event = "whistle_fulltime" },
  { id = "goal_net",         label = "Goal Net Sound",       category = "sfx",        event = "ball_net" },
  { id = "crowd_cheer",      label = "Crowd Cheering",       category = "crowd",      event = "crowd_cheer" },
  { id = "crowd_boo",        label = "Crowd Booing",         category = "crowd",      event = "crowd_boo" },
  { id = "home_goal",        label = "Home Goal Reaction",   category = "crowd",      event = "goal_home" },
  { id = "opp_goal",         label = "Opponent Goal React.", category = "crowd",      event = "goal_away" },
  { id = "commentary_goal",  label = "Commentary: Goal!",    category = "commentary", event = "commentary_goal" },
  { id = "ball_kick",        label = "Ball Strike SFX",      category = "sfx",        event = "ball_kick" },
}

--- Trigger a temporary stadium/presentation reaction (reversible via Reset).
function DevLabs.triggerPresentationReaction(devState, reactionId)
  if not devState then return end
  local pres = devState.presentation
  pres.lastReaction = reactionId
  if reactionId == "home_goal_celebration" or reactionId == "confetti" then
    pres.confettiActive = true
  elseif reactionId == "replay_camera" then
    pres.replayPreview = not pres.replayPreview
  elseif reactionId == "broadcast_intro" then
    pres.broadcastIntroPreview = not pres.broadcastIntroPreview
  end
end

--- Trigger an individual sound in the Audio Testing Lab and record what played.
--- Safely no-ops audio output in headless test mode while still updating state.
function DevLabs.triggerAudioTest(devState, triggerId, audioManager)
  if not devState then return end
  local found = nil
  for i = 1, #DevLabs.AUDIO_TRIGGERS do
    if DevLabs.AUDIO_TRIGGERS[i].id == triggerId then
      found = DevLabs.AUDIO_TRIGGERS[i]
      break
    end
  end
  if not found then return end
  devState.audio.lastSound = found.label
  devState.audio.lastEvent = found.event

  -- Forward to real Audio manager if running inside LÖVE
  if audioManager and love and love.audio then
    pcall(function()
      if audioManager.playEvent then
        audioManager.playEvent(found.event)
      elseif audioManager.play then
        audioManager.play(found.event)
      end
    end)
  end
end

--- Set a category volume in the Audio Testing Lab (0.0 .. 1.0).
function DevLabs.setAudioVolume(devState, category, volume)
  if not devState or not devState.audio.volumes[category] then return end
  local clamped = math.max(0, math.min(1, volume))
  devState.audio.volumes[category] = clamped
end

--- Update the lightweight Performance Monitor (samples at ~10 Hz to avoid overhead).
--- @param devState table Developer Mode state.
--- @param dt number Frame delta time in seconds.
--- @param updateMs number Measured update duration in ms (optional).
--- @param renderMs number Measured render duration in ms (optional).
--- @param match table Optional active Match instance.
function DevLabs.updatePerformance(devState, dt, updateMs, renderMs, match)
  if not devState or not devState.perf then return end
  local perf = devState.perf
  perf.sampleTimer = perf.sampleTimer + (dt or 0)
  if perf.sampleTimer < 0.1 then return end
  perf.sampleTimer = 0

  local safeDt = math.max(0.0001, dt or (1 / 60))
  perf.fps = (love and love.timer and love.timer.getFPS) and love.timer.getFPS() or math.floor(1 / safeDt + 0.5)
  perf.frameMs = safeDt * 1000
  perf.updateMs = updateMs or 0
  perf.renderMs = renderMs or 0
  perf.memoryKB = math.floor(collectgarbage("count") + 0.5)
  perf.activePlayers = (match and match.players) and #match.players or 0
  perf.activeParticles = (match and match.particles) and #match.particles or 0
  perf.activeSounds = (love and love.audio and love.audio.getActiveSourceCount) and love.audio.getActiveSourceCount() or 0
  if love and love.graphics and love.graphics.getStats then
    local stats = love.graphics.getStats()
    perf.loadedTextures = stats.images or 0
  end

  -- Write into fixed-size ring buffer (zero table allocations)
  perf.fpsSamples[perf.index] = perf.fps
  perf.frameMsSamples[perf.index] = perf.frameMs
  perf.index = (perf.index % perf.sampleCount) + 1
end

return DevLabs
