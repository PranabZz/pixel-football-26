-- game/crowd.lua — Multi-Layer Dynamic Football Stadium Crowd Atmosphere Engine.
-- Separates 3 independent crowd buses:
--   1. crowdAmbience  (2 overlapping, staggered, organically breathing continuous spectator beds)
--   2. crowdChants    (pre-match anthem, rhythmic supporter chants, post-goal celebration chants)
--   3. crowdReactions (event-driven home/away goal, boos, gasps, saves, anticipation, full-time)
-- Headless-testable (zero required love.* calls); blends smoothly underneath commentary.
local Env = require("src.data.environment")

local Crowd = {
  state = "normal",
  energy = 0.22,        -- 0..1 smoothed stadium energy
  ambienceVol = 0,      -- current effective ambience bus level (inspectable by tests)
  reactionsVol = 0,     -- current effective reaction bus level
  chantsVol = 0,        -- current effective chant bus level
  commDuck = 1.0,       -- smoothly ramped commentary duck factor (0.68..1.0)
  lastReaction = nil,   -- { kind, time, vol }
  lastChant = nil,      -- { kind, time }
  history = {},         -- recent crowd events (for tests)
}

local clockT = 0
local holdT = 0
local dipT = 0
local chantCooldown = 8.0
local attackReactCd = 0
local prematchChantDone = false
local lastShootoutState = nil
local lastShootoutRes = 0

-- LÖVE audio handles (only populated when love.audio is available)
local bedA, bedB = nil, nil
local activeReactSrc = nil
local activeChantSrc = nil
local reactGain = 0
local chantGain = 0
local pools = {}

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

local function loadStream(path)
  if not (love and love.audio and love.audio.newSource and love.filesystem and love.filesystem.getInfo) then
    return nil
  end
  if not love.filesystem.getInfo(path) then return nil end
  local ok, src = pcall(love.audio.newSource, path, "stream")
  return ok and src or nil
end

local function loadStatic(path)
  if not (love and love.audio and love.audio.newSource and love.filesystem and love.filesystem.getInfo) then
    return nil
  end
  if not love.filesystem.getInfo(path) then return nil end
  local ok, src = pcall(love.audio.newSource, path, "static")
  return ok and src or nil
end

function Crowd.init()
  -- Continuous overlapping spectator beds (staggered start offsets -> never feels like a short loop!)
  bedA = loadStream("assets/audio/crowd/mixkit_ambient_sports.mp3")
  bedB = loadStream("assets/audio/crowd/mixkit_crowd_murmur.mp3")
  if bedA then
    pcall(function() bedA:setLooping(true); bedA:setVolume(0); bedA:play() end)
  end
  if bedB then
    pcall(function()
      bedB:setLooping(true)
      bedB:setVolume(0)
      bedB:play()
      local dur = bedB:getDuration("seconds") or 40
      if dur > 20 then bedB:seek(17.3, "seconds") end
    end)
  end

  -- Reusable crowd reaction & chant pools (ElevenLabs Sound Generation + Mixkit variations)
  local defs = {
    goal_erupt        = { "assets/audio/crowd/el_crowd_goal_erupt.mp3", "assets/audio/crowd/mixkit_stadium_joy.mp3", "assets/audio/crowd/mixkit_crowd_victory.mp3" },
    goal_disappointed = { "assets/audio/crowd/el_crowd_disappointed.mp3", "assets/audio/crowd/mixkit_crowd_boo.mp3" },
    gasp              = { "assets/audio/crowd/el_crowd_gasp.mp3", "assets/audio/crowd/mixkit_crowd_yell.mp3" },
    boo_intense       = { "assets/audio/crowd/el_crowd_boo_intense.mp3", "assets/audio/crowd/mixkit_crowd_boo.mp3" },
    anticipation      = { "assets/audio/crowd/el_crowd_anticipation.mp3", "assets/audio/crowd/mixkit_crowd_stadium.mp3" },
    save_applause     = { "assets/audio/crowd/el_crowd_applause_save.mp3", "assets/audio/crowd/mixkit_stadium_applause.mp3" },
    chant_rhythm      = { "assets/audio/crowd/el_crowd_chant_rhythm.mp3", "assets/audio/crowd/mixkit_crowd_whistle.mp3" },
    chant_anthem      = { "assets/audio/crowd/el_crowd_chant_anthem.mp3", "assets/audio/crowd/mixkit_crowd_stadium.mp3" },
    chant_celebration = { "assets/audio/crowd/el_crowd_celebration_chant.mp3", "assets/audio/crowd/mixkit_crowd_victory.mp3" },
  }
  pools = {}
  for name, files in pairs(defs) do
    local list = {}
    for _, f in ipairs(files) do
      local src = loadStatic(f) or loadStream(f)
      if src then list[#list + 1] = src end
    end
    if #list > 0 then pools[name] = { list = list, idx = 0 } end
  end
end

function Crowd.resetMatch()
  Crowd.state = "normal"
  Crowd.energy = 0.22
  Crowd.commDuck = 1.0
  holdT = 0
  dipT = 0
  chantCooldown = 10.0
  attackReactCd = 0
  prematchChantDone = false
  lastShootoutState = nil
  lastShootoutRes = 0
  Crowd.lastReaction = nil
  Crowd.lastChant = nil
  Crowd.history = {}
  if activeReactSrc then pcall(activeReactSrc.stop, activeReactSrc); activeReactSrc = nil end
  if activeChantSrc then pcall(activeChantSrc.stop, activeChantSrc); activeChantSrc = nil end
  reactGain, chantGain = 0, 0
end

-- Stadium & competition atmosphere profile
function Crowd.profile(match)
  local venueId = match and match.venue or "packed_stadium"
  local vDef = Env.getVenue(venueId)
  local comp = (match and match.competition) or (match and match.broadcast and match.broadcast.compId) or "friendly"
  local compScale = (comp == "worldcup") and 1.18 or ((comp == "friendly") and 0.72 or 1.00)
  local chantRate = (comp == "worldcup") and 1.35 or ((comp == "friendly") and 0.55 or 1.00)

  local isEmpty = (venueId == "empty_stadium") or ((vDef.crowdGain or 1) <= 0.08)
  local isSmall = (venueId == "mountain_ground" or venueId == "basantapur_street" or venueId == "backyard")
  local venueGain = isEmpty and 0.04 or (vDef.crowdGain or 1.0)
  if isSmall then chantRate = chantRate * 0.35 end
  if isEmpty then chantRate = 0 end

  return {
    venueId = venueId,
    comp = comp,
    venueGain = venueGain,
    compScale = compScale,
    chantRate = chantRate,
    isEmpty = isEmpty,
    isSmall = isSmall,
    pitch = isSmall and 1.04 or 0.97, -- wider reverberant pitch on large stadiums, tighter on small grounds
  }
end

-- Evaluate current continuous stadium state & target energy from live match context
function Crowd.evaluateState(match, isReplay)
  if not match then return "normal", 0.20 end
  if isReplay then return "replay", 0.32 end
  local ph = match.phase
  if ph == "intro" then return "prematch", 0.44 end
  if ph == "goal" then
    if match.scorer == 1 then return "home_goal", 1.00 end
    return "away_goal", 0.14
  end
  if ph == "break" then return "halftime", 0.26 end
  if ph == "over" then
    local s1, s2 = match.score and match.score[1] or 0, match.score and match.score[2] or 0
    local so = match.shootout
    local homeWon = (so and so.done and so.winner == 1) or (s1 > s2)
    local awayWon = (so and so.done and so.winner == 2) or (s2 > s1)
    if homeWon then return "victory", 0.94 end
    if awayWon then return "defeat", 0.15 end
    return "draw", 0.38
  end
  if ph == "shootout" and match.shootout then
    local so = match.shootout
    if so.state == "aim" or so.state == "ready" then
      return (so.turn == 2) and "opp_penalty" or "penalty_suspense", (so.turn == 2) and 0.80 or 0.22
    end
    return "penalty_suspense", 0.28
  end
  if ph == "setpiece" and match.setpiece then
    local sp = match.setpiece
    if sp.kind == "penalty" then
      return (sp.team == 1) and "home_penalty" or "opp_penalty", (sp.team == 1) and 0.56 or 0.84
    elseif sp.kind == "freekick" then
      local gx = match:oppGoalX(sp.team)
      if math.abs(gx - sp.x) < 340 then
        return (sp.team == 1) and "home_freekick" or "opp_freekick", (sp.team == 1) and 0.62 or 0.72
      end
    elseif sp.kind == "corner" then
      return (sp.team == 1) and "home_corner" or "opp_corner", (sp.team == 1) and 0.68 or 0.52
    end
  end

  -- Continuous organic buildup as Home (team 1) attacks toward opponent box!
  local b = match.ball
  if b then
    local atkX = match:oppGoalX(1)
    local distToOppGoal = math.abs(atkX - b.x)
    local inBox = (distToOppGoal < 195 and math.abs(b.y - match.H * 0.5) < 175)
    local inAttThird = (distToOppGoal < match.W * 0.34)
    local homePoss = (b.owner and b.owner.team == 1) or (not b.owner and b.lastTouch and b.lastTouch.team == 1)
    if homePoss and inBox then
      return "home_box_attack", 0.84
    elseif homePoss and inAttThird then
      local prog = clamp(1 - (distToOppGoal / (match.W * 0.34)), 0, 1)
      return "home_attack", 0.44 + prog * 0.30
    end
  end

  local mMin = match.clockInfo and (select(1, match:clockInfo()) or 0) or 0
  if mMin >= 82 and math.abs((match.score[1] or 0) - (match.score[2] or 0)) <= 1 then
    return "late_tension", 0.58
  end
  return "normal", 0.24
end

local function pickPoolSource(poolName)
  local p = pools[poolName]
  if not p or #p.list == 0 then return nil end
  p.idx = (p.idx % #p.list) + 1
  local base = p.list[p.idx]
  local ok, cloned = pcall(base.clone, base)
  return (ok and cloned) or base
end

function Crowd.triggerReaction(kind, vol, holdSec, match)
  local prof = Crowd.profile(match)
  Crowd.lastReaction = { kind = kind, time = clockT, vol = vol or 0.75 }
  Crowd.history[#Crowd.history + 1] = { bus = "reaction", kind = kind, time = clockT, empty = prof.isEmpty }
  if #Crowd.history > 60 then table.remove(Crowd.history, 1) end

  if kind == "goal_disappointed" then
    dipT = math.max(dipT, holdSec or 5.2)
    holdT = 0
  else
    holdT = math.max(holdT, holdSec or 2.4)
  end
  if prof.isEmpty then return false end

  local src = pickPoolSource(kind)
  if src then
    if activeReactSrc then pcall(activeReactSrc.stop, activeReactSrc) end
    activeReactSrc = src
    reactGain = clamp((vol or 0.75) * prof.venueGain * prof.compScale, 0, 1.15)
    pcall(function()
      src:setPitch(prof.pitch * (0.98 + ((clockT * 13) % 5) * 0.01))
      src:setVolume(0)
      src:play()
    end)
  end
  return true
end

function Crowd.triggerChant(kind, vol, match)
  local prof = Crowd.profile(match)
  if prof.isEmpty or prof.chantRate <= 0 then return false end
  Crowd.lastChant = { kind = kind, time = clockT }
  Crowd.history[#Crowd.history + 1] = { bus = "chant", kind = kind, time = clockT }
  if #Crowd.history > 60 then table.remove(Crowd.history, 1) end

  local src = pickPoolSource(kind)
  if src then
    if activeChantSrc then pcall(activeChantSrc.stop, activeChantSrc) end
    activeChantSrc = src
    chantGain = clamp((vol or 0.55) * prof.venueGain * prof.compScale, 0, 0.95)
    pcall(function()
      src:setPitch(prof.pitch)
      src:setVolume(0)
      src:play()
    end)
  end
  return true
end

-- Event hooks called synchronously on the exact match timeline (NEVER waits for commentary!)
function Crowd.onGoal(match, scorerTeam, goalKind)
  if scorerTeam == 1 then
    local boost = (goalKind == "late_winner" or goalKind == "equalizer") and 1.0 or 0.92
    Crowd.energy = 1.0
    Crowd.triggerReaction("goal_erupt", boost, 5.8, match)
    Crowd.triggerChant("chant_celebration", 0.68, match)
    chantCooldown = 16.0
  else
    Crowd.energy = 0.14
    Crowd.triggerReaction("goal_disappointed", 0.68, 5.5, match)
    if activeChantSrc then pcall(activeChantSrc.stop, activeChantSrc); activeChantSrc = nil end
    chantCooldown = 18.0
  end
end

function Crowd.onCloseMiss(match)
  Crowd.triggerReaction("gasp", 0.80, 2.6, match)
end

function Crowd.onSave(match)
  Crowd.triggerReaction("save_applause", 0.72, 2.4, match)
end

function Crowd.onSetPiece(match, kind, team)
  if kind == "penalty" then
    if team == 2 then
      Crowd.triggerReaction("boo_intense", 0.88, 4.2, match)
    else
      Crowd.triggerReaction("save_applause", 0.58, 2.2, match)
    end
  elseif kind == "freekick" then
    if team == 2 then
      Crowd.triggerReaction("boo_intense", 0.62, 2.8, match)
    else
      Crowd.triggerReaction("save_applause", 0.52, 2.2, match)
    end
  elseif kind == "corner" and team == 1 then
    Crowd.triggerReaction("anticipation", 0.62, 2.6, match)
  end
end

function Crowd.onFulltime(match)
  local s1, s2 = match and match.score and match.score[1] or 0, match and match.score and match.score[2] or 0
  local so = match and match.shootout
  local homeWon = (so and so.done and so.winner == 1) or (s1 > s2)
  local awayWon = (so and so.done and so.winner == 2) or (s2 > s1)
  if homeWon then
    Crowd.triggerReaction("goal_erupt", 0.92, 6.0, match)
    Crowd.triggerChant("chant_celebration", 0.72, match)
  elseif awayWon then
    Crowd.triggerReaction("goal_disappointed", 0.58, 4.5, match)
  end
end

-- Smooth frame update across all 3 crowd buses (ambience, reactions, chants)
function Crowd.update(dt, inMatch, audienceScene, match, isReplay, commSpeaking, masterGain, busVols)
  dt = dt or 0.016
  clockT = clockT + dt
  busVols = busVols or {}
  local ambBus = busVols.ambience or 1.0
  local reactBus = busVols.reactions or 1.0
  local chantBus = busVols.chants or 1.0

  -- Smooth commentary ducking (never snaps abruptly; never silences the crowd!)
  local duckTarget = commSpeaking and 0.68 or 1.0
  Crowd.commDuck = Crowd.commDuck + (duckTarget - Crowd.commDuck) * math.min(1, dt * 3.5)
  local replayDuck = isReplay and 0.58 or 1.0
  local prof = Crowd.profile(match)

  if inMatch and match then
    local st, target = Crowd.evaluateState(match, isReplay)
    Crowd.state = st

    -- Pre-match anthem singing before kickoff
    if st == "prematch" and not prematchChantDone then
      prematchChantDone = true
      Crowd.triggerChant("chant_anthem", 0.58, match)
    end

    -- Penalty shootout suspense & immediate outcome reaction
    if match.phase == "shootout" and match.shootout then
      local so = match.shootout
      if (so.state == "aim" or so.state == "ready") and lastShootoutState ~= so.state then
        lastShootoutState = so.state
        if so.turn == 2 then
          Crowd.triggerReaction("boo_intense", 0.84, 3.2, match)
        end
      elseif so.lastOutcome and (so.resultSeq or 0) ~= lastShootoutRes then
        lastShootoutRes = so.resultSeq or (lastShootoutRes + 1)
        lastShootoutState = "result"
        local homeKick = (so.turn == 1)
        if so.lastOutcome == "goal" or so.lastOutcome == "scored" then
          Crowd.onGoal(match, homeKick and 1 or 2, "ordinary")
        elseif so.lastOutcome == "saved" or so.lastOutcome == "save" then
          if homeKick then Crowd.onCloseMiss(match) else Crowd.onSave(match) end
        else
          if homeKick then Crowd.onCloseMiss(match) else Crowd.triggerReaction("goal_erupt", 0.72, 2.8, match) end
        end
      end
    end

    -- Gradual excitement swell when home team enters penalty area
    attackReactCd = math.max(0, attackReactCd - dt)
    if st == "home_box_attack" and attackReactCd <= 0 then
      attackReactCd = 6.5
      Crowd.triggerReaction("anticipation", 0.56, 2.2, match)
    end

    -- Organic periodic supporter chants during open play (never spams; respects venue & competition)
    chantCooldown = math.max(0, chantCooldown - dt * prof.chantRate)
    if chantCooldown <= 0 and match.phase == "play" and dipT <= 0 and not prof.isEmpty then
      chantCooldown = 16.0 + ((clockT * 7) % 10)
      Crowd.triggerChant("chant_rhythm", 0.44, match)
    end

    if dipT > 0 then
      dipT = math.max(0, dipT - dt)
      target = math.min(target, 0.14)
    elseif holdT > 0 then
      holdT = math.max(0, holdT - dt)
      target = math.max(target, Crowd.energy * 0.93)
    end
    local rate = (target > Crowd.energy) and 2.4 or 1.15 -- rises eagerly on attacks, settles smoothly!
    Crowd.energy = Crowd.energy + (target - Crowd.energy) * math.min(1, dt * rate)
  else
    Crowd.state = "normal"
    Crowd.energy = Crowd.energy + (0 - Crowd.energy) * math.min(1, dt * 1.6)
    holdT = math.max(0, holdT - dt)
    dipT = math.max(0, dipT - dt)
  end

  -- Organic breathing LFOs (two non-harmonic periods: 11.3s & 17.7s so crowd never sounds static!)
  local breathA = 0.90 + 0.10 * math.sin(clockT * (2 * math.pi / 11.3))
  local breathB = 0.88 + 0.12 * math.sin(clockT * (2 * math.pi / 17.7) + 1.4)

  local baseAmb = inMatch and ((0.16 + Crowd.energy * 0.36) * prof.venueGain * prof.compScale * replayDuck * Crowd.commDuck)
    or (audienceScene and (0.10 * prof.venueGain) or 0)
  Crowd.ambienceVol = clamp(masterGain * ambBus * baseAmb, 0, 1)

  if bedA then pcall(function()
    bedA:setVolume(clamp(Crowd.ambienceVol * 0.72 * breathA, 0, 1))
    if not bedA:isPlaying() then bedA:play() end
  end) end
  if bedB then pcall(function()
    -- Second murmur layer rises slightly more during calm possession & breathes out of phase with bedA
    bedB:setVolume(clamp(Crowd.ambienceVol * 0.56 * breathB, 0, 1))
    if not bedB:isPlaying() then bedB:play() end
  end) end

  -- Update active crowd reaction channel with smooth ducking
  if activeReactSrc then
    local playing = false
    pcall(function() playing = activeReactSrc:isPlaying() end)
    if playing then
      Crowd.reactionsVol = clamp(masterGain * reactBus * reactGain * replayDuck * Crowd.commDuck, 0, 1)
      pcall(function() activeReactSrc:setVolume(Crowd.reactionsVol) end)
    else
      activeReactSrc = nil
      Crowd.reactionsVol = 0
    end
  else
    Crowd.reactionsVol = 0
  end

  -- Update active crowd chant channel (sits subtly beneath commentary)
  if activeChantSrc then
    local playing = false
    pcall(function() playing = activeChantSrc:isPlaying() end)
    if playing then
      Crowd.chantsVol = clamp(masterGain * chantBus * chantGain * replayDuck * (Crowd.commDuck * 0.92), 0, 1)
      pcall(function() activeChantSrc:setVolume(Crowd.chantsVol) end)
    else
      activeChantSrc = nil
      Crowd.chantsVol = 0
    end
  else
    Crowd.chantsVol = 0
  end
end

return Crowd
