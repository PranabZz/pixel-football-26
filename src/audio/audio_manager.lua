-- Complete Football Match Audio Engine:
--   - Distinct multi-blast referee whistle patterns (kickoff, foul, freekick, indirect, penalty, HT, FT, restart)
--   - Dynamic net impact + Home Goal celebration vs Opponent Goal disappointment (groans + brief stadium hush)
--   - Context-aware crowd booing & spectator whistling (opponent FK/penalty) vs home support & anticipation
--   - 14-state smooth stadium crowd atmosphere blender with competition scaling (World Cup / League / Friendly)
--   - Replay audio ducking, Player & GK reactions, and independent volume buses (Master, Music, Crowd, Ball, Referee, Players)
--   - Event-driven, non-fatal in headless LuaJIT & Android.
local Env = require("src.data.environment")
local Commentary = require("src.audio.commentary")
local Crowd = require("src.audio.crowd_audio")
local Audio = {
  ready = false, muted = false,
  master = 0.85, music = 0.38, crowd = 0.72,
  crowdAmbience = 1.0, crowdReactions = 1.0, crowdChants = 0.85,
  ball = 0.85, referee = 0.85, players = 0.85, sfx = 0.85,
  commentary = 0.90, commentaryEnabled = true, commentaryVoice = "peter", commentaryLang = "en",
  currentCrowdState = "normal",
  lastDispatched = {},
  Crowd = Crowd,
}
local pools = {}
local ambience = nil
local musicSources, musicLevels = {}, { menu = 0, stadium = 0 }
local activeCrowdSrc = nil
local lastPlayed = {}
local pendingWhistles = {}
local crowdLevel, crowdHold, crowdDipT = 0.24, 0, 0
local lastGoalSeq = -1
local lastFanfareScene = nil

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local function loadSrc(path, kind)
  if not (love and love.audio and love.audio.newSource) then return nil end
  local ok, src = pcall(love.audio.newSource, path, kind or "static")
  return ok and src or nil
end

local function addPool(name, paths, count)
  local pool = {}
  for _, path in ipairs(paths) do
    local source = loadSrc(path, "static")
    if source then
      pool[#pool + 1] = source
      for _ = 2, count or 3 do
        local ok, copy = pcall(source.clone, source)
        if ok and copy then pool[#pool + 1] = copy end
      end
    end
  end
  pools[name] = pool
end

local function settingsPath() return "audio.cfg" end

function Audio.save()
  if not (love and love.filesystem and love.filesystem.write) then return end
  local body = ("master=%.3f\nmusic=%.3f\ncrowd=%.3f\nball=%.3f\nreferee=%.3f\nplayers=%.3f\nsfx=%.3f\nmuted=%d\ncommentary=%.3f\ncommentaryEnabled=%d\ncommentaryVoice=%s\ncommentaryLang=%s\n"):format(
    Audio.master, Audio.music, Audio.crowd, Audio.ball, Audio.referee, Audio.players, Audio.sfx, Audio.muted and 1 or 0,
    Audio.commentary, Audio.commentaryEnabled and 1 or 0, tostring(Audio.commentaryVoice or "peter"), tostring(Audio.commentaryLang or "en"))
  pcall(love.filesystem.write, settingsPath(), body)
end

function Audio.init()
  if not (love and love.audio and love.audio.newSource) then return false end
  if love.filesystem and love.filesystem.read then
    local ok, body = pcall(love.filesystem.read, settingsPath())
    if ok and body then
      for key, value in body:gmatch("([%w_]+)=([^\n]+)") do
        if key == "master" then Audio.master = clamp(tonumber(value) or Audio.master, 0, 1)
        elseif key == "music" then Audio.music = clamp(tonumber(value) or Audio.music, 0, 1)
        elseif key == "crowd" then Audio.crowd = clamp(tonumber(value) or Audio.crowd, 0, 1)
        elseif key == "ball" then Audio.ball = clamp(tonumber(value) or Audio.ball, 0, 1)
        elseif key == "referee" then Audio.referee = clamp(tonumber(value) or Audio.referee, 0, 1)
        elseif key == "players" then Audio.players = clamp(tonumber(value) or Audio.players, 0, 1)
        elseif key == "sfx" then Audio.sfx = clamp(tonumber(value) or Audio.sfx, 0, 1)
        elseif key == "muted" then Audio.muted = (value == "1")
        elseif key == "commentary" then Audio.commentary = clamp(tonumber(value) or Audio.commentary, 0, 1)
        elseif key == "commentaryEnabled" then Audio.commentaryEnabled = (value ~= "0")
        elseif key == "commentaryVoice" and Commentary.VOICES[value] then Audio.commentaryVoice = value
        elseif key == "commentaryLang" and Commentary.LANGUAGES[value] then Audio.commentaryLang = value end
      end
    end
  end
  Commentary.enabled = Audio.commentaryEnabled
  Commentary.volume = Audio.commentary
  Commentary.setVoice(Audio.commentaryVoice)
  Commentary.setLanguage(Audio.commentaryLang)
  Commentary.init()
  Crowd.init()

  -- Cohesive football stadium music (smooth fade-in/out; silent during live play)
  musicSources.menu    = loadSrc("assets/audio/music/pixabay_football_stadium_loop.ogg", "stream")
  musicSources.stadium = loadSrc("assets/audio/music/pixabay_football_stadium_loop.ogg", "stream")
  if musicSources.menu then pcall(function() musicSources.menu:setLooping(true); musicSources.menu:setVolume(0); musicSources.menu:play() end) end

  -- Ball contact & physics pools
  addPool("pass",         { "assets/audio/ball/mixkit_quick_kick.mp3" }, 4)
  addPool("kick",         { "assets/audio/ball/mixkit_quick_kick.mp3", "assets/audio/ball/mixkit_soccer_kick.mp3" }, 3)
  addPool("long_pass",    { "assets/audio/ball/mixkit_soccer_kick.mp3" }, 3)
  addPool("through",      { "assets/audio/ball/mixkit_soccer_kick.mp3" }, 3)
  addPool("clearance",    { "assets/audio/ball/mixkit_soccer_kick.mp3", "assets/audio/ball/mixkit_ball_hit.mp3" }, 3)
  addPool("low_shot",     { "assets/audio/ball/mixkit_soccer_kick.mp3", "assets/audio/ball/mixkit_ball_hit.mp3" }, 3)
  addPool("shot",         { "assets/audio/ball/mixkit_ball_hit.mp3", "assets/audio/ball/mixkit_soccer_kick.mp3" }, 3)
  addPool("power_impact", { "assets/audio/ball/mixkit_ball_hit.mp3" }, 2)
  addPool("header",       { "assets/audio/ball/mixkit_ball_hit.mp3" }, 2)
  addPool("volley",       { "assets/audio/ball/mixkit_soccer_kick.mp3", "assets/audio/ball/mixkit_ball_hit.mp3" }, 2)
  addPool("bicycle",      { "assets/audio/ball/mixkit_ball_hit.mp3" }, 2)
  addPool("bounce",       { "assets/audio/ball/mixkit_ball_bounce.mp3" }, 4)
  addPool("control",      { "assets/audio/ball/mixkit_ball_bounce.mp3" }, 3)
  addPool("dribble",      { "assets/audio/ball/mixkit_ball_bounce.mp3" }, 3)
  addPool("post",         { "assets/audio/ball/mixkit_post_hit.mp3" }, 2)
  addPool("crossbar",     { "assets/audio/ball/mixkit_post_hit.mp3" }, 2)
  addPool("net",          { "assets/audio/ball/mixkit_net_swish.mp3" }, 3)

  -- Referee whistles (distinct from spectator whistling!)
  addPool("whistle",      { "assets/audio/referee/mixkit_sports_whistle.mp3" }, 3)
  addPool("kickoff",      { "assets/audio/referee/mixkit_sports_whistle.mp3" }, 2)
  addPool("foul_whistle", { "assets/audio/referee/mixkit_sports_whistle.mp3", "assets/audio/referee/mixkit_long_whistle.mp3" }, 2)
  addPool("halftime",     { "assets/audio/referee/mixkit_long_whistle.mp3", "assets/audio/referee/mixkit_sports_whistle.mp3" }, 2)
  addPool("fulltime",     { "assets/audio/referee/mixkit_long_whistle.mp3", "assets/audio/referee/mixkit_sports_whistle.mp3" }, 2)

  -- Players & Goalkeeper (routed to Audio.players bus)
  addPool("tackle",       { "assets/audio/players/mixkit_grass_slide.mp3", "assets/audio/players/mixkit_body_collision.mp3" }, 3)
  addPool("collision",    { "assets/audio/players/mixkit_body_collision.mp3" }, 3)
  addPool("keeper_catch", { "assets/audio/goalkeeper/mixkit_glove_catch.mp3" }, 2)
  addPool("keeper_punch", { "assets/audio/goalkeeper/mixkit_glove_punch.mp3" }, 2)
  addPool("keeper_parry", { "assets/audio/goalkeeper/mixkit_glove_punch.mp3", "assets/audio/ball/mixkit_ball_bounce.mp3" }, 2)
  addPool("gk_call",      { "assets/audio/crowd/mixkit_crowd_yell.mp3" }, 2)
  addPool("player_react", { "assets/audio/crowd/mixkit_crowd_yell.mp3" }, 2)

  -- Crowd reactions, spectator whistles, goals & presentation
  addPool("crowd_roar",       { "assets/audio/crowd/mixkit_crowd_stadium.mp3", "assets/audio/crowd/mixkit_crowd_victory.mp3" }, 2)
  addPool("crowd_goal",       { "assets/audio/crowd/mixkit_crowd_victory.mp3", "assets/audio/crowd/mixkit_stadium_joy.mp3" }, 2)
  addPool("crowd_late_goal",  { "assets/audio/crowd/mixkit_crowd_victory.mp3", "assets/audio/crowd/mixkit_stadium_joy.mp3" }, 2)
  addPool("goal_celebration", { "assets/audio/goals/mixkit_goal_celebration.mp3" }, 2)
  addPool("crowd_shot",       { "assets/audio/crowd/mixkit_crowd_yell.mp3", "assets/audio/crowd/mixkit_crowd_stadium.mp3" }, 2)
  addPool("crowd_gasp",       { "assets/audio/crowd/mixkit_crowd_boo.mp3", "assets/audio/crowd/mixkit_crowd_yell.mp3" }, 2)
  addPool("crowd_applause",   { "assets/audio/crowd/mixkit_stadium_applause.mp3", "assets/audio/crowd/mixkit_crowd_stadium.mp3" }, 2)
  addPool("crowd_boo",        { "assets/audio/crowd/mixkit_crowd_boo.mp3" }, 2)
  addPool("crowd_whistle",    { "assets/audio/crowd/mixkit_crowd_whistle.mp3" }, 2)
  addPool("crowd_murmur",     { "assets/audio/crowd/mixkit_crowd_murmur.mp3" }, 2)
  addPool("substitution",     { "assets/audio/crowd/mixkit_stadium_applause.mp3" }, 2)
  addPool("fanfare",          { "assets/audio/presentation/mixkit_fanfare.mp3" }, 2)

  Audio.ready = true
  return true
end

function Audio.settings()
  return {
    master = Audio.master, music = Audio.music, crowd = Audio.crowd,
    ball = Audio.ball, referee = Audio.referee, players = Audio.players,
    sfx = Audio.sfx, muted = Audio.muted,
    commentary = Audio.commentary, commentaryEnabled = Audio.commentaryEnabled,
    commentaryVoice = Audio.commentaryVoice, commentaryLang = Audio.commentaryLang,
  }
end

function Audio.set(key, value)
  if key == "muted" then Audio.muted = not not value
  elseif key == "commentaryEnabled" then Audio.commentaryEnabled = not not value; Commentary.enabled = Audio.commentaryEnabled; if not Audio.commentaryEnabled then Commentary.stop() end
  elseif key == "commentaryVoice" and Commentary.VOICES[value] then Audio.commentaryVoice = value; Commentary.setVoice(value)
  elseif key == "commentaryLang" and Commentary.LANGUAGES[value] then Audio.commentaryLang = value; Commentary.setLanguage(value)
  elseif key == "commentary" then Audio.commentary = clamp(tonumber(value) or Audio.commentary, 0, 1); Commentary.volume = Audio.commentary
  elseif Audio[key] ~= nil then Audio[key] = clamp(tonumber(value) or Audio[key], 0, 1)
  else return end
  Audio.save()
end

function Audio.adjust(key, delta)
  if Audio[key] ~= nil and type(Audio[key]) == "number" then
    Audio.set(key, clamp(Audio[key] + delta, 0, 1))
  end
end

local function busLevelFor(name)
  if name == "whistle" or name == "kickoff" or name == "foul_whistle" or name == "halftime" or name == "fulltime" then
    return Audio.referee
  elseif name:match("^crowd_") or name == "goal_celebration" or name == "substitution" then
    return Audio.crowd
  elseif name == "tackle" or name == "collision" or name == "keeper_catch" or name == "keeper_punch"
      or name == "keeper_parry" or name == "gk_call" or name == "player_react" then
    return Audio.players
  elseif name == "fanfare" then
    return Audio.music
  end
  return Audio.ball
end

local COOLDOWNS = {
  pass = 0.08, kick = 0.08, clearance = 0.14, bounce = 0.11, dribble = 0.14, control = 0.12,
  tackle = 0.14, collision = 0.16, post = 0.18, crossbar = 0.18, net = 0.25,
  keeper_catch = 0.20, keeper_punch = 0.20, keeper_parry = 0.20,
  gk_call = 2.6, player_react = 2.8,
  whistle = 0.22, kickoff = 0.45, foul_whistle = 0.45, halftime = 0.80, fulltime = 0.80,
  crowd_roar = 2.4, crowd_goal = 2.8, crowd_late_goal = 2.8, goal_celebration = 2.8,
  crowd_shot = 1.2, crowd_gasp = 1.5, crowd_applause = 2.2, crowd_boo = 2.4, crowd_whistle = 2.4,
  crowd_murmur = 3.0, fanfare = 4.0,
}

-- Competition-specific stadium atmosphere multiplier (World Cup > League > Friendly)
function Audio.competitionScale(match)
  local cid = match and match.broadcast and match.broadcast.compId
  if cid == "worldcup" then return 1.18
  elseif cid == "friendly" then return 0.78 end
  return 1.0
end

-- Schedule distinct multi-blast referee whistle patterns (deduplicated, never overlapping same event)
local WHISTLE_PATTERNS = {
  kickoff          = { { t = 0.00, pool = "kickoff",      vol = 0.86, pitch = 1.02 } },
  restart_whistle  = { { t = 0.00, pool = "whistle",      vol = 0.74, pitch = 1.06 } },
  foul_whistle     = { { t = 0.00, pool = "whistle",      vol = 0.82, pitch = 1.08 } },
  freekick_whistle = { { t = 0.00, pool = "whistle",      vol = 0.80, pitch = 1.04 } },
  indirect_whistle = { { t = 0.00, pool = "whistle",      vol = 0.78, pitch = 1.12 } },
  penalty_whistle  = {
    { t = 0.00, pool = "whistle",      vol = 0.88, pitch = 1.04 },
    { t = 0.28, pool = "foul_whistle", vol = 0.92, pitch = 0.98 },
  },
  halftime = {
    { t = 0.00, pool = "whistle",  vol = 0.84, pitch = 1.04 },
    { t = 0.34, pool = "halftime", vol = 0.90, pitch = 0.96 },
  },
  fulltime = {
    { t = 0.00, pool = "whistle",  vol = 0.84, pitch = 1.05 },
    { t = 0.30, pool = "whistle",  vol = 0.86, pitch = 1.02 },
    { t = 0.62, pool = "fulltime", vol = 0.94, pitch = 0.94 },
  },
}

function Audio.triggerWhistle(kind, x, y, listenerX, listenerY)
  local pat = WHISTLE_PATTERNS[kind] or WHISTLE_PATTERNS.foul_whistle
  Audio.lastDispatched[#Audio.lastDispatched + 1] = "whistle:" .. kind
  for _, step in ipairs(pat) do
    if step.t <= 0 then
      Audio.play(step.pool, step.vol, step.pitch, x, y, listenerX, listenerY)
    else
      pendingWhistles[#pendingWhistles + 1] = {
        rem = step.t, pool = step.pool, vol = step.vol, pitch = step.pitch,
        x = x, y = y, lx = listenerX, ly = listenerY,
      }
    end
  end
end

function Audio.play(name, volume, pitch, x, y, listenerX, listenerY)
  if not Audio.ready or Audio.muted then return false end
  if name == "save" then name = "keeper_punch"
  elseif name == "power_charge" then name = "crowd_shot"
  elseif name == "throw" or name == "corner" or name == "freekick" or name == "penalty" or name == "goalkick" then name = "kick" end

  local pool = pools[name]
  if not pool or #pool == 0 then return false end
  local now = (love and love.timer and love.timer.getTime) and love.timer.getTime() or 0
  local cooldown = COOLDOWNS[name] or 0.14
  if now - (lastPlayed[name] or -100) < cooldown then return false end
  lastPlayed[name] = now

  local startIdx = (math.floor(now * 17 + #name) % #pool) + 1
  for step = 0, #pool - 1 do
    local src = pool[((startIdx + step - 1) % #pool) + 1]
    local ok, playing = pcall(src.isPlaying, src)
    if ok and not playing then
      local variation = math.sin(now * 41 + #name * 17) * 0.045
      local attenuation, pan = 1, 0
      if x and y and listenerX and listenerY then
        local dx, dy = x - listenerX, y - listenerY
        attenuation = clamp(1 - math.sqrt(dx * dx + dy * dy) / 860, 0.25, 1)
        pan = clamp(dx / 520, -1, 1)
      end
      local level = busLevelFor(name)
      local gain = clamp(Audio.master * level * Audio.sfx * (volume or 0.72) * attenuation, 0, 1)
      pcall(function()
        src:stop()
        src:seek(0)
        src:setPitch(clamp((pitch or 1) * (1 + variation), 0.55, 1.55))
        -- LÖVE 11.x only allows setRelative/setPosition on mono sources; calling on stereo throws and aborts play()!
        if src.getChannelCount and src:getChannelCount() == 1 then
          pcall(function() src:setRelative(true); src:setPosition(pan, 0, 0) end)
        end
        src:setVolume(gain)
        src:play()
      end)
      return true
    end
  end
  return false
end

local function crowdReaction(name, volume, holdSecs, match, allowOverlap)
  local vDef = match and Env.getVenue(match.venue) or Env.VENUES.packed_stadium
  if not vDef.crowdReactions then return end
  local compScale = Audio.competitionScale(match)
  if not allowOverlap and activeCrowdSrc then pcall(activeCrowdSrc.stop, activeCrowdSrc) end
  local pool = pools[name]
  if pool and pool[1] and not allowOverlap then activeCrowdSrc = pool[1] end
  Audio.lastDispatched[#Audio.lastDispatched + 1] = name
  Audio.play(name, clamp((volume or 0.62) * (vDef.crowdGain or 1) * compScale, 0, 1))
  crowdHold = math.max(crowdHold, holdSecs or 2.2)
end

-- Classify goal drama (ordinary, opening, equalizer, late_winner, extra_time, shootout, final_winner)
function Audio.goalKind(match)
  if not match then return "ordinary" end
  if match.phase == "shootout" or (match.shootout and match.shootout.active) then return "shootout" end
  local rn = (match.roundName or ""):upper()
  local s1, s2 = match.score and match.score[1] or 0, match.score and match.score[2] or 0
  local min = match.minute and match:minute() or 0
  if (rn:find("FINAL") and not rn:find("SEMI") and not rn:find("QUARTER")) and min >= 75 and s1 ~= s2 then
    return "final_winner"
  end
  if (match.period or 1) >= 3 then return "extra_time" end
  if min >= 78 and math.abs(s1 - s2) <= 1 then return "late_winner" end
  if s1 == s2 and s1 > 0 then return "equalizer" end
  return "ordinary"
end

-- 14-state stadium crowd atmosphere classifier (used smoothly by Audio.update)
function Audio.crowdState(match, isReplay)
  if not match then return "normal", 0.24 end
  if match.phase == "over" then return "fulltime", 0.72 end
  if match.phase == "goal" then
    if (match.scorer or 1) == 1 then return "home_goal", 1.00 else return "opp_goal", 0.14 end
  end
  if isReplay then return "close_miss", 0.22 end
  if match.phase == "shootout" then return "penalty", 0.64 end
  if match.phase == "setpiece" and match.setpiece then
    local k = match.setpiece.kind
    if k == "penalty" then return "penalty", 0.68
    elseif k == "freekick" then return "freekick", 0.52
    elseif k == "corner" then return "corner", 0.56 end
  end
  local min = match.minute and match:minute() or 0
  local s1, s2 = match.score and match.score[1] or 0, match.score and match.score[2] or 0
  local b = match.ball
  if b and match.phase == "play" then
    local w = match.pitchW or match.W or 1120
    local goalDist = math.min(math.abs(b.x or 0), math.abs(w - (b.x or 0)))
    if goalDist < 170 then return "dangerous_attack", 0.72 end
    if min >= 80 and math.abs(s1 - s2) <= 1 then return "late_tension", 0.62 end
    if b.owner and b.owner.team == 1 and goalDist < 360 then return "home_attack", 0.52 end
    if b.owner and b.owner.team == 2 and goalDist < 360 then return "opp_attack", 0.44 end
  end
  return "normal", 0.26
end

function Audio.drainMatch(match, listenerX, listenerY)
  if not match or not match.audioEvents then return end
  for _, ev in ipairs(match.audioEvents) do
    local name = ev.name
    local vol = ev.volume or 0.72
    if name == "goal" then
      local seq = match.goalSequence or 0
      if seq ~= lastGoalSeq then
        lastGoalSeq = seq
        local kind = Audio.goalKind(match)
        local scorerTeam = ev.team or match.scorer or 1
        -- 1) Dynamic net impact scaled by shot velocity/power (only on confirmed goal!)
        local netVol = clamp(0.55 + (ev.power or 0.65) * 0.42, 0.50, 0.98)
        local netPitch = clamp(0.88 + (ev.power or 0.65) * 0.22, 0.85, 1.15)
        Audio.lastDispatched[#Audio.lastDispatched + 1] = "net"
        Audio.play("net", netVol, netPitch, ev.x, ev.y, listenerX, listenerY)

        if scorerTeam == 1 then
          -- 2) HOME TEAM GOAL: authentic 3-layer stadium eruption (roar -> applause swell -> joyful chants)!
          Audio.lastDispatched[#Audio.lastDispatched + 1] = "home_goal:" .. kind
          local big = (kind == "final_winner" or kind == "late_winner" or kind == "extra_time" or kind == "shootout" or kind == "equalizer")
          local vDef = Env.getVenue(match.venue)
          local cScale = (vDef.crowdGain or 1) * Audio.competitionScale(match)
          -- Layer 1 (t=0.00s): Massive deep stadium roar explosion!
          crowdReaction(big and "crowd_late_goal" or "crowd_goal", big and 1.00 or 0.94, big and 6.0 or 5.2, match, false)
          if vDef.crowdReactions then
            Audio.play("crowd_roar", clamp(0.88 * cScale, 0, 1), 0.94)
            -- Layer 2 (t=0.22s): Rising stadium applause & cheering wave!
            pendingWhistles[#pendingWhistles + 1] = {
              rem = 0.22, pool = "crowd_applause", vol = clamp(0.80 * cScale, 0, 1), pitch = 1.00,
            }
            -- Layer 3 (t=0.58s): Sustained stadium celebration chants!
            pendingWhistles[#pendingWhistles + 1] = {
              rem = 0.58, pool = "goal_celebration", vol = clamp((big and 0.78 or 0.64) * cScale, 0, 1), pitch = 0.98,
            }
          end
          crowdLevel = 1.0
          crowdDipT = 0
          Crowd.onGoal(match, 1, kind)
        else
          -- 3) OPPONENT GOAL: disappointed home crowd groans + brief stunned hush (NEVER home cheers!)
          Audio.lastDispatched[#Audio.lastDispatched + 1] = "opp_goal:" .. kind
          local late = (kind == "late_winner" or kind == "final_winner" or kind == "extra_time")
          crowdReaction("crowd_boo", late and 0.72 or 0.56, 3.0, match, false)
          crowdLevel = 0.14
          crowdDipT = late and 3.4 or 2.4
          Crowd.onGoal(match, 2, kind)
        end
      end
    elseif name == "celebration" or name == "net" then
      -- Handled cleanly once per confirmed goal sequence.
    elseif name == "setpiece_crowd" then
      -- Context-aware crowd booing/whistling (opponent FK/penalty) vs home support & anticipation!
      local spTeam = ev.team or 1
      local spKind = ev.kind or "freekick"
      local danger = clamp(ev.danger or 0.6, 0.2, 1.0)
      Crowd.onSetPiece(match, spKind, spTeam)
      if spTeam == 2 then
        -- Opponent set piece -> home crowd boos & whistles!
        if spKind == "penalty" then
          crowdReaction("crowd_boo", 0.76, 3.4, match, false)
          crowdReaction("crowd_whistle", 0.62, 3.0, match, true)
        elseif spKind == "freekick" then
          crowdReaction("crowd_boo", 0.42 + danger * 0.28, 2.6, match, false)
          if danger >= 0.55 then crowdReaction("crowd_whistle", 0.36 + danger * 0.22, 2.2, match, true) end
        elseif spKind == "corner" then
          crowdReaction("crowd_boo", 0.40, 2.0, match, false)
        end
      else
        -- Home team set piece -> supportive applause & rising excitement!
        if spKind == "penalty" or spKind == "corner" or danger >= 0.55 then
          crowdReaction("crowd_applause", 0.48 + danger * 0.26, 2.6, match, false)
        end
      end
    elseif WHISTLE_PATTERNS[name] then
      Audio.triggerWhistle(name, ev.x, ev.y, listenerX, listenerY)
      if name == "foul_whistle" or name == "penalty_whistle" then
        crowdReaction("crowd_boo", name == "penalty_whistle" and 0.68 or 0.46, 2.4, match, false)
      elseif name == "fulltime" then
        Crowd.onFulltime(match)
        local s1, s2 = match.score and match.score[1] or 0, match.score and match.score[2] or 0
        if s1 >= s2 then crowdReaction("crowd_late_goal", 0.82, 5.2, match, false)
        else crowdReaction("crowd_murmur", 0.45, 3.2, match, false) end
      end
    elseif name == "foul" then
      Audio.triggerWhistle("foul_whistle", ev.x, ev.y, listenerX, listenerY)
      crowdReaction("crowd_boo", 0.46, 2.2, match, false)
    elseif name == "save" or name == "keeper_catch" or name == "keeper_punch" or name == "keeper_parry" then
      local poolName = (name == "keeper_catch") and "keeper_catch" or ((name == "keeper_parry") and "keeper_parry" or "keeper_punch")
      Audio.play(poolName, vol, 0.98, ev.x, ev.y, listenerX, listenerY)
      Audio.play("gk_call", 0.32, 1.06, ev.x, ev.y, listenerX, listenerY)
      Audio.lastDispatched[#Audio.lastDispatched + 1] = "crowd_applause"
      Crowd.onSave(match)
    elseif name == "post" or name == "crossbar" then
      Audio.play(name, 0.88, name == "crossbar" and 1.12 or 0.92, ev.x, ev.y, listenerX, listenerY)
      Audio.lastDispatched[#Audio.lastDispatched + 1] = "crowd_gasp"
      Crowd.onCloseMiss(match)
    elseif name == "miss" then
      Audio.lastDispatched[#Audio.lastDispatched + 1] = "crowd_gasp"
      Crowd.onCloseMiss(match)
    elseif name == "shot" or name == "low_shot" then
      local p = (name == "low_shot") and 0.94 or 0.86
      Audio.play(name, vol, p, ev.x, ev.y, listenerX, listenerY)
      crowdReaction("crowd_shot", 0.48, 1.8, match, false)
    elseif name == "long_pass" or name == "through" or name == "clearance" then
      Audio.play(name, vol, name == "clearance" and 0.88 or 0.92, ev.x, ev.y, listenerX, listenerY)
    elseif name == "header" or name == "volley" or name == "bicycle" then
      Audio.play(name, vol, name == "header" and 1.10 or 0.94, ev.x, ev.y, listenerX, listenerY)
    elseif name == "tackle" or name == "collision" then
      Audio.play(name, vol, 1.0, ev.x, ev.y, listenerX, listenerY)
    elseif name == "power_impact" then
      Audio.play("power_impact", 0.95, 0.74, ev.x, ev.y, listenerX, listenerY)
    else
      Audio.play(name, vol, ev.pitch, ev.x, ev.y, listenerX, listenerY)
    end
  end
  match.audioEvents = {}
end

function Audio.update(dt, scene, match, isReplay)
  -- Tick scheduled multi-blast referee whistles even when scene updates
  for i = #pendingWhistles, 1, -1 do
    local w = pendingWhistles[i]
    w.rem = w.rem - dt
    if w.rem <= 0 then
      table.remove(pendingWhistles, i)
      Audio.play(w.pool, w.vol, w.pitch, w.x, w.y, w.lx, w.ly)
    end
  end

  if not Audio.ready then return end
  local inMatch = (scene == "match")
  if not inMatch then lastGoalSeq = -1; pendingWhistles = {} end

  -- Trigger one-shot fanfare when entering Champion screen
  if scene == "champion" and lastFanfareScene ~= "champion" then
    Audio.play("fanfare", 0.85, 1.0)
  end
  lastFanfareScene = scene

  -- 14-state smooth stadium crowd envelope (never restarts ambience; ducks gently on slow-mo replays!)
  if inMatch then
    local stName, targetBase = Audio.crowdState(match, isReplay)
    Audio.currentCrowdState = stName
    if crowdDipT > 0 then
      crowdDipT = math.max(0, crowdDipT - dt)
      targetBase = math.min(targetBase, 0.14)
    elseif crowdHold > 0 then
      crowdHold = math.max(0, crowdHold - dt)
      targetBase = math.max(targetBase, crowdLevel * 0.92)
    end
    crowdLevel = crowdLevel + (targetBase - crowdLevel) * math.min(1, dt * 1.4)
  else
    Audio.currentCrowdState = "normal"
    crowdLevel = crowdLevel + (0 - crowdLevel) * math.min(1, dt * 1.5)
    crowdHold  = math.max(0, crowdHold - dt)
    crowdDipT  = math.max(0, crowdDipT - dt)
    if activeCrowdSrc then pcall(activeCrowdSrc.stop, activeCrowdSrc); activeCrowdSrc = nil end
  end

  -- Single cohesive stadium music bed: warm on menus/presentation, completely silent during live play
  local musicTarget = 0
  if scene == "title" or scene == "settings" or scene == "select" or scene == "kickoff" then
    musicTarget = 0.42
  elseif scene == "tourney_setup" or scene == "league_setup" or scene == "league" or scene == "bracket"
      or scene == "prematch" or scene == "powerpicker" or scene == "kitselect" or scene == "envselect" or scene == "playstyle"
      or scene == "kickoff_result" or scene == "out" or scene == "champion" then
    musicTarget = 0.38
  elseif inMatch and match then
    if match.phase == "intro" then musicTarget = 0.34
    elseif match.phase == "break" then musicTarget = 0.24
    elseif match.phase == "over" then musicTarget = 0.42 end
  end

  local masterGain = Audio.muted and 0 or Audio.master
  local level = musicLevels.menu or 0
  level = level + (musicTarget - level) * math.min(1, dt * (musicTarget > level and 1.2 or 1.4))
  musicLevels.menu = level
  if musicSources.menu then pcall(function()
    musicSources.menu:setVolume(clamp(masterGain * Audio.music * level * 0.68, 0, 1))
    if not musicSources.menu:isPlaying() then musicSources.menu:play() end
  end) end

  -- Multi-layer dynamic stadium crowd (ambience + reactions + chants, smooth commentary ducking!)
  local audienceScene = inMatch or scene == "prematch" or scene == "powerpicker" or scene == "kitselect" or scene == "envselect" or scene == "playstyle"
  if not inMatch and lastGoalSeq ~= -1 then Crowd.resetMatch() end
  Crowd.update(dt, inMatch, audienceScene, match, isReplay, Commentary.isSpeaking(), masterGain, {
    ambience  = Audio.crowd * Audio.crowdAmbience,
    reactions = Audio.crowd * Audio.crowdReactions,
    chants    = Audio.crowd * Audio.crowdChants,
  })
end

return Audio
