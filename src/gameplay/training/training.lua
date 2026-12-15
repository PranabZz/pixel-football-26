-- Training Ground session engine. Six sections, all on a real Match (same controls, physics, AI):
--   tutorial  Tutorial Academy: 11 lessons of checked steps (lessons.lua)
--   game      Skill Games: 5 scored challenges with medals (skill_games.lua)
--   drill     Attacking / Defending / Set-Piece practice with opposition levels (drills.lua)
--   freeroam  Free Training: open pitch presets (below)
-- Actions are detected by evaluator.lua from match state. Progress is saved by progress.lua to its own file.
-- Training is isolated: no tournament, league, player-database or attribute writes.
-- Pure Lua (headless-testable).
local Match    = require("src.gameplay.match.match")
local Nations  = require("src.data.nations")
local Scene    = require("src.gameplay.training.scene")
local Eval     = require("src.gameplay.training.evaluator")
local Progress = require("src.gameplay.training.progress")
local Lessons  = require("src.gameplay.training.lessons")
local Games    = require("src.gameplay.training.skill_games")
local Drills   = require("src.gameplay.training.drills")

local T = {}
local W, H = Match.W, Match.H

T.LESSONS, T.GAMES, T.DRILLS, T.LEVELS = Lessons, Games, Drills, Scene.LEVELS
T.FEEDBACK_OK, T.FEEDBACK_FAIL = 1.0, 1.5

local DEFAULT_CONES = {
  { x = 440, y = 240 }, { x = 440, y = 420 },
  { x = 680, y = 210 }, { x = 680, y = 450 },
  { x = 860, y = 225 }, { x = 860, y = 435 },
}

--------------------------------------------------------------------------------
-- FREE TRAINING presets (open pitch, no objective)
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
  match.trainingScenario = scenarioId
  local function sp(kind, x, y, label)
    Scene.resetFlow(match)
    Scene.unparkAll(match)
    match:startSetPiece(kind, 1, x, y, label)
  end
  if scenarioId == "fk_left" then return sp("freekick", 875, H / 2 - 88, "FREE KICK") end
  if scenarioId == "fk_right" then return sp("freekick", 875, H / 2 + 88, "FREE KICK") end
  if scenarioId == "corner_left" then return sp("corner", W - 10, 14, "CORNER") end
  if scenarioId == "corner_right" then return sp("corner", W - 10, H - 14, "CORNER") end
  if scenarioId == "defend" then
    Scene.setup(match, { ctrl = { slot = 10, x = 520, y = H / 2 }, mates = { { slot = 8, x = 460, y = H / 2 + 75 } },
      opps = { { slot = 10, x = 650, y = H / 2 } }, gk1 = true, gk2 = true, ball = { 2, 10 }, cones = DEFAULT_CONES })
  elseif scenarioId == "outside_box" then
    Scene.setup(match, { ctrl = { slot = 10, x = 870, y = H / 2 }, ball = "ctrl", gk1 = true, gk2 = true, cones = DEFAULT_CONES,
      mates = { { slot = 11, x = 910, y = H / 2 - 95 }, { slot = 8, x = 770, y = H / 2 + 80 } }, opps = { { slot = 4, x = 955, y = H / 2 + 30 } } })
  else
    Scene.setup(match, { ctrl = { slot = 10, x = W / 2, y = H / 2 }, ball = "ctrl", gk1 = true, gk2 = true, cones = DEFAULT_CONES,
      mates = { { slot = 11, x = W / 2 + 120, y = H / 2 - 85 }, { slot = 8, x = W / 2 - 60, y = H / 2 + 90 } } })
  end
end

function T.resetBall(match)
  if not match then return end
  if match.phase ~= "play" then
    T.applyScenario(match, match.trainingScenario or "center")
    return
  end
  local ctrl = match.ctrl
  if not ctrl or ctrl.trainingParked then ctrl = match:get(1, 10) end
  Scene.giveBall(match, ctrl)
end

--------------------------------------------------------------------------------
-- PROGRESS (delegates to progress.lua; names kept for callers)
--------------------------------------------------------------------------------
T.newProgress, T.loadProgress, T.saveProgress = Progress.new, Progress.load, Progress.save

function T.markCompleted(prog, lessonId)
  prog = prog or Progress.load()
  prog.completed[lessonId] = true
  Progress.save(prog)
  return prog
end
function T.isCompleted(prog, lessonId) return prog ~= nil and prog.completed ~= nil and prog.completed[lessonId] == true end
function T.completedCount(prog)
  local n = 0
  for _, l in ipairs(Lessons) do if T.isCompleted(prog, l.id) then n = n + 1 end end
  return n
end
function T.allCompleted(prog) return T.completedCount(prog) >= #Lessons end
function T.nextIncompleteIndex(prog)
  for i, l in ipairs(Lessons) do if not T.isCompleted(prog, l.id) then return i end end
  return 1
end
-- 0..1 over lessons + one medal per skill game
function T.overallProgress(prog)
  return (T.completedCount(prog) + Progress.medalCount(prog)) / (#Lessons + #Games)
end

--------------------------------------------------------------------------------
-- SESSION
--------------------------------------------------------------------------------
local function toast(sess, text, good, t) sess.toast = { text = text, good = good, t = t or 1.3 } end

function T.createSession(mode, opts)
  opts = opts or {}
  local tA = opts.teamA or Nations.all()[1]
  local tB = opts.teamB or Nations.all()[2]
  local match = Match.new(tA, tB, { humans = 1, half = 120, difficulty = "normal", weather = "sunny",
    venue = "empty_stadium", intro = false, powerups = false })
  match.trainingMode = mode or "freeroam"
  match.trainingCones = DEFAULT_CONES
  match.offsideOff = true   -- drills place receivers deliberately; parked players are not on the pitch
  local sess = {
    mode = mode or "freeroam", match = match,
    progress = opts.progress or Progress.load(),
    evs = Eval.new(match),
    phase = "play", toast = nil,
    lessonIdx = 1, stepIdx = 1, st = {}, stepT = 0,
    level = opts.level or "active",
    scenarioIdx = 1, scenarioId = opts.scenarioId or "center",
    lessonSuccess = false, successMsg = "", completedAll = false,
  }
  match.onTrainingGoalReset = function() T.resetUnit(sess) end

  if sess.mode == "tutorial" then T.startLesson(sess, opts.lessonIdx or 1)
  elseif sess.mode == "game" then T.startGame(sess, opts.gameId or Games[1].id)
  elseif sess.mode == "drill" then T.startDrill(sess, opts.drillId or Drills.attacking[1].id, opts.level)
  else T.setScenario(sess, sess.scenarioId) end
  return sess
end

-- Re-run the current unit's set-up (step / drill attempt / free-roam preset).
function T.resetUnit(sess)
  local m = sess.match
  sess.toast = nil
  if sess.mode == "tutorial" then
    local step = T.currentStep(sess)
    sess.st, sess.stepT = {}, 0
    if step then step.setup(m, sess.st, sess.evs) end
  elseif sess.mode == "drill" then
    sess.d = { }
    sess.drill.setup(m, sess.d, sess.level)
    sess.stepT = 0
  elseif sess.mode == "game" then
    return -- games run their own rounds
  else
    T.applyScenario(m, sess.scenarioId)
  end
  Eval.reset(sess.evs, m)
end
T.resetPositions = function(match, sess)
  if sess then T.resetUnit(sess) else T.applyScenario(match, match.trainingScenario) end
end

---------------------------------------------------------------- tutorial
function T.currentLesson(sess) return sess and sess.mode == "tutorial" and Lessons[sess.lessonIdx] or nil end
function T.currentStep(sess)
  local l = T.currentLesson(sess)
  return l and l.steps[sess.stepIdx]
end

-- Opens the lesson brief (objective, how-to, demo). Call T.begin to start step 1.
function T.startLesson(sess, idx)
  sess.mode = "tutorial"
  sess.lessonIdx = math.max(1, math.min(#Lessons, idx or 1))
  sess.stepIdx, sess.skipped = 1, false
  sess.lessonSuccess, sess.successMsg = false, ""
  sess.phase = "brief"
  T.resetUnit(sess)
  return Lessons[sess.lessonIdx]
end

function T.begin(sess)
  if sess.mode == "game" then return T.beginGame(sess) end
  sess.phase = "play"
  T.resetUnit(sess)
end

-- Play the current step's demonstration through the real input path (nothing is scored).
function T.demo(sess)
  local step = T.currentStep(sess)
  if not step or not step.demo then return false end
  sess.demoReturn = (sess.phase == "brief") and "brief" or "play"
  T.resetUnit(sess)
  sess.phase, sess.demoT, sess.demoState = "demo", 0, {}
  return true
end

function T.retry(sess)
  if sess.mode == "game" then return T.beginGame(sess) end
  if sess.phase == "complete" or sess.phase == "result" then sess.stepIdx = 1 end
  sess.phase = "play"
  T.resetUnit(sess)
end

-- Skip the current step (the lesson then finishes without being marked complete).
function T.skipStep(sess)
  if sess.mode ~= "tutorial" then return end
  sess.skipped = true
  T.nextStep(sess)
end

function T.nextStep(sess)
  local lesson = T.currentLesson(sess)
  if sess.stepIdx < #lesson.steps then
    sess.stepIdx = sess.stepIdx + 1
    sess.phase = "play"
    T.resetUnit(sess)
    return
  end
  sess.phase = "complete"
  sess.lessonSuccess = not sess.skipped
  if sess.lessonSuccess then
    T.markCompleted(sess.progress, lesson.id)
    sess.successMsg = "LESSON COMPLETE"
  else
    Progress.save(sess.progress)
    sess.successMsg = "LESSON FINISHED - SKIPPED STEPS ARE NOT COUNTED"
  end
end

-- Skip the whole lesson. Returns true if it was the last one.
function T.skipLesson(sess)
  if sess.mode ~= "tutorial" then return false end
  if sess.lessonIdx < #Lessons then T.startLesson(sess, sess.lessonIdx + 1); return false end
  sess.completedAll = true
  return true
end

function T.advanceAfterSuccess(sess)
  if sess.lessonIdx < #Lessons then T.startLesson(sess, sess.lessonIdx + 1); return false end
  sess.completedAll = true
  return true
end

---------------------------------------------------------------- skill games
function T.startGame(sess, id)
  sess.mode = "game"
  sess.game = Games.byId(id) or Games[1]
  sess.phase = "brief"
  T.beginGame(sess, true)
  sess.phase = "brief"
end

function T.beginGame(sess, preview)
  local G = sess.game
  local g = { score = 0, att = 0, hit = 0, round = 1, time = 0, limit = G.time, level = sess.level }
  g.toast = function(text, good) toast(sess, text, good, 1.1) end
  sess.g = g
  sess.toast = nil
  G.start(sess.match, g)
  Eval.reset(sess.evs, sess.match)
  if not preview then sess.phase = "play" end
end

local function endGame(sess)
  local G, g = sess.game, sess.g
  g.medal = Games.medal(G, g.score)
  g.newBest = Progress.recordGame(sess.progress, G.id, g.score, g.medal, (G.id == "dribbling" and g.n == 6) and g.time or nil)
  Progress.save(sess.progress)
  sess.phase = "result"
end

---------------------------------------------------------------- drills
function T.startDrill(sess, id, level)
  sess.mode = "drill"
  sess.drill = Drills.byId(id) or Drills.attacking[1]
  local lv = sess.drill.levels
  sess.level = (lv and (level and T.levelAllowed(sess.drill, level) and level or lv[1])) or nil
  sess.att, sess.succ = 0, 0
  sess.phase = "play"
  T.resetUnit(sess)
end

function T.levelAllowed(drill, level)
  for _, l in ipairs(drill.levels or {}) do if l == level then return true end end
  return false
end

function T.cycleLevel(sess, dir)
  local lv = sess.drill and sess.drill.levels
  if not lv then return end
  local i = 1
  for k, l in ipairs(lv) do if l == sess.level then i = k end end
  sess.level = lv[(i - 1 + (dir or 1)) % #lv + 1]
  sess.phase = "play"
  T.resetUnit(sess)
end

function T.levelName(id)
  for _, l in ipairs(Scene.LEVELS) do if l.id == id then return l.name end end
  return ""
end

---------------------------------------------------------------- free training
function T.setScenario(sess, scenarioId)
  sess.mode = "freeroam"
  for i, sc in ipairs(T.SCENARIOS) do
    if sc.id == scenarioId then sess.scenarioIdx, sess.scenarioId = i, sc.id end
  end
  sess.phase = "play"
  T.resetUnit(sess)
end

function T.cycleScenario(sess, dir)
  local n = #T.SCENARIOS
  sess.scenarioIdx = ((sess.scenarioIdx - 1 + (dir or 1)) % n) + 1
  T.setScenario(sess, T.SCENARIOS[sess.scenarioIdx].id)
  return T.SCENARIOS[sess.scenarioIdx]
end

--------------------------------------------------------------------------------
-- FRAME UPDATE
--------------------------------------------------------------------------------
local PASS_KINDS = { pass = true, through = true, lob = true, cross = true }
local function recordStats(prog, ev)
  local s = prog.stats
  for _, e in ipairs(ev) do
    if e.type == "release" and e.team == 1 and PASS_KINDS[e.kind] then s.passAtt = s.passAtt + 1 end
    if e.type == "received" and e.team == 1 then s.passComp = s.passComp + 1 end
    if e.type == "shot" and e.team == 1 then s.shots = s.shots + 1 end
    if e.type == "goal" and e.team == 1 then s.goals, s.onTarget = s.goals + 1, s.onTarget + 1 end
    if e.type == "save" and e.team == 2 then s.onTarget = s.onTarget + 1 end
  end
end

function T.update(sess, dt, input)
  local m = sess.match
  if sess.toast then
    sess.toast.t = sess.toast.t - dt
    if sess.toast.t <= 0 then sess.toast = nil end
  end
  if sess.phase == "brief" or sess.phase == "complete" or sess.phase == "result" then return end

  local inp = input or {}
  if sess.phase == "demo" then
    local step = T.currentStep(sess)
    inp = step and step.demo and step.demo(m, sess.demoT, sess.demoState)
    sess.demoT = sess.demoT + dt
    if not inp then
      sess.phase = sess.demoReturn or "brief"
      T.resetUnit(sess)
      return
    end
  end

  m:update(dt, inp)
  for _, p in ipairs(m.players) do
    if p.trainingParked then p.vx, p.vy, p.state, p.noPickup = 0, 0, "idle", 999 end
  end
  local ev = Eval.step(sess.evs, m, inp, dt)
  -- penalty practice: hold the shootout after each kick (the drill decides what happens next)
  for _, e in ipairs(ev) do
    if e.type == "penalty" and m.shootout then m.shootout.state = "trainhold" end
  end
  if sess.phase == "demo" then return end
  recordStats(sess.progress, ev)

  if sess.phase == "feedback" then
    sess.fbT = sess.fbT - dt
    if sess.fbT <= 0 then
      if sess.fbNext then sess.fbNext() end
    end
    return
  end

  if sess.mode == "tutorial" then
    local step = T.currentStep(sess)
    if not step then return end
    sess.stepT = sess.stepT + dt
    local res, msg = step.update(m, sess.st, ev, dt, inp, sess.evs)
    if not res and step.timeout and sess.stepT > step.timeout then res, msg = "fail", "TIME UP - TRY AGAIN" end
    if res == "ok" then
      toast(sess, msg or "GOOD!", true, T.FEEDBACK_OK)
      sess.phase, sess.fbT, sess.fbNext = "feedback", T.FEEDBACK_OK, function() T.nextStep(sess) end
    elseif res == "fail" then
      toast(sess, msg or "TRY AGAIN", false, T.FEEDBACK_FAIL)
      sess.phase, sess.fbT, sess.fbNext = "feedback", T.FEEDBACK_FAIL, function() sess.phase = "play"; T.resetUnit(sess) end
    elseif res == "progress" then
      toast(sess, "GOOD", true, 0.6)
    end
  elseif sess.mode == "game" then
    local g, G = sess.g, sess.game
    g.time = g.time + dt
    local res = G.update(m, g, ev, dt, inp)
    if res == "reset" then Eval.reset(sess.evs, m) end
    if res == "end" or (G.time and g.time >= G.time) then endGame(sess) end
  elseif sess.mode == "drill" then
    sess.stepT = sess.stepT + dt
    local res, msg = sess.drill.update(m, sess.d, ev, dt, inp)
    if not res and sess.stepT > 20 then res, msg = "fail", "TIME UP" end
    if res then
      sess.att = sess.att + 1
      if res == "success" then sess.succ = sess.succ + 1 end
      Progress.recordDrill(sess.progress, sess.drill.id, res == "success")
      toast(sess, msg or "", res == "success", 1.2)
      sess.phase, sess.fbT, sess.fbNext = "feedback", 1.2, function() sess.phase = "play"; T.resetUnit(sess) end
    end
  else
    -- free training: restart the preset shortly after the ball goes dead
    if m.phase == "out_of_play" and m.outOfPlay and m.outOfPlay.timer >= 0.9 then T.resetUnit(sess) end
    if m.phase == "shootout" then T.resetUnit(sess) end
  end
end

-- Save accumulated stats when leaving the Training Ground.
function T.endSession(sess)
  if sess and sess.progress then Progress.save(sess.progress) end
end

return T
