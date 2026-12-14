-- game/commentary.lua — Single-Voice Expressive ElevenLabs Football Commentary Engine.
-- Audio-only broadcast commentary (NO subtitles, NO co-commentator).
-- Pure-Lua event evaluation, script generation, emotion profiles & caching (headless-testable).
-- Plays bundled single-voice ElevenLabs MP3s immediately (zero latency, desktop + Android APK)
-- and optionally synthesizes dynamic match-specific lines via background love.thread on desktop.
local BC = require("src.ui.broadcast")

local C = {
  enabled = true,
  volume = 0.90,
  voiceKey = "peter", -- single primary commentator (Daniel - Steady Broadcaster)
  langKey = "en",
  -- Runtime audio state (NO on-screen subtitle rendering; inspectable by audio ducking & tests)
  activeLine = nil,   -- { kind, text, ttsText, emotion, priority, timer, hasAudio }
  history = {},       -- recent spoken commentary events (for tests & anti-repetition)
  apiEnabled = false,
}

-- Single primary commentator voice throughout pre-match, halftime, live play & post-match.
-- Uses official ElevenLabs premade voice (Daniel - Steady Broadcaster); overrideable via ELEVENLABS_VOICE_MAIN.
local PRIMARY_VOICE_ID = "onwK4e9ZLuTAKqWW03F9"
C.VOICES = {
  peter  = { key = "peter",  name = "DANIEL (BROADCAST)", role = "MAIN", id = PRIMARY_VOICE_ID },
  daniel = { key = "daniel", name = "DANIEL (BROADCAST)", role = "MAIN", id = PRIMARY_VOICE_ID },
}
C.VOICE_KEYS = { "peter" }

C.LANGUAGES = {
  en = { key = "en", name = "ENGLISH",   model = "eleven_v3" },
  es = { key = "es", name = "ESPANOL",   model = "eleven_multilingual_v2" },
  fr = { key = "fr", name = "FRANCAIS",  model = "eleven_multilingual_v2" },
  pt = { key = "pt", name = "PORTUGUES", model = "eleven_multilingual_v2" },
}
C.LANG_KEYS = { "en", "es", "fr", "pt" }

-- Expressive ElevenLabs delivery profiles (eleven_v3 audio tags + voice_settings).
-- Tags are NEVER spoken aloud: eleven_v3 interprets them natively; non-v3 models strip them cleanly.
C.DELIVERY = {
  prematch         = { tag = "[warm, anticipatory]",     stability = 0.5, style = 0.55 },
  kickoff          = { tag = "[energetic, confident]",   stability = 0.5, style = 0.65 },
  second_half      = { tag = "[energetic]",              stability = 0.5, style = 0.65 },
  possession       = { tag = "[calm]",                   stability = 0.5, style = 0.35 },
  attack           = { tag = "[excited]",                stability = 0.5, style = 0.65 },
  dangerous_attack = { tag = "[excited, tense]",         stability = 0.0, style = 0.78 },
  shot             = { tag = "[excited]",                stability = 0.5, style = 0.72 },
  close_chance     = { tag = "[surprised, dramatic]",    stability = 0.0, style = 0.80 },
  goal             = { tag = "[excited, shouting]",      stability = 0.0, style = 0.92 },
  goal_header      = { tag = "[excited, shouting]",      stability = 0.0, style = 0.90 },
  goal_bicycle     = { tag = "[amazed, shouting]",       stability = 0.0, style = 0.95 },
  save             = { tag = "[impressed, excited]",     stability = 0.0, style = 0.80 },
  tackle           = { tag = "[energetic, impressed]",   stability = 0.5, style = 0.65 },
  clearance        = { tag = "[energetic]",              stability = 0.5, style = 0.60 },
  foul             = { tag = "[serious]",                stability = 0.5, style = 0.45 },
  freekick         = { tag = "[serious, anticipatory]",  stability = 0.5, style = 0.55 },
  corner           = { tag = "[anticipatory]",           stability = 0.5, style = 0.55 },
  penalty          = { tag = "[dramatic, tense]",        stability = 0.0, style = 0.78 },
  penalty_kick     = { tag = "[whispers, tense]",        stability = 0.5, style = 0.60 },
  penalty_scored   = { tag = "[excited, shouting]",      stability = 0.0, style = 0.92 },
  penalty_saved    = { tag = "[amazed, excited]",        stability = 0.0, style = 0.88 },
  penalty_missed   = { tag = "[disappointed, shocked]",  stability = 0.0, style = 0.78 },
  yellow_card      = { tag = "[serious]",                stability = 0.5, style = 0.50 },
  red_card         = { tag = "[shocked, serious]",       stability = 0.0, style = 0.80 },
  substitution     = { tag = "[calm]",                   stability = 0.5, style = 0.35 },
  late_match       = { tag = "[urgent, tense]",          stability = 0.0, style = 0.78 },
  halftime         = { tag = "[calm]",                   stability = 0.5, style = 0.40 },
  fulltime         = { tag = "[excited, triumphant]",    stability = 0.0, style = 0.85 },
  fulltime_win     = { tag = "[excited, triumphant]",    stability = 0.0, style = 0.88 },
  fulltime_draw    = { tag = "[calm, reflective]",       stability = 0.5, style = 0.45 },
  fulltime_defeat  = { tag = "[serious, disappointed]",  stability = 0.5, style = 0.55 },
  wc_knockout_win  = { tag = "[excited, triumphant]",    stability = 0.0, style = 0.92 },
  wc_final_win     = { tag = "[excited, triumphant]",    stability = 0.0, style = 0.96 },
  shootout_win     = { tag = "[excited, triumphant]",    stability = 0.0, style = 0.94 },
  signoff          = { tag = "[warm, calm]",             stability = 0.5, style = 0.40 },
}

local PRIORITY = {
  wc_final_win = 10, wc_knockout_win = 10, shootout_win = 10, goal = 10,
  penalty = 9, penalty_scored = 9, penalty_saved = 9, penalty_missed = 9, red_card = 9,
  fulltime = 9, fulltime_win = 9, fulltime_draw = 9, fulltime_defeat = 9,
  prematch = 8, halftime = 8, close_chance = 8, penalty_kick = 8,
  kickoff = 7, second_half = 7, dangerous_attack = 7, yellow_card = 7, freekick = 7, corner = 7,
  shot = 6, save = 6, substitution = 6, attack = 6, foul = 6,
  tackle = 5, clearance = 5, signoff = 5,
  late_match = 4, possession = 3,
}

local COOLDOWNS = {
  prematch = 8.0, goal = 2.0, penalty = 2.5, penalty_kick = 1.5,
  penalty_scored = 1.5, penalty_saved = 1.5, penalty_missed = 1.5,
  red_card = 3.0, fulltime = 4.0, halftime = 4.0, kickoff = 4.0, second_half = 4.0,
  close_chance = 4.5, dangerous_attack = 7.5, attack = 8.0, yellow_card = 3.5,
  foul = 5.0, freekick = 6.0, corner = 6.0, shot = 4.5, save = 4.5,
  substitution = 3.5, tackle = 7.0, clearance = 7.0,
  late_match = 18.0, possession = 12.0, signoff = 10.0,
}

local worker, inChan, outChan = nil, nil, nil
local activeSource = nil
local queue = {}
local pendingJobs = {}
local lastCatTime = {}
local lastText = ""
local lastBundledId = {}
local bundledByCat = nil
local bundledTotal = 0
local clockT = 0
local jobSeq = 0
local apiKey, proxyUrl = nil, nil
local trackers = {
  goalSeq = 0, foulSeq = 0, closeSeq = 0, eventCount = 0,
  phase = nil, period = 0, prematchCalled = false, postmatchCalled = false,
  lateCalled = false, dangerT = 0, passT = 0,
  lastOwnerTeam = 0, possStreak = 0,
  soPhase = nil, soKickIdx = 0, soResultSeq = 0,
}

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

function C.hashText(s)
  local h = 2166136261
  for i = 1, #s do
    h = ((h * 16777619) + s:byte(i)) % 4294967296
  end
  return string.format("%08x", h)
end

function C.cacheKey(text, voiceKey, langKey)
  local vk = "peter"
  local lk = langKey or C.langKey or "en"
  return ("%s_%s_%s.mp3"):format(vk, lk, C.hashText(text))
end

local function isMobileOS()
  if not (love and love.system and love.system.getOS) then return false end
  local osName = love.system.getOS()
  return osName == "Android" or osName == "iOS"
end

local function loadDotEnv()
  local env = {}
  local paths = {}
  if love and love.filesystem and love.filesystem.getSource then
    local ok, src = pcall(love.filesystem.getSource)
    if ok and type(src) == "string" and src ~= "" and not src:match("%.love$") then
      paths[#paths + 1] = src .. "/.env"
    end
  end
  paths[#paths + 1] = ".env"
  for _, p in ipairs(paths) do
    local f = io.open(p, "r")
    if f then
      for line in f:lines() do
        line = line:gsub("\r$", "")
        if not line:match("^%s*#") and not line:match("^%s*$") then
          local k, v = line:match("^%s*export%s+([%w_]+)%s*=%s*(.-)%s*$")
          if not k then
            k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
          end
          if k and v then
            local q = v:match('^"(.*)"$') or v:match("^'(.*)'$")
            if q then v = q end
            if env[k] == nil then env[k] = v end
          end
        end
      end
      f:close()
      break
    end
  end
  return env
end

function C.init()
  if not isMobileOS() then
    local dotEnv = loadDotEnv()
    local function getEnv(name)
      local v = os.getenv(name)
      if v and v ~= "" then return v end
      local dv = dotEnv[name]
      if dv and dv ~= "" then return dv end
      return nil
    end
    apiKey = getEnv("ELEVENLABS_API_KEY")
    proxyUrl = getEnv("ELEVENLABS_PROXY_URL")
    local envMain = getEnv("ELEVENLABS_VOICE_MAIN")
    if envMain then
      C.VOICES.peter.id = envMain
      C.VOICES.daniel.id = envMain
    end
  end
  C.apiEnabled = ((apiKey and apiKey ~= "") or (proxyUrl and proxyUrl ~= "")) and true or false

  if love and love.filesystem and love.filesystem.createDirectory then
    pcall(love.filesystem.createDirectory, "commentary_cache")
  end
  if C.apiEnabled and love and love.thread and love.thread.newThread and not worker then
    local ok, th = pcall(love.thread.newThread, "src/audio/commentary_worker.lua")
    if ok and th then
      worker = th
      inChan = love.thread.getChannel("commentary_in")
      outChan = love.thread.getChannel("commentary_out")
      pcall(worker.start, worker)
    end
  end
end

function C.resetMatch()
  queue = {}
  C.activeLine = nil
  if activeSource then pcall(activeSource.stop, activeSource); activeSource = nil end
  lastCatTime = {}
  lastText = ""
  lastBundledId = {}
  trackers = {
    goalSeq = 0, foulSeq = 0, closeSeq = 0, eventCount = 0,
    phase = nil, period = 0, prematchCalled = false, postmatchCalled = false,
    lateCalled = false, dangerT = 0, passT = 0,
    lastOwnerTeam = 0, possStreak = 0,
    soPhase = nil, soKickIdx = 0, soResultSeq = 0,
  }
end

function C.stop()
  queue = {}
  C.activeLine = nil
  if activeSource then pcall(activeSource.stop, activeSource); activeSource = nil end
end

-- Alias for skipping pre-match intro or post-match commentary cleanly
C.skipCurrent = C.stop

function C.isSpeaking()
  if not C.enabled then return false end
  if activeSource then
    local ok, playing = pcall(activeSource.isPlaying, activeSource)
    if ok and playing then return true end
  end
  return C.activeLine ~= nil and C.activeLine.hasAudio == true
end

function C.setVoice(_key)
  -- Single primary commentator voice enforced throughout the match
  C.voiceKey = "peter"
end

function C.setLanguage(key)
  if C.LANGUAGES[key] then C.langKey = key end
end

local function pick(list, seed)
  if not list or #list == 0 then return "" end
  local idx = ((math.floor((seed or clockT * 100)) + #C.history) % #list) + 1
  local line = list[idx]
  if line == lastText and #list > 1 then line = list[(idx % #list) + 1] end
  return line
end

-- Format expressive text for ElevenLabs:
-- * eleven_v3: uses supported audio tags (NEVER spoken aloud by v3).
-- * non-v3: strips all [tags] defensively so emotional labels are NEVER read aloud.
function C.buildTtsText(kind, plainText, modelId)
  local clean = tostring(plainText or ""):gsub("%b[]", ""):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
  local prof = C.DELIVERY[kind] or C.DELIVERY.possession
  if (modelId or "eleven_v3") == "eleven_v3" and prof and prof.tag then
    return prof.tag .. " " .. clean
  end
  return clean
end

-- Extract actual verified goalscorers from match.events (NEVER invents names!)
local function collectScorers(match)
  local names, seen = {}, {}
  for _, e in ipairs(match and match.events or {}) do
    if e.kind == "goal" and type(e.text) == "string" and e.text ~= "" then
      local nm = e.text:match("^([^(]+)") or e.text
      nm = nm:gsub("%s+$", "")
      if nm ~= "" and not seen[nm] then
        seen[nm] = true
        names[#names + 1] = nm
      end
    end
  end
  return names
end

-- Determine confirmed tournament stage consequence (NEVER announces qualification/champions unless confirmed!)
local function classifyPostMatch(match)
  local s1 = match and match.score and match.score[1] or 0
  local s2 = match and match.score and match.score[2] or 0
  local so = match and match.shootout
  local winnerTeam = nil
  if so and so.done and so.winner then
    winnerTeam = so.winner
  elseif s1 > s2 then
    winnerTeam = 1
  elseif s2 > s1 then
    winnerTeam = 2
  end

  if not winnerTeam then return "fulltime_draw", nil end
  if so and so.done then return "shootout_win", winnerTeam end

  local bc = (match and match.broadcast) or {}
  local comp = (match and match.competition) or bc.compId or "friendly"
  local stg = tostring(bc.stage or ""):upper()
  if comp == "worldcup" or comp == "tournament" or comp == "cup" then
    local isFinal = (stg:find("FINAL") ~= nil)
      and (stg:find("SEMI") == nil)
      and (stg:find("QUARTER") == nil)
      and (stg:find("ROUND") == nil)
      and (stg:find("3RD") == nil)
      and (stg:find("THIRD") == nil)
    if isFinal then return "wc_final_win", winnerTeam end
    local isKnockout = (stg:find("SEMI") ~= nil)
      or (stg:find("QUARTER") ~= nil)
      or (stg:find("ROUND OF") ~= nil)
      or (stg:find("KNOCKOUT") ~= nil)
    if isKnockout then return "wc_knockout_win", winnerTeam end
  end

  -- Respectful defeat call when single-player user loses by 2+ goals
  if match and match.humans == 1 and winnerTeam == 2 and (s2 - s1) >= 2 then
    return "fulltime_defeat", winnerTeam
  end
  return "fulltime_win", winnerTeam
end

-- Dynamic match-data script generator (28 broadcast situations, ZERO invented facts!)
function C.generateLine(kind, match, ctx)
  ctx = ctx or {}
  local bc = (match and match.broadcast) or BC.buildMeta({ compId = match and match.competition or "friendly" })
  local comp = bc.compId or (match and match.competition) or "friendly"
  local compName = bc.compName or "International Football"
  local stage = bc.stage or ""
  local stadium = (match and match.stadiumName) or bc.venueName or "the stadium"
  local t1 = (match and match.team and match.team[1] and match.team[1].name) or "Home"
  local t2 = (match and match.team and match.team[2] and match.team[2].name) or "Away"
  local s1 = (match and match.score and match.score[1]) or 0
  local s2 = (match and match.score and match.score[2]) or 0
  local teamIdx = ctx.team or 1
  local teamName = (teamIdx == 1) and t1 or t2
  local oppName  = (teamIdx == 1) and t2 or t1
  local pName = ctx.playerName or "the attacker"

  if kind == "prematch" then
    if comp == "worldcup" then
      local stgPhrase = stage ~= "" and ("this " .. stage .. " clash") or "this World Cup encounter"
      return ("Good evening, everyone, and welcome to a huge night of international football! We are here at %s for %s between %s and %s in the %s. The atmosphere is building, the players are ready... let's get this match underway!"):format(
        stadium, stgPhrase, t1, t2, compName)
    elseif comp == "league" then
      local wk = stage ~= "" and stage or "league action"
      return ("Good evening, and welcome to %s! It is %s from %s as %s take on %s. Crucial points are on the line tonight, and we are moments away from kickoff!"):format(
        compName, wk, stadium, t1, t2)
    else
      return ("Welcome to %s for today's international friendly between %s and %s. Both sides will be looking to test themselves and put on a show. We are almost ready for kickoff!"):format(
        stadium, t1, t2)
    end

  elseif kind == "kickoff" then
    return pick({
      "And we're off! The referee blows the whistle, and this match is underway!",
      ("The referee blows the whistle, and %s versus %s is officially underway!"):format(t1, t2),
    })

  elseif kind == "second_half" then
    return pick({
      "Welcome back! The players are out, and we're ready for the second half! Forty-five more minutes of football!",
      "Second half underway! Everything still to play for here!",
    })

  elseif kind == "possession" then
    return pick({
      ("%s picks up the ball in midfield."):format(pName),
      ("Good movement here from %s."):format(teamName),
      "A simple pass, keeping possession nicely.",
      "They're looking to move forward now.",
    })

  elseif kind == "attack" then
    return pick({
      ("Here they come! %s moving forward!"):format(teamName),
      ("%s makes the run... can they find him?"):format(pName),
      "What an opportunity developing here!",
    })

  elseif kind == "dangerous_attack" then
    return pick({
      ("That's a beautiful ball through! %s is in behind the defence!"):format(pName),
      ("He's got a chance here for %s... can he finish?!"):format(teamName),
      ("Dangerous attack building for %s into the penalty area!"):format(teamName),
    })

  elseif kind == "shot" then
    return pick({
      ("%s takes the shot!"):format(pName),
      "Ohhh! What an effort toward goal!",
      ("Powerful strike from %s!"):format(pName),
    })

  elseif kind == "close_chance" then
    local ck = ctx.closeKind or "wide"
    if ck == "post" then
      return "Oh, that's so close! Off the post! Just inches away from finding the back of the net!"
    elseif ck == "crossbar" then
      return "Over the crossbar! Clipped the woodwork! The goalkeeper was beaten there!"
    end
    return "Oh, that's so close! Just inches away from finding the back of the net!"

  elseif kind == "goal" then
    if ctx.special == "power" then
      return ("OH, WHAT A STRIKE! %s! THAT IS AN ABSOLUTE ROCKET! TOP CORNER!"):format(pName)
    elseif ctx.special == "spinner" then
      return ("LOOK AT THAT CURVE! %s! WHAT A RIDICULOUS GOAL! IT'S BENT INTO THE TOP CORNER!"):format(pName)
    elseif ctx.aerial == "bicycle" then
      return ("OH MY WORD! ... WHAT A BICYCLE KICK! %s! ARE YOU KIDDING ME?! THAT IS ABSOLUTELY INCREDIBLE!"):format(pName)
    elseif ctx.aerial == "header" then
      return ("The cross comes in! HE GETS HIS HEAD TO IT! GOAL! A FANTASTIC HEADER BY %s!"):format(pName)
    end
    return pick({
      ("GOOOOOAL! ... WHAT A FINISH! %s has done it! %s make it %d-%d!"):format(pName, teamName, s1, s2),
      ("IT'S IN! WHAT A GOAL BY %s! An absolutely brilliant moment for %s!"):format(pName, teamName),
      ("GOAL! Clinical finishing from %s! %s are on the scoresheet!"):format(pName, teamName),
      ("WHAT A STRIKE! %s buries it into the corner for %s!"):format(pName, teamName),
    })

  elseif kind == "save" then
    return pick({
      "What a save! Absolutely brilliant goalkeeping!",
      "He's denied him! What a reaction from the goalkeeper!",
      "That looked certain to be a goal, but somehow he's kept it out!",
    })

  elseif kind == "tackle" then
    return pick({
      "Brilliant interception! Fantastic defending!",
      "That's an important tackle! They needed that!",
    })

  elseif kind == "clearance" then
    return "Fantastic defending! Cleared away from danger!"

  elseif kind == "foul" then
    return "The referee stops play. That's a foul."

  elseif kind == "freekick" then
    if ctx.dangerous then
      return ("Free kick in a promising position for %s. They could make something happen from here."):format(teamName)
    end
    return ("The referee awards a free kick to %s."):format(teamName)

  elseif kind == "corner" then
    return ("Corner kick for %s. Big players moving into the box."):format(teamName)

  elseif kind == "penalty" then
    return ("OH! THE REFEREE POINTS TO THE SPOT! ... A penalty for %s! A huge moment in this match!"):format(teamName)

  elseif kind == "penalty_kick" then
    return ("All eyes on %s now... the pressure is enormous. He steps up... he takes it!"):format(pName)

  elseif kind == "penalty_scored" then
    return ("GOAL! A PERFECT PENALTY FROM %s!"):format(pName)

  elseif kind == "penalty_saved" then
    return "SAVED! WHAT A SAVE FROM THE GOALKEEPER!"

  elseif kind == "penalty_missed" then
    return "HE'S MISSED! HE'S PUT IT WIDE!"

  elseif kind == "yellow_card" then
    return ("The referee reaches for his pocket. That's a yellow card for %s."):format(pName)

  elseif kind == "red_card" then
    return ("OH! IT'S A RED CARD! %s has been sent off! That changes everything!"):format(pName)

  elseif kind == "substitution" then
    if ctx.playerOut and ctx.playerIn then
      return ("A change is being made here. %s makes way for %s. Let's see what impact the substitution has."):format(ctx.playerOut, ctx.playerIn)
    end
    return ("A change is being made for %s. Let's see what impact the substitution has."):format(teamName)

  elseif kind == "late_match" then
    if s1 == s2 then
      return "We're into the closing stages now! Every second counts! Can anyone find a late winner?!"
    end
    local trailing = (s1 < s2) and t1 or t2
    return ("We're into the closing stages now! %s need something special here! Can they find a late equalizer?!"):format(trailing)

  elseif kind == "halftime" then
    local parts = { ("And that's the halftime whistle! ... %s %d, %s %d."):format(t1, s1, t2, s2) }
    local scorers = collectScorers(match)
    if #scorers == 1 then
      parts[#parts + 1] = ("%s with the breakthrough in that opening half."):format(scorers[1])
    elseif #scorers >= 2 then
      parts[#parts + 1] = ("Goals from %s and %s have lit up the first forty-five minutes."):format(scorers[1], scorers[2])
    end
    -- Only mention statistical dominance when backed by actual match.stats!
    local st = match and match.stats
    if st and st[1] and st[2] then
      local sh1, sh2 = st[1].shots or 0, st[2].shots or 0
      if sh1 >= sh2 + 3 then
        parts[#parts + 1] = ("%s have created the better chances so far."):format(t1)
      elseif sh2 >= sh1 + 3 then
        parts[#parts + 1] = ("%s have looked the more dangerous side going forward."):format(t2)
      end
    end
    parts[#parts + 1] = "There's still plenty to play for after the break."
    return table.concat(parts, " ")

  elseif kind == "wc_final_win" then
    local win = (ctx.winnerTeam == 2) and t2 or t1
    return ("IT'S ALL OVER! %s HAVE WON IT! ... CHAMPIONS OF THE WORLD! What an unforgettable moment!"):format(win)

  elseif kind == "wc_knockout_win" then
    local win = (ctx.winnerTeam == 2) and t2 or t1
    return ("THEY'RE THROUGH! %s HAVE BOOKED THEIR PLACE IN THE NEXT ROUND! What a night! What a performance!"):format(win)

  elseif kind == "shootout_win" then
    local win = (ctx.winnerTeam == 2) and t2 or t1
    return ("THEY'VE DONE IT! %s HAVE WON THE PENALTY SHOOTOUT! WHAT A MOMENT! THE DREAM IS ALIVE!"):format(win)

  elseif kind == "fulltime_draw" then
    return ("And that's the final whistle! %s %d, %s %d. Both teams gave it everything, but neither could find a winner. The points are shared."):format(t1, s1, t2, s2)

  elseif kind == "fulltime_defeat" then
    local loser = (ctx.winnerTeam == 2) and t1 or t2
    return ("And that's the end of the match, %d-%d. A difficult result for %s. They'll be disappointed, but they'll have to regroup and move forward."):format(s1, s2, loser)

  elseif kind == "fulltime_win" or kind == "fulltime" then
    local win = (ctx.winnerTeam == 2) and t2 or t1
    local scorers = collectScorers(match)
    local extra = (#scorers >= 1) and (" " .. scorers[1] .. " among the goals.") or ""
    return ("AND THAT'S THE FINAL WHISTLE! ... %s HAVE DONE IT, %d-%d!%s What a performance! A fantastic victory today!"):format(win, s1, s2, extra)

  elseif kind == "signoff" then
    return "That's all from us today. Thank you for joining us for this fantastic match. Until next time, goodbye!"
  end
  return nil
end

local function loadBundledManifest()
  if bundledByCat ~= nil then return bundledByCat end
  bundledByCat = {}
  bundledTotal = 0
  local ok, list = pcall(require, "assets.audio.commentary.manifest")
  if ok and type(list) == "table" then
    for _, entry in ipairs(list) do
      if entry.cat and entry.file then
        bundledByCat[entry.cat] = bundledByCat[entry.cat] or {}
        bundledByCat[entry.cat][#bundledByCat[entry.cat] + 1] = entry
        bundledTotal = bundledTotal + 1
      end
    end
  end
  return bundledByCat
end

function C.bundledCount()
  loadBundledManifest()
  return bundledTotal
end

function C.pickBundledClip(kind, match, ctx)
  ctx = ctx or {}
  local map = loadBundledManifest()
  local cat = kind
  if kind == "prematch" then
    local comp = (match and match.competition) or (match and match.broadcast and match.broadcast.compId) or "friendly"
    if comp == "worldcup" and map.prematch_wc then cat = "prematch_wc"
    elseif comp == "league" and map.prematch_league then cat = "prematch_league"
    elseif map.prematch_friendly then cat = "prematch_friendly" end
  elseif kind == "goal" then
    local comp = (match and match.competition) or "friendly"
    local mMin = (match and match.clockInfo and (select(1, match:clockInfo()) or 0)) or 0
    if ctx.special == "power" and map.goal_power then cat = "goal_power"
    elseif ctx.special == "spinner" and map.goal_spinner then cat = "goal_spinner"
    elseif ctx.aerial == "bicycle" and map.goal_bicycle then cat = "goal_bicycle"
    elseif ctx.aerial == "header" and map.goal_header then cat = "goal_header"
    elseif mMin >= 82 and map.goal_late then cat = "goal_late"
    elseif comp == "worldcup" and map.goal_wc then cat = "goal_wc"
    else cat = "goal" end
  elseif kind == "close_chance" then
    local ck = ctx.closeKind or "wide"
    if ck == "post" and map.close_post then cat = "close_post"
    elseif ck == "crossbar" and map.close_bar then cat = "close_bar"
    else cat = "close_wide" end
  elseif kind == "fulltime" then
    local postKind = classifyPostMatch(match)
    cat = map[postKind] and postKind or "fulltime_win"
  elseif kind == "attack" and not map.attack and map.dangerous_attack then
    cat = "dangerous_attack"
  elseif kind == "foul" and not map.foul and map.freekick then
    cat = "freekick"
  end
  local list = map[cat]
  if not list or #list == 0 then return nil end
  local idx = ((math.floor(clockT * 100) + #C.history) % #list) + 1
  local chosen = list[idx]
  if #list > 1 and lastBundledId[cat] == chosen.id then
    chosen = list[(idx % #list) + 1]
  end
  lastBundledId[cat] = chosen.id
  return chosen
end

function C.enqueue(kind, match, ctx, delay)
  if not C.enabled then return false end
  local prio = PRIORITY[kind] or 4
  local cd = COOLDOWNS[kind] or 4.0
  if (clockT - (lastCatTime[kind] or -999)) < cd and prio < 9 then return false end
  if C.activeLine and C.activeLine.priority > prio and prio < 8 then return false end

  local text = C.generateLine(kind, match, ctx)
  if not text or text == "" then return false end
  lastCatTime[kind] = clockT
  lastText = text

  local lDef = C.LANGUAGES[C.langKey] or C.LANGUAGES.en
  local deliveryKind = kind
  if kind == "goal" and ctx and ctx.aerial == "bicycle" then deliveryKind = "goal_bicycle"
  elseif kind == "goal" and ctx and ctx.aerial == "header" then deliveryKind = "goal_header" end
  local prof = C.DELIVERY[deliveryKind] or C.DELIVERY.possession
  local bundled = C.pickBundledClip(kind, match, ctx)
  local ttsText = C.buildTtsText(deliveryKind, text, lDef.model)

  local item = {
    kind = kind,
    text = text,
    ttsText = ttsText,
    emotion = prof.tag,
    stability = prof.stability,
    style = prof.style,
    priority = prio,
    voiceKey = "peter",
    langKey = C.langKey,
    delay = delay or 0,
    cacheFile = C.cacheKey(ttsText, "peter", C.langKey),
    bundledFile = bundled and bundled.file or nil,
  }

  if prio >= 9 then
    for i = #queue, 1, -1 do
      if queue[i].priority < 9 then table.remove(queue, i) end
    end
  end
  if #queue >= 3 then
    table.sort(queue, function(x, y) return x.priority > y.priority end)
    if prio <= queue[#queue].priority then return false end
    queue[#queue] = item
  else
    queue[#queue + 1] = item
  end
  C.history[#C.history + 1] = {
    kind = kind, text = text, ttsText = ttsText, emotion = prof.tag,
    priority = prio, bundledFile = item.bundledFile,
  }
  if #C.history > 50 then table.remove(C.history, 1) end
  return true
end

function C.triggerPreMatch(match)
  if not C.enabled or not match or trackers.prematchCalled then return false end
  trackers.prematchCalled = true
  return C.enqueue("prematch", match, {}, 0.25)
end

function C.triggerPostMatch(match)
  if not C.enabled or not match or trackers.postmatchCalled then return false end
  trackers.postmatchCalled = true
  local postKind, winnerTeam = classifyPostMatch(match)
  return C.enqueue(postKind, match, { winnerTeam = winnerTeam }, 0.45)
end

local function findCachedAudio(cacheFile)
  if not (love and love.filesystem and love.filesystem.getInfo) then return nil end
  local cached = "commentary_cache/" .. cacheFile
  if love.filesystem.getInfo(cached) then return cached end
  return nil
end

local function playFile(relPath, item, masterVol)
  if not (love and love.audio and love.audio.newSource) then return false end
  local ok, src = pcall(love.audio.newSource, relPath, "stream")
  if ok and src then
    if activeSource then pcall(activeSource.stop, activeSource) end
    activeSource = src
    pcall(function()
      src:setVolume(clamp((masterVol or 0.85) * C.volume, 0, 1))
      src:play()
    end)
    local dur = nil
    pcall(function() dur = src:getDuration("seconds") end)
    C.activeLine = {
      kind = item.kind, text = item.text, ttsText = item.ttsText,
      emotion = item.emotion, priority = item.priority,
      timer = (dur and dur > 0.5) and (dur + 0.15) or math.max(2.6, #item.text * 0.055),
      hasAudio = true,
    }
    return true
  end
  return false
end

local function dispatchItem(item, masterVol)
  -- 1. Check exact dynamic cached audio first (zero API cost!)
  local cachedPath = findCachedAudio(item.cacheFile)
  if cachedPath and playFile(cachedPath, item, masterVol) then return end

  -- 2. Play bundled single-voice ElevenLabs MP3 pack immediately (zero latency, desktop + Android APK!)
  if item.bundledFile and love and love.filesystem and love.filesystem.getInfo and love.filesystem.getInfo(item.bundledFile) then
    if playFile(item.bundledFile, item, masterVol) then return end
  end

  -- 3. Optional desktop async ElevenLabs synthesis for uncached dynamic lines
  if C.apiEnabled and inChan and love and love.filesystem and love.filesystem.getSaveDirectory then
    jobSeq = jobSeq + 1
    local saveDir = love.filesystem.getSaveDirectory()
    local relPath = "commentary_cache/" .. item.cacheFile
    local outPath = saveDir .. "/" .. relPath
    local vDef = C.VOICES.peter
    local lDef = C.LANGUAGES[item.langKey] or C.LANGUAGES.en
    pendingJobs[jobSeq] = { item = item, masterVol = masterVol }
    inChan:push({
      id = jobSeq, text = item.text, ttsText = item.ttsText,
      voiceId = vDef.id, modelId = lDef.model,
      stability = item.stability, style = item.style,
      outPath = outPath, relPath = relPath, apiKey = apiKey, proxyUrl = proxyUrl,
    })
  end

  -- Audio-only state (NO on-screen subtitle rendering; tracks active timing for anti-overlap & tests)
  C.activeLine = {
    kind = item.kind, text = item.text, ttsText = item.ttsText,
    emotion = item.emotion, priority = item.priority,
    timer = clamp(2.2 + #item.text * 0.028, 2.4, 4.4), hasAudio = false,
  }
end

function C.observe(match, dt, masterVol)
  clockT = clockT + (dt or 0)
  if not C.enabled or not match then return end

  -- 1. Poll async ElevenLabs worker results without blocking
  if outChan then
    local res = outChan:pop()
    while res do
      local job = pendingJobs[res.id]
      pendingJobs[res.id] = nil
      if res.ok and job and res.relPath and not C.isSpeaking() then
        playFile(res.relPath, job.item, job.masterVol)
      end
      res = outChan:pop()
    end
  end

  -- 2. Tick active audio line
  if C.activeLine then
    C.activeLine.timer = C.activeLine.timer - dt
    local playing = false
    if activeSource then
      local ok, p = pcall(activeSource.isPlaying, activeSource)
      playing = ok and p
    end
    if not playing and C.activeLine.timer <= 0 then
      C.activeLine = nil
      activeSource = nil
    end
  end

  -- 3. Phase transitions: Pre-match intro -> Kickoff / 2nd Half -> Halftime -> Shootout -> Fulltime
  local ph = match.phase
  if ph == "intro" and not trackers.prematchCalled then
    C.triggerPreMatch(match)
  end
  if ph ~= trackers.phase then
    if ph == "play" and (trackers.phase == "kickoff" or trackers.phase == "intro" or trackers.phase == "break" or trackers.phase == nil)
        and (match.period or 1) ~= trackers.period then
      trackers.period = match.period or 1
      if trackers.period == 2 then
        C.enqueue("second_half", match, {}, 0.15)
      else
        C.enqueue("kickoff", match, {}, 0.15)
      end
    elseif ph == "break" and trackers.phase == "play" then
      C.enqueue("halftime", match, {}, 0.45)
    elseif ph == "over" and trackers.phase ~= "over" then
      C.triggerPostMatch(match)
    elseif ph == "setpiece" and match.setpiece then
      local sp = match.setpiece
      if sp.kind == "penalty" then
        C.enqueue("penalty", match, { team = sp.team }, 0.20)
      elseif sp.kind == "freekick" then
        local gx = match:oppGoalX(sp.team)
        local dGoal = math.abs(gx - sp.x)
        if dGoal < 350 then
          C.enqueue("freekick", match, { team = sp.team, dangerous = dGoal < 260 }, 0.20)
        else
          C.enqueue("foul", match, { team = sp.team }, 0.20)
        end
      elseif sp.kind == "corner" then
        C.enqueue("corner", match, { team = sp.team }, 0.20)
      end
    end
    trackers.phase = ph
  end

  -- 4. Penalty shootout live commentary (steps up -> scored / saved / missed -> shootout win)
  if ph == "shootout" and match.shootout then
    local so = match.shootout
    local kickIdx = (so.taken and ((so.taken[1] or 0) + (so.taken[2] or 0)) or 0) + 1
    if (so.state == "aim" or so.state == "ready") and (trackers.soPhase ~= so.state or trackers.soKickIdx ~= kickIdx) then
      trackers.soPhase = so.state
      trackers.soKickIdx = kickIdx
      local shooter = so.shooter or match:get(so.turn or 1, 10)
      C.enqueue("penalty_kick", match, { team = so.turn or 1, playerName = shooter and shooter.name or "the taker" }, 0.15)
    elseif (so.state == "result" or so.lastOutcome) and (so.resultSeq or kickIdx) ~= trackers.soResultSeq and so.lastOutcome then
      trackers.soResultSeq = so.resultSeq or kickIdx
      local shooter = so.shooter or match:get(so.turn or 1, 10)
      local out = so.lastOutcome
      if out == "goal" or out == "scored" then
        C.enqueue("penalty_scored", match, { team = so.turn or 1, playerName = shooter and shooter.name or "the taker" }, 0.35)
      elseif out == "saved" or out == "save" then
        C.enqueue("penalty_saved", match, { team = so.turn or 1 }, 0.20)
      elseif out == "missed" or out == "miss" or out == "wide" then
        C.enqueue("penalty_missed", match, { team = so.turn or 1 }, 0.20)
      end
    end
  end

  -- 5. Confirmed goals (delayed 0.48s so net swish & initial stadium roar land cleanly first! NO co-commentator!)
  local gSeq = match.goalSequence or 0
  if gSeq > trackers.goalSeq then
    trackers.goalSeq = gSeq
    local sc = match.scorerPlayer or match.ball.lastTouch
    local aer = (sc and (sc.kickAnim == "bicycle" or sc.state == "bicycle")) and "bicycle"
      or ((sc and (sc.kickAnim == "header" or sc.state == "header")) and "header" or nil)
    C.enqueue("goal", match, {
      team = match.scorer or (sc and sc.team) or 1,
      playerName = sc and sc.name or "the striker",
      aerial = aer,
      special = match.lastSpecialGoal,
    }, 0.48)
  end

  -- 6. Close chances (post / crossbar / narrow wide)
  local cc = match.lastCloseChance
  if cc and cc.seq and cc.seq > trackers.closeSeq then
    trackers.closeSeq = cc.seq
    C.enqueue("close_chance", match, {
      playerName = cc.shooterName, closeKind = cc.kind, team = cc.shooterTeam,
    }, 0.15)
  end

  -- 7. Match event log (yellow/red cards, saves, substitutions)
  local evs = match.events or {}
  if #evs > trackers.eventCount then
    for i = trackers.eventCount + 1, #evs do
      local e = evs[i]
      if e.kind == "yellow" then
        C.enqueue("yellow_card", match, { playerName = e.text, team = e.team }, 0.25)
      elseif e.kind == "red" then
        C.enqueue("red_card", match, { playerName = e.text, team = e.team }, 0.25)
      elseif e.kind == "sub" then
        local pOut, pIn = tostring(e.text or ""):match("^(.-)%s*%->%s*(.+)$")
        C.enqueue("substitution", match, { playerName = e.text, playerOut = pOut, playerIn = pIn, team = e.team }, 0.20)
      elseif e.kind == "save" then
        C.enqueue("save", match, { team = e.team }, 0.15)
      end
    end
    trackers.eventCount = #evs
  end

  -- 8. Live open-play: dangerous attack, possession, late-match tension
  if ph == "play" and match.ball then
    local b = match.ball
    local ow = b.owner
    if ow then
      if ow.team == trackers.lastOwnerTeam then
        trackers.possStreak = trackers.possStreak + dt
      else
        trackers.lastOwnerTeam = ow.team
        trackers.possStreak = 0
      end
      local gx = match:oppGoalX(ow.team)
      local dGoal = math.abs(gx - ow.x)
      if dGoal < 230 and math.abs(ow.y - match.H * 0.5) < 165 then
        trackers.dangerT = trackers.dangerT + dt
        if trackers.dangerT > 0.85 then
          trackers.dangerT = 0
          C.enqueue("dangerous_attack", match, { team = ow.team, playerName = ow.name }, 0)
        end
      else
        trackers.dangerT = math.max(0, trackers.dangerT - dt)
      end
      if trackers.possStreak > 6.5 then
        trackers.possStreak = 0
        C.enqueue("possession", match, { team = ow.team, playerName = ow.name }, 0)
      end
    end

    local mMin = match.clockInfo and (select(1, match:clockInfo()) or 0) or 0
    if not trackers.lateCalled and mMin >= 82 and math.abs((match.score[1] or 0) - (match.score[2] or 0)) <= 1 then
      trackers.lateCalled = true
      C.enqueue("late_match", match, {}, 0)
    end
  end

  -- 9. Dispatch highest-priority ready queued item (never overlap active audio!)
  if #queue > 0 then
    table.sort(queue, function(x, y) return x.priority > y.priority end)
    for i = 1, #queue do
      queue[i].delay = math.max(0, (queue[i].delay or 0) - dt)
    end
    local top = queue[1]
    if top.delay <= 0 then
      if (not C.activeLine) or top.priority >= 9 then
        table.remove(queue, 1)
        dispatchItem(top, masterVol)
      end
    end
  end
end

return C
