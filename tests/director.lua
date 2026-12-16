-- Broadcast director: foul beats follow the match's dead-ball window, shots are tracked, power-shot slow
-- motion is capped, every state ends on its own, and the director never changes the ball.
return function(check, Match, Teams)
  local D = require("src.presentation.broadcast.director")
  local Pacing = require("src.gameplay.match.pacing")

  -- foul: minor window shorter than red; reaction then referee beat; camera framed on the incident
  check("pacing: minor foul window is shorter than a red-card / penalty window",
    Pacing.foulWindow(1) < Pacing.foulWindow(2) and Pacing.foulWindow(2) < Pacing.foulWindow(3, true))
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 600 })
  m.phase = "play"
  local d = D.new(m)
  m:whistleFoul(m:get(2, 4), m:get(1, 10), 600, Match.H / 2, "late tackle", 1)
  local seen = {}
  for _ = 1, 300 do
    m:update(1 / 60, {}); D.update(d, m, 1 / 60)
    seen[d.state] = seen[d.state] or (D.camera(d, m) ~= nil)
    if m.phase == "setpiece" then break end
  end
  check("director/foul: reaction then referee beat, both framed, then back to normal play",
    seen.FOUL_REACTION and seen.REFEREE_PRESENTATION and d.state == "NORMAL_PLAY" and m.phase == "setpiece")

  -- power shot: anticipation -> tracking with slow motion (capped), ball untouched by the director
  m = Match.new(Teams[1], Teams[2], { humans = 0, half = 600 })
  m.phase = "play"
  d = D.new(m)
  local k = m:get(1, 10)
  local b = m.ball
  m.lastShotBy, m.lastShotSeq = k, (m.lastShotSeq or 0) + 1
  -- wind-up: the shot counter ticks while the kicker still has the ball; release on frame 8
  b.owner, b.x, b.y, b.z, b.vx, b.vy, b.vz, b.powerShot = k, 700, Match.H / 2, 0, 0, 0, 0, true
  local states, slowT, minScale, untouched = {}, 0, 1, true
  for i = 1, 400 do
    if i == 8 then b.owner, b.vx = nil, 600 end
    local bx, bvx = b.x, b.vx
    local sc = D.update(d, m, 1 / 60)
    if b.x ~= bx or b.vx ~= bvx then untouched = false end
    states[d.state] = true
    if sc < 1 then slowT = slowT + 1 / 60 end
    minScale = math.min(minScale, sc)
    b.x = b.x + b.vx * (1 / 60) * sc       -- ball keeps flying (no goal: stays in play)
    if b.x > Match.W - 40 then b.vx = 0 end
  end
  check("director/shot: anticipation, tracking, slow motion capped, ends by itself, never moves the ball",
    states.SHOT_ANTICIPATION and states.BALL_TRACKING and minScale >= Pacing.powerSlowmo - 1e-6 and minScale < 1
    and slowT <= Pacing.powerSlowmoMax + 1 / 30 and d.state == "NORMAL_PLAY" and untouched)

  -- goal: camera holds on the ball in the net for Pacing.goalNetHold before the celebration camera
  m = Match.new(Teams[1], Teams[2], { humans = 0, half = 600 })
  m.phase = "play"
  d = D.new(m)
  m.phase, m.goalSequence = "goal", (m.goalSequence or 0) + 1
  m.ball.x, m.ball.y, m.ball.z = Match.W + 6, Match.H / 2, 8
  D.update(d, m, 1 / 60)
  local holding = true
  for _ = 1, math.floor(Pacing.goalNetHold * 60) - 3 do
    D.update(d, m, 1 / 60)
    local fx = D.camera(d, m)
    if d.state ~= "GOAL_PRESENTATION" or not fx or fx < Match.W - 60 then holding = false end
  end
  for _ = 1, 10 do D.update(d, m, 1 / 60) end
  check("director/goal: holds on the net for ~1 s, then hands over to the celebration camera",
    Pacing.goalNetHold >= 1 and holding and d.state == "NORMAL_PLAY" and D.camera(d, m) == nil)

  -- AI headers need a reason: shot in range / clearance in own half / header pass; team-mate lobs are controlled
  m = Match.new(Teams[1], Teams[2], { humans = 0, half = 600 })
  m.phase = "play"
  local atk = m:atkDir(1)
  local mid, fwd, def = m:get(1, 7), m:get(1, 10), m:get(1, 3)
  local opp = m:get(2, 7)
  mid.role, fwd.role, def.role = "MID", "FWD", "DEF"
  local function at(p, x, y) p.x, p.y = x, y end
  at(mid, Match.W / 2, 200); m.ball.lastTouch = m:get(1, 5)
  local own = m:aiHeaderChoice(mid)
  at(fwd, m:oppGoalX(1) - atk * 90, Match.H / 2)
  local shot = m:aiHeaderChoice(fwd)
  m.ball.lastTouch = opp
  at(def, m:ownGoalX(1) + atk * 150, 120)
  local clr = m:aiHeaderChoice(def)
  at(mid, Match.W / 2 + atk * 120, 200)
  local mate = m:get(1, 9); at(mate, mid.x + atk * 110, 240)
  local pass, tgt = m:aiHeaderChoice(mid)
  -- clearance near the top touchline is aimed back towards the middle, never into touch
  def.dirx, def.diry, def.state = atk, 0, "idle"
  m.ball.owner, m.ball.x, m.ball.y, m.ball.z, m.ball.vx, m.ball.vy = nil, def.x + atk * 6, def.y, 20, 0, 0
  local headed = m:performHeader(def, "clear", nil, true)
  local st = def.aerialStrike
  check("ai/headers: team-mate lob is controlled, shot in range, clear in own half, header pass elsewhere, clears inward",
    own == nil and shot == "ai" and clr == "clear" and pass == "pass" and tgt ~= nil and tgt.team == 1
    and headed and st and st.dy > 0)
end
