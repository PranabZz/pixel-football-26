-- Training Ground engine: 7 interactive Tutorial lessons + open Free Roam practice pitch.
-- Pure Lua (headless-testable; optional love.filesystem persistence when running in LÖVE).
local Match = require("src.gameplay.match.match")
local Teams = require("src.data.teams")

local T = {}
local W, H = Match.W, Match.H
local PROGRESS_FILE = "training_progress.lua"

-- Practice cone layouts for the lightweight training ground pitch
local DEFAULT_CONES = {
  { x = 440, y = 240 }, { x = 440, y = 420 },
  { x = 680, y = 210 }, { x = 680, y = 450 },
  { x = 860, y = 225 }, { x = 860, y = 435 },
}

-- Park unused players neatly along the far sideline out of the drill zone so the pitch feels
-- clean and lightweight (small number of active training players, zero AI clutter).
local function parkUnused(match, keepMap)
  local benchX1, benchX2 = 90, 180
  for _, p in ipairs(match.players) do
    local key = p.team .. ":" .. p.slot
    if not keepMap[key] then
      p.x = (p.team == 1) and benchX1 or benchX2
      p.y = 24 + (p.slot * 4)
      p.vx, p.vy = 0, 0
      p.state, p.t, p.noPickup, p.stunT = "idle", 0, 999, 0
      p.trainingParked = true
      if p.team == 1 then benchX1 = benchX1 + 26 else benchX2 = benchX2 + 26 end
    else
      p.trainingParked = false
      p.noPickup, p.stunT, p.vx, p.vy, p.state, p.t = 0, 0, 0, 0, "idle", 0
      p.charge, p.passCharge, p.throughCharge = 0, 0, 0
    end
  end
end

local function giveBall(match, p)
  local b = match.ball
  b.owner = p
  b.x, b.y, b.z = p.x + (p.dirx or 1) * 8, p.y + (p.diry or 0) * 6, 0
  b.vx, b.vy, b.vz, b.spin = 0, 0, 0, 0
  b.throughPower, b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil, nil
  b.spinnerCurve = nil
  p.gain = 0.6
  if p.team == 1 then match.ctrl = p end
end

local function resetCommon(match)
  match.phase, match.phaseT = "play", 0
  match.setpiece, match.outOfPlay, match.outOfPlayState = nil, nil, "BALL_IN_PLAY"
  match.lastShotMode, match.lastShotBy = nil, nil
  match.trainingTarget = nil
  match.trainingCones = DEFAULT_CONES
  match.banner, match.bannerT = nil, 0
end

--------------------------------------------------------------------------------
-- 7 INTERACTIVE TUTORIAL LESSONS
--------------------------------------------------------------------------------
T.LESSONS = {
  {
    id = "passing",
    num = 1,
    title = "PASSING",
    short = "PASS",
    brief = "AIM AT YOUR HIGHLIGHTED TEAMMATE & TAP PASS",
    controlHint = "TAP PASS  (MOBILE: PASS  |  PC: S)",
    highlightBtn = "pass",
    setup = function(match, state)
      resetCommon(match)
      local passer = match:get(1, 10)
      local recv   = match:get(1, 11)
      local gk1    = match:get(1, 1)
      local gk2    = match:get(2, 1)
      parkUnused(match, { ["1:1"] = true, ["1:10"] = true, ["1:11"] = true, ["2:1"] = true })
      gk1.x, gk1.y, gk1.dirx, gk1.diry = 32, H/2, 1, 0
      gk2.x, gk2.y, gk2.dirx, gk2.diry = W - 32, H/2, -1, 0
      passer.x, passer.y, passer.dirx, passer.diry = 500, H/2, 1, 0
      recv.x,   recv.y,   recv.dirx,   recv.diry   = 680, H/2 - 55, -1, 0
      giveBall(match, passer)
      match.trainingCones = {
        { x = 560, y = H/2 - 80 }, { x = 620, y = H/2 - 90 },
        { x = 560, y = H/2 + 40 }, { x = 620, y = H/2 + 25 },
      }
      match.trainingTarget = { x = recv.x, y = recv.y, r = 22, label = "PASS HERE", follow = recv }
      state.startPlayer = passer
      state.startPasses = match.stats[1].passes
      state.targetPlayer = recv
      state.passed = false
    end,
    check = function(match, dt, state)
      local recv = state.targetPlayer
      if match.trainingTarget and recv then
        match.trainingTarget.x, match.trainingTarget.y = recv.x, recv.y
      end
      if match.stats[1].passes > state.startPasses then state.passed = true end
      local o = match.ball.owner
      if state.passed and o and o.team == 1 and o ~= state.startPlayer and not o.trainingParked then
        return true, "CLEAN PASS COMPLETED!"
      end
      -- Also complete if ball arrived right at receiver's feet after a pass
      if state.passed and recv and math.abs(match.ball.x - recv.x) < 28 and math.abs(match.ball.y - recv.y) < 28 then
        return true, "CLEAN PASS COMPLETED!"
      end
      return false
    end,
  },
  {
    id = "shooting",
    num = 2,
    title = "SHOOTING",
    short = "SHOOT",
    brief = "AIM TOWARD GOAL & TAP SHOOT TO SCORE",
    controlHint = "TAP / HOLD SHOOT  (MOBILE: SHOOT  |  PC: A)",
    highlightBtn = "shoot",
    setup = function(match, state)
      resetCommon(match)
      local striker = match:get(1, 10)
      local gk1     = match:get(1, 1)
      local gk2     = match:get(2, 1)
      parkUnused(match, { ["1:1"] = true, ["1:10"] = true, ["2:1"] = true })
      gk1.x, gk1.y, gk1.dirx, gk1.diry = 32, H/2, 1, 0
      gk2.x, gk2.y, gk2.dirx, gk2.diry = W - 26, H/2 + 16, -1, 0
      striker.x, striker.y, striker.dirx, striker.diry = 940, H/2 - 14, 1, 0
      giveBall(match, striker)
      match.trainingCones = {
        { x = 860, y = H/2 - 70 }, { x = 860, y = H/2 + 70 },
        { x = 940, y = H/2 - 80 }, { x = 940, y = H/2 + 80 },
      }
      match.trainingTarget = { x = W - 12, y = H/2 - 18, r = 24, label = "SCORE" }
      state.startScore = match.score[1]
    end,
    check = function(match, dt, state)
      if match.score[1] > state.startScore then
        return true, "GREAT FINISH! GOAL SCORED!"
      end
      return false
    end,
  },
  {
    id = "chip_shot",
    num = 3,
    title = "CHIP SHOT",
    short = "CHIP",
    brief = "SWIPE UP ON SHOOT TO LOB THE ADVANCING KEEPER",
    controlHint = "SWIPE UP ON SHOOT  (PC: D / CTRL+A)",
    highlightBtn = "shoot",
    swipeHint = "up",
    setup = function(match, state)
      resetCommon(match)
      local striker = match:get(1, 10)
      local gk1     = match:get(1, 1)
      local gk2     = match:get(2, 1)
      parkUnused(match, { ["1:1"] = true, ["1:10"] = true, ["2:1"] = true })
      gk1.x, gk1.y, gk1.dirx, gk1.diry = 32, H/2, 1, 0
      -- Keeper rushes out off the line to invite the chip!
      gk2.x, gk2.y, gk2.dirx, gk2.diry = W - 120, H/2, -1, 0
      striker.x, striker.y, striker.dirx, striker.diry = 865, H/2, 1, 0
      giveBall(match, striker)
      match.trainingCones = {
        { x = 840, y = H/2 - 60 }, { x = 840, y = H/2 + 60 },
        { x = 960, y = H/2 - 60 }, { x = 960, y = H/2 + 60 },
      }
      match.trainingTarget = { x = W - 18, y = H/2, r = 26, label = "CHIP OVER GK" }
      state.startScore = match.score[1]
      state.startShotSeq = match.lastShotSeq or 0
      state.chipped = false
      state.peakZ = 0
    end,
    check = function(match, dt, state)
      local b = match.ball
      if (match.lastShotSeq or 0) > state.startShotSeq and match.lastShotMode == "chip" then
        state.chipped = true
      end
      if b.z and b.z > state.peakZ then state.peakZ = b.z end
      if state.chipped and (match.score[1] > state.startScore
         or (state.peakZ >= 18 and b.x > W - 115 and math.abs(b.y - H/2) < 95)) then
        return true, "BEAUTIFUL CHIP OVER THE KEEPER!"
      end
      return false
    end,
  },
  {
    id = "through_ball",
    num = 4,
    title = "THROUGH BALL",
    short = "THROUGH",
    brief = "TAP THROUGH TO SEND THE BALL INTO OPEN SPACE",
    controlHint = "TAP THROUGH  (MOBILE: THROUGH  |  PC: X)",
    highlightBtn = "through",
    setup = function(match, state)
      resetCommon(match)
      local mid    = match:get(1, 8)
      local runner = match:get(1, 10)
      local def    = match:get(2, 4)
      local gk1    = match:get(1, 1)
      local gk2    = match:get(2, 1)
      parkUnused(match, { ["1:1"] = true, ["1:8"] = true, ["1:10"] = true, ["2:1"] = true, ["2:4"] = true })
      gk1.x, gk1.y, gk1.dirx, gk1.diry = 32, H/2, 1, 0
      gk2.x, gk2.y, gk2.dirx, gk2.diry = W - 32, H/2, -1, 0
      mid.x,    mid.y,    mid.dirx,    mid.diry    = 560, H/2 + 20, 1, -0.2
      runner.x, runner.y, runner.dirx, runner.diry = 700, H/2 - 68, 1, 0
      def.x,    def.y,    def.dirx,    def.diry    = 745, H/2 + 12, -1, 0
      giveBall(match, mid)
      match.trainingCones = {
        { x = 790, y = H/2 - 110 }, { x = 890, y = H/2 - 110 },
        { x = 790, y = H/2 - 25 },  { x = 890, y = H/2 - 25 },
      }
      match.trainingTarget = { x = 845, y = H/2 - 68, r = 32, label = "SPACE" }
      state.startPlayer = mid
      state.runner = runner
      state.startPasses = match.stats[1].passes
      state.sentThrough = false
    end,
    check = function(match, dt, state)
      local b = match.ball
      if b.throughPower or (match.stats[1].passes > state.startPasses and b.owner ~= state.startPlayer) then
        state.sentThrough = true
      end
      if state.sentThrough then
        local o = b.owner
        if o and o.team == 1 and o ~= state.startPlayer and o.x > 680 then
          return true, "EXCELLENT THROUGH BALL!"
        end
        if b.x > 730 and b.x < W - 30 and b.y > 100 and b.y < H - 100 then
          return true, "EXCELLENT THROUGH BALL!"
        end
      end
      return false
    end,
  },
  {
    id = "defending",
    num = 5,
    title = "DEFENDING",
    short = "DEFEND",
    brief = "PRESS & TACKLE THE OPPONENT TO WIN THE BALL",
    controlHint = "SPRINT + TACKLE  (MOBILE: TACKLE  |  PC: A / D)",
    highlightBtn = "shoot",
    setup = function(match, state)
      resetCommon(match)
      local def = match:get(1, 4)
      local opp = match:get(2, 10)
      local gk1 = match:get(1, 1)
      local gk2 = match:get(2, 1)
      parkUnused(match, { ["1:1"] = true, ["1:4"] = true, ["2:1"] = true, ["2:10"] = true })
      gk1.x, gk1.y, gk1.dirx, gk1.diry = 32, H/2, 1, 0
      gk2.x, gk2.y, gk2.dirx, gk2.diry = W - 32, H/2, -1, 0
      def.x, def.y, def.dirx, def.diry = 540, H/2, 1, 0
      opp.x, opp.y, opp.dirx, opp.diry = 635, H/2, -1, 0
      giveBall(match, opp)
      match.ctrl = def
      match.trainingCones = {
        { x = 490, y = H/2 - 75 }, { x = 680, y = H/2 - 75 },
        { x = 490, y = H/2 + 75 }, { x = 680, y = H/2 + 75 },
      }
      match.trainingTarget = { x = opp.x, y = opp.y, r = 22, label = "WIN BALL", follow = opp }
      state.opp = opp
    end,
    check = function(match, dt, state)
      if match.trainingTarget and state.opp then
        match.trainingTarget.x, match.trainingTarget.y = state.opp.x, state.opp.y
      end
      local o = match.ball.owner
      if o and o.team == 1 and not o.trainingParked then
        return true, "POSSESSION WON! SOLID DEFENDING!"
      end
      return false
    end,
  },
  {
    id = "free_kick",
    num = 6,
    title = "FREE KICKS",
    short = "FREE KICK",
    brief = "AIM AROUND OR OVER THE WALL & TAKE THE FREE KICK",
    controlHint = "AIM + TAP SHOOT  (2-STEP FREE KICK)",
    highlightBtn = "shoot",
    setup = function(match, state)
      resetCommon(match)
      for _, p in ipairs(match.players) do p.trainingParked = false end
      match:startSetPiece("freekick", 1, 865, H/2 - 20, "FREE KICK DRILL")
      match.trainingCones = {
        { x = 865, y = H/2 - 90 }, { x = 865, y = H/2 + 50 },
      }
      match.trainingTarget = { x = W - 12, y = H/2 - 15, r = 24, label = "TARGET" }
      state.wasSetPiece = true
      state.kicked = false
      state.startScore = match.score[1]
    end,
    check = function(match, dt, state)
      if match.phase == "setpiece" then
        state.wasSetPiece = true
      elseif state.wasSetPiece then
        state.kicked = true
      end
      if not state.kicked then return false end
      if match.score[1] > state.startScore then
        return true, "WHAT A FREE KICK GOAL!"
      end
      local b = match.ball
      if b.x > W - 125 and math.abs(b.y - H/2) < 115 then
        return true, "GREAT FREE KICK DELIVERY!"
      end
      return false
    end,
  },
  {
    id = "corners",
    num = 7,
    title = "CORNERS",
    short = "CORNER",
    brief = "AIM INTO THE PENALTY BOX & DELIVER THE CORNER",
    controlHint = "AIM + TAP PASS / SHOOT",
    highlightBtn = "pass",
    setup = function(match, state)
      resetCommon(match)
      for _, p in ipairs(match.players) do p.trainingParked = false end
      match:startSetPiece("corner", 1, W - 10, 14, "CORNER DRILL")
      match.trainingCones = {
        { x = W - 140, y = H/2 - 95 }, { x = W - 140, y = H/2 + 95 },
      }
      match.trainingTarget = { x = W - 95, y = H/2, r = 34, label = "CROSS ZONE" }
      state.wasSetPiece = true
      state.kicked = false
      state.startScore = match.score[1]
    end,
    check = function(match, dt, state)
      if match.phase == "setpiece" then
        state.wasSetPiece = true
      elseif state.wasSetPiece then
        state.kicked = true
      end
      if not state.kicked then return false end
      if match.score[1] > state.startScore then
        return true, "CORNER CONVERTED! GOAL!"
      end
      local b = match.ball
      if b.x > W - 185 and math.abs(b.y - H/2) < 145 and b.y > 65 then
        return true, "DANGEROUS CORNER DELIVERED!"
      end
      return false
    end,
  },
}

--------------------------------------------------------------------------------
-- 7 FREE ROAM PRACTICE SCENARIOS
--------------------------------------------------------------------------------
T.SCENARIOS = {
  { id = "center",       name = "CENTER PITCH",   short = "CENTER" },
  { id = "outside_box",  name = "OUTSIDE BOX",    short = "BOX EDGE" },
  { id = "fk_left",      name = "LEFT FREE KICK", short = "FK LEFT" },
  { id = "fk_right",     name = "RIGHT FREE KICK",short = "FK RIGHT" },
  { id = "corner_left",  name = "LEFT CORNER",    short = "CORNER L" },
  { id = "corner_right", name = "RIGHT CORNER",   short = "CORNER R" },
  { id = "defend",       name = "DEFEND DRILL",   short = "DEFEND" },
}

function T.applyScenario(match, scenarioId)
  scenarioId = scenarioId or "center"
  resetCommon(match)
  match.trainingScenario = scenarioId

  if scenarioId == "fk_left" then
    for _, p in ipairs(match.players) do p.trainingParked = false end
    match:startSetPiece("freekick", 1, 875, H/2 - 88, "FREE ROAM FK")
    return
  elseif scenarioId == "fk_right" then
    for _, p in ipairs(match.players) do p.trainingParked = false end
    match:startSetPiece("freekick", 1, 875, H/2 + 88, "FREE ROAM FK")
    return
  elseif scenarioId == "corner_left" then
    for _, p in ipairs(match.players) do p.trainingParked = false end
    match:startSetPiece("corner", 1, W - 10, 14, "FREE ROAM CORNER")
    return
  elseif scenarioId == "corner_right" then
    for _, p in ipairs(match.players) do p.trainingParked = false end
    match:startSetPiece("corner", 1, W - 10, H - 14, "FREE ROAM CORNER")
    return
  end

  -- Open pitch scenarios: focused small-sided training players + cones
  local gk1 = match:get(1, 1)
  local gk2 = match:get(2, 1)
  local st  = match:get(1, 10)
  local rw  = match:get(1, 11)
  local mid = match:get(1, 8)
  local def1 = match:get(2, 4)
  local opp  = match:get(2, 10)

  if scenarioId == "defend" then
    parkUnused(match, { ["1:1"] = true, ["1:10"] = true, ["1:8"] = true, ["2:1"] = true, ["2:10"] = true })
    gk1.x, gk1.y, gk1.dirx, gk1.diry = 32, H/2, 1, 0
    gk2.x, gk2.y, gk2.dirx, gk2.diry = W - 32, H/2, -1, 0
    st.x,  st.y,  st.dirx,  st.diry  = 520, H/2, 1, 0
    mid.x, mid.y, mid.dirx, mid.diry = 460, H/2 + 75, 1, 0
    opp.x, opp.y, opp.dirx, opp.diry = 650, H/2, -1, 0
    giveBall(match, opp)
    match.ctrl = st
  elseif scenarioId == "outside_box" then
    parkUnused(match, { ["1:1"] = true, ["1:10"] = true, ["1:11"] = true, ["1:8"] = true, ["2:1"] = true, ["2:4"] = true })
    gk1.x, gk1.y, gk1.dirx, gk1.diry = 32, H/2, 1, 0
    gk2.x, gk2.y, gk2.dirx, gk2.diry = W - 32, H/2, -1, 0
    st.x,  st.y,  st.dirx,  st.diry  = 870, H/2, 1, 0
    rw.x,  rw.y,  rw.dirx,  rw.diry  = 910, H/2 - 95, 1, 0
    mid.x, mid.y, mid.dirx, mid.diry = 770, H/2 + 80, 1, 0
    def1.x, def1.y, def1.dirx, def1.diry = 955, H/2 + 30, -1, 0
    giveBall(match, st)
  else -- "center"
    parkUnused(match, { ["1:1"] = true, ["1:10"] = true, ["1:11"] = true, ["1:8"] = true, ["2:1"] = true })
    gk1.x, gk1.y, gk1.dirx, gk1.diry = 32, H/2, 1, 0
    gk2.x, gk2.y, gk2.dirx, gk2.diry = W - 32, H/2, -1, 0
    st.x,  st.y,  st.dirx,  st.diry  = W/2, H/2, 1, 0
    rw.x,  rw.y,  rw.dirx,  rw.diry  = W/2 + 120, H/2 - 85, 1, 0
    mid.x, mid.y, mid.dirx, mid.diry = W/2 - 60, H/2 + 90, 1, 0
    giveBall(match, st)
  end
end

function T.resetBall(match)
  if not match then return end
  local ctrl = match.ctrl or match:get(1, 10)
  if not ctrl or ctrl.trainingParked then ctrl = match:get(1, 10) end
  if match.phase == "setpiece" or match.phase == "out_of_play" or match.phase == "goal" then
    T.applyScenario(match, match.trainingScenario or "center")
    return
  end
  giveBall(match, ctrl)
end

function T.resetPositions(match, session)
  if not match then return end
  if session and session.mode == "tutorial" then
    T.startLesson(session, session.lessonIdx)
  else
    T.applyScenario(match, (session and session.scenarioId) or match.trainingScenario or "center")
  end
end

--------------------------------------------------------------------------------
-- PROGRESS PERSISTENCE (local save via love.filesystem + headless memory fallback)
--------------------------------------------------------------------------------
local memProgress = nil

function T.newProgress()
  return { completed = {} }
end

function T.loadProgress()
  if love and love.filesystem and love.filesystem.getInfo and love.filesystem.getInfo(PROGRESS_FILE) then
    local ok, chunk = pcall(love.filesystem.load, PROGRESS_FILE)
    if ok and chunk then
      local ok2, data = pcall(chunk)
      if ok2 and type(data) == "table" and type(data.completed) == "table" then
        memProgress = data
        return data
      end
    end
  end
  if memProgress then return memProgress end
  memProgress = T.newProgress()
  return memProgress
end

function T.saveProgress(prog)
  prog = prog or T.newProgress()
  memProgress = prog
  if love and love.filesystem and love.filesystem.write then
    local parts = { "return { completed = {" }
    for id, done in pairs(prog.completed or {}) do
      if done then
        parts[#parts + 1] = string.format("  [%q] = true,", tostring(id))
      end
    end
    parts[#parts + 1] = "} }\n"
    pcall(love.filesystem.write, PROGRESS_FILE, table.concat(parts, "\n"))
  end
  return true
end

function T.markCompleted(prog, lessonId)
  prog = prog or T.loadProgress()
  prog.completed = prog.completed or {}
  prog.completed[lessonId] = true
  T.saveProgress(prog)
  return prog
end

function T.isCompleted(prog, lessonId)
  return prog and prog.completed and prog.completed[lessonId] == true or false
end

function T.completedCount(prog)
  local n = 0
  for _, l in ipairs(T.LESSONS) do
    if T.isCompleted(prog, l.id) then n = n + 1 end
  end
  return n
end

function T.allCompleted(prog)
  return T.completedCount(prog) >= #T.LESSONS
end

function T.nextIncompleteIndex(prog)
  for i, l in ipairs(T.LESSONS) do
    if not T.isCompleted(prog, l.id) then return i end
  end
  return 1
end

--------------------------------------------------------------------------------
-- SESSION LIFECYCLE
--------------------------------------------------------------------------------
function T.createSession(mode, opts)
  opts = opts or {}
  local tA = opts.teamA or Teams.all[1]
  local tB = opts.teamB or Teams.all[2]
  local match = Match.new(tA, tB, {
    humans = 1,
    half = 120,
    difficulty = "easy",
    weather = "sunny",
    venue = "empty_stadium",
    intro = false,
    powerups = false,
  })
  match.trainingMode = mode or "freeroam"
  match.trainingCones = DEFAULT_CONES

  local session = {
    mode = mode or "freeroam",
    match = match,
    progress = opts.progress or T.loadProgress(),
    lessonIdx = opts.lessonIdx or 1,
    lessonState = {},
    lessonSuccess = false,
    successMsg = "",
    successT = 0,
    scenarioIdx = 1,
    scenarioId = opts.scenarioId or "center",
    completedAll = false,
  }

  -- Auto-reset cleanly after a goal in Free Roam without kickoff cutscene
  match.onTrainingGoalReset = function(m)
    if session.mode == "freeroam" then
      T.applyScenario(m, session.scenarioId)
    elseif session.mode == "tutorial" and not session.lessonSuccess then
      T.startLesson(session, session.lessonIdx)
    end
  end

  if session.mode == "tutorial" then
    T.startLesson(session, session.lessonIdx)
  else
    T.setScenario(session, session.scenarioId)
  end
  return session
end

function T.currentLesson(session)
  if not session or session.mode ~= "tutorial" then return nil end
  return T.LESSONS[session.lessonIdx]
end

function T.startLesson(session, idx)
  idx = math.max(1, math.min(#T.LESSONS, idx or 1))
  session.lessonIdx = idx
  session.lessonState = {}
  session.lessonSuccess = false
  session.successMsg = ""
  session.successT = 0
  local lesson = T.LESSONS[idx]
  if lesson and lesson.setup then
    lesson.setup(session.match, session.lessonState)
  end
  return lesson
end

function T.skipLesson(session)
  if not session or session.mode ~= "tutorial" then return false end
  if session.lessonIdx < #T.LESSONS then
    T.startLesson(session, session.lessonIdx + 1)
    return false -- more lessons remain
  else
    session.completedAll = true
    return true -- finished final lesson
  end
end

function T.setScenario(session, scenarioId)
  for i, sc in ipairs(T.SCENARIOS) do
    if sc.id == scenarioId then
      session.scenarioIdx = i
      session.scenarioId = sc.id
      break
    end
  end
  T.applyScenario(session.match, session.scenarioId)
end

function T.cycleScenario(session, dir)
  local n = #T.SCENARIOS
  session.scenarioIdx = ((session.scenarioIdx - 1 + (dir or 1)) % n) + 1
  session.scenarioId = T.SCENARIOS[session.scenarioIdx].id
  T.applyScenario(session.match, session.scenarioId)
  return T.SCENARIOS[session.scenarioIdx]
end

-- Update training session each frame (calls match:update and checks lesson completion)
function T.update(session, dt, input)
  local match = session.match
  match:update(dt, input or {})

  -- Keep parked players stationary out of the drill zone
  for _, p in ipairs(match.players) do
    if p.trainingParked then
      p.vx, p.vy = 0, 0
      p.state = "idle"
      p.noPickup = 999
    end
  end

  if session.mode == "freeroam" then
    -- In Free Roam, if ball goes out of play, reset smoothly after a brief beat
    if match.phase == "out_of_play" and match.outOfPlay and match.outOfPlay.timer >= 0.9 then
      T.applyScenario(match, session.scenarioId)
    end
    return
  end

  -- Tutorial mode
  if session.lessonSuccess then
    session.successT = session.successT + dt
    return
  end

  local lesson = T.LESSONS[session.lessonIdx]
  if lesson and lesson.check then
    local ok, msg = lesson.check(match, dt, session.lessonState)
    if ok then
      session.lessonSuccess = true
      session.successMsg = msg or "LESSON COMPLETE!"
      session.successT = 0
      T.markCompleted(session.progress, lesson.id)
      return
    end
  end

  -- If ball goes out of play in tutorial without completing the lesson, auto-reset after 1.1s so the player can retry immediately!
  if match.phase == "out_of_play" and match.outOfPlay and match.outOfPlay.timer >= 1.1 then
    T.startLesson(session, session.lessonIdx)
  end
end

function T.advanceAfterSuccess(session)
  if session.lessonIdx < #T.LESSONS then
    T.startLesson(session, session.lessonIdx + 1)
    return false
  else
    session.completedAll = true
    return true
  end
end

return T
