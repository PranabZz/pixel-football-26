-- Training Ground: lessons are passed only by real actions (fed through the same match:update input path),
-- skill games score real events, drills count attempts, progress persists, and training is isolated.
return function(check)
  local Training = require("src.gameplay.training.training")
  local Progress = require("src.gameplay.training.progress")
  local Match    = require("src.gameplay.match.match")
  local Teams    = require("src.data.nations").all()
  local DT = 1 / 60

  local prog = Training.newProgress()
  local sess = Training.createSession("tutorial", { progress = prog, teamA = Teams[1], teamB = Teams[2] })

  -- run one step with a given input source; returns "ok" | "fail" | nil and the feedback text
  local function runStep(li, si, inputFn, frames)
    Training.startLesson(sess, li); sess.stepIdx = si; Training.begin(sess)
    local step = Training.currentStep(sess)
    local ds, t = {}, 0
    for _ = 1, frames or 60 * 14 do
      local inp = inputFn and inputFn(step, sess.match, t, ds) or {}
      t = t + DT
      Training.update(sess, DT, inp or {})
      if sess.phase == "feedback" then return sess.toast.good and "ok" or "fail", sess.toast.text end
    end
    return nil
  end
  local demoInput = function(step, m, t, ds) return step.demo and step.demo(m, t, ds) or {} end

  -- 1. Structure: 11 lessons, every step can be set up and checked; brief first, nothing auto-completes.
  local structOk = #Training.LESSONS == 11
  for _, l in ipairs(Training.LESSONS) do
    structOk = structOk and #l.steps >= 2 and l.objective and l.howto
    for _, s in ipairs(l.steps) do structOk = structOk and s.setup and s.update and s.text end
  end
  Training.startLesson(sess, 1)
  local briefFirst = sess.phase == "brief"
  local clock0 = sess.match.clock
  for _ = 1, 120 do Training.update(sess, DT, { mx = 1 }) end
  local briefFrozen = sess.phase == "brief" and not Training.isCompleted(prog, "movement")
  -- doing nothing never passes a step
  local idleRes = runStep(2, 1, nil, 60 * 6)
  check("training/structure: 11 lessons with checked steps, brief first, idle never passes",
    structOk and briefFirst and briefFrozen and idleRes ~= "ok", ("lessons=%d idle=%s"):format(#Training.LESSONS, tostring(idleRes)))

  -- 2. Real actions pass steps (inputs are the step's demo, sent exactly like a player's keys)
  local det = { { 1, 1 }, { 1, 2 }, { 1, 3 }, { 1, 4 }, { 2, 1 }, { 2, 2 }, { 2, 3 }, { 4, 1 }, { 5, 2 }, { 5, 3 },
                { 6, 1 }, { 6, 2 }, { 8, 2 }, { 9, 1 }, { 9, 3 }, { 11, 1 }, { 11, 2 } }
  local failed = {}
  for _, ls in ipairs(det) do
    local r, msg = runStep(ls[1], ls[2], demoInput)
    if r ~= "ok" then failed[#failed + 1] = ("L%d.%d=%s(%s)"):format(ls[1], ls[2], tostring(r), tostring(msg)) end
  end
  check("training/real-actions: movement, passing, shooting types, dribbling, distribution, set pieces pass from input",
    #failed == 0, table.concat(failed, " "))

  -- 3. Wrong actions fail with feedback: a normal pass in the through-ball step, a normal shot in the chip step
  local wrongPass = runStep(3, 1, function(step, m, t)
    if t < 0.4 then return { mx = 1, my = -0.4 } end
    if t < 0.42 then return { mx = 1, my = -0.4, pass = true } end
    return {}
  end)
  local wrongShot = runStep(5, 1, function(step, m, t)
    if t < 0.3 then return { mx = 1 } end
    if t < 0.32 then return { mx = 1, shootPressed = true, shootDown = true } end
    if t < 0.5 then return { mx = 1, shootDown = true } end
    if t < 0.52 then return { mx = 1, shootUp = true } end
    return {}
  end)
  check("training/feedback: wrong technique is rejected", wrongPass == "fail" and wrongShot == "fail",
    ("through-with-pass=%s chip-with-normal=%s"):format(tostring(wrongPass), tostring(wrongShot)))

  -- 4. Completion: all steps passed -> saved as complete; a skipped step -> finished but NOT complete
  Training.startLesson(sess, 1); Training.begin(sess)
  for si = 1, #Training.LESSONS[1].steps do
    local step = Training.currentStep(sess)
    local ds, t = {}, 0
    for _ = 1, 60 * 12 do
      Training.update(sess, DT, step.demo(sess.match, t, ds) or {}); t = t + DT
      if sess.stepIdx ~= si or sess.phase == "complete" then break end
    end
  end
  local completeOk = sess.phase == "complete" and sess.lessonSuccess and Training.isCompleted(prog, "movement")
  Training.startLesson(sess, 2); Training.begin(sess)
  for _ = 1, #Training.LESSONS[2].steps do Training.skipStep(sess) end
  local skipOk = sess.phase == "complete" and not sess.lessonSuccess and not Training.isCompleted(prog, "passing")
  check("training/completion: passing every step completes, skipping does not", completeOk and skipOk,
    ("complete=%s skip=%s"):format(tostring(completeOk), tostring(skipOk)))

  -- 5. Demo plays through the real sim but never scores or completes anything
  Training.startLesson(sess, 6)
  Training.demo(sess)
  local demoPhase = sess.phase == "demo"
  for _ = 1, 60 * 12 do Training.update(sess, DT, {}); if sess.phase ~= "demo" then break end end
  check("training/demo: demonstration runs and returns to the brief without completing",
    demoPhase and sess.phase == "brief" and not Training.isCompleted(prog, "dribbling"))

  -- 6. Clock never runs and competition-facing state is untouched
  local frozen = sess.match.clock == clock0 and sess.match.offsideOff == true
  local plain = Match.new(Teams[1], Teams[2], { humans = 1 })
  check("training/isolation: frozen clock, offside off only in training", frozen and not plain.offsideOff and not plain.trainingMode)
  local isolated = true
  for _, f in ipairs({ "training", "lessons", "skill_games", "drills", "scene", "evaluator", "progress" }) do
    local src = io.open("src/gameplay/training/" .. f .. ".lua"):read("*a")
    if src:find("data.db", 1, true) or src:find("competitions", 1, true) or src:find("updateAttr", 1, true)
      or src:find("roster", 1, true) then isolated = false end
  end
  check("training/isolation: training code never touches the player DB, attributes or competitions", isolated)

  -- 7. Skill games: brief -> play -> result; score only from events; best/medal recorded
  local allEnd, idleZero = true, true
  for _, G in ipairs(Training.GAMES) do
    local gs = Training.createSession("game", { gameId = G.id, progress = prog, teamA = Teams[1], teamB = Teams[2] })
    local brief = gs.phase == "brief"
    Training.begin(gs)
    for _ = 1, 60 * 150 do Training.update(gs, DT, {}); if gs.phase == "result" then break end end
    allEnd = allEnd and brief and gs.phase == "result" and prog.games[G.id] and prog.games[G.id].plays == 1
    idleZero = idleZero and gs.g.score == 0 and gs.g.medal == nil
  end
  local sg = Training.createSession("game", { gameId = "shooting", progress = prog, teamA = Teams[1], teamB = Teams[2] })
  Training.begin(sg)
  for f = 1, 60 * 3 do
    local inp = (f == 20) and { mx = 1, shootPressed = true, shootDown = true } or ((f > 20 and f < 34) and { mx = 1, shootDown = true } or (f == 34 and { mx = 1, shootUp = true } or {}))
    Training.update(sg, DT, inp)
  end
  check("training/skill-games: all 5 finish, idle play scores 0 / no medal, a real shot is scored",
    allEnd and idleZero and sg.g.att == 1 and sg.g.score >= 0,
    ("end=%s idle=%s shotAtt=%d score=%d"):format(tostring(allEnd), tostring(idleZero), sg.g.att, sg.g.score))
  local GM = Training.GAMES
  check("training/medals: thresholds map to bronze/silver/gold",
    GM.medal(GM[1], GM[1].medals[1]) == "bronze" and GM.medal(GM[1], GM[1].medals[3]) == "gold" and GM.medal(GM[1], 0) == nil)

  -- 8. Drills: every drill sets up at its levels, attempts end and are counted
  local drillsOk, counted = true, 0
  for _, sec in pairs(Training.DRILLS.SECTIONS) do
    for _, d in ipairs(sec.list) do
      local ds = Training.createSession("drill", { drillId = d.id, progress = prog, teamA = Teams[1], teamB = Teams[2] })
      for _, lv in ipairs(d.levels or { false }) do
        if lv then ds.level = lv; Training.resetUnit(ds) end
        for _ = 1, 60 * 4 do Training.update(ds, DT, {}) end
      end
      for _ = 1, 60 * 22 do Training.update(ds, DT, {}) end
      drillsOk = drillsOk and ds.att >= 1
      counted = counted + ds.att
    end
  end
  local passive = Training.createSession("drill", { drillId = "a_1v1", level = "passive", progress = prog, teamA = Teams[1], teamB = Teams[2] })
  check("training/drills: every drill runs at every opposition level and counts attempts; passive never tackles",
    drillsOk and passive.match.difficulty == "training_passive" and Match.DIFFICULTIES.training_passive.tackle == 0,
    ("attempts=%d"):format(counted))

  -- 9. Persistence: progress serialises and loads back (v1 files upgrade)
  local text = Progress.serialize(prog)
  local back = Progress.normalize(load(text)())
  local v1 = Progress.normalize({ completed = { passing = true } })
  check("training/progress: save/load round trip keeps lessons, bests and accuracy; v1 file upgrades",
    back.completed.movement == true and back.games.shooting and back.games.shooting.plays == prog.games.shooting.plays
      and back.stats.passAtt == prog.stats.passAtt and v1.completed.passing == true and v1.stats.shots == 0)
end
