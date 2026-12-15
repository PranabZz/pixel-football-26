-- Training evaluator: watches the REAL match each frame and turns state changes into action events.
-- Nothing here moves the ball or players; lessons, skill games and drills only read these events.
-- Pure Lua (no love.*). Team 1 is the human side; in training it always attacks right (goal at x = W).
local Match = require("src.gameplay.match.match")

local E = {}
local W, H = Match.W, Match.H

local function teamOf(p) return p and p.team end

-- s = evaluator state. Call E.reset whenever a drill re-positions players (keeps deltas honest).
function E.new(match)
  local s = { move = {} }
  E.reset(s, match)
  return s
end

function E.reset(s, match)
  local st1, st2 = match.stats[1], match.stats[2]
  s.score = { match.score[1], match.score[2] }
  s.shots = { st1.shots, st2.shots }
  s.saves = { st1.saves, st2.saves }
  s.fouls = { st1.fouls, st2.fouls }
  s.shotSeq = match.lastShotSeq or 0
  s.owner = match.ball.owner
  s.lastOwner = match.ball.owner
  s.release = nil              -- { by, kind, t, x, y } of the last kick that left a player
  s.bx, s.by = match.ball.x, match.ball.y
  s.spStage = match.setpiece and match.setpiece.stage
  s.soState = match.shootout and match.shootout.state
  s.move = { dirs = {}, sprintT = 0, turns = 0, lastDx = 0, lastDy = 0, dist = 0 }
  s.t = 0
end

-- Classify a ball release by the player who just lost possession.
local function releaseKind(match, b, by, shot)
  if shot then return "shot" end
  if b.throughPower then return "through" end
  local gx = match:oppGoalX(by.team)
  if (b.vz or 0) > 40 and math.abs(gx - by.x) < 300 and math.abs(by.y - H / 2) > 120 then return "cross" end
  if (b.vz or 0) > 60 then return "lob" end
  return "pass"
end

local function shotMode(match, p, seqChanged)
  if p and (p.state == "header" or p.state == "bicycle") then return p.state end
  if seqChanged then return match.lastShotMode or "normal" end
  return "volley"
end

-- Returns the list of events produced this frame. input = the input table fed to match:update.
function E.step(s, match, input, dt)
  local ev = {}
  local b = match.ball
  s.t = s.t + dt
  local function emit(e) ev[#ev + 1] = e end

  -- shots (stats delta = every shot path: normal/low/curve/chip/volley/header/bicycle/power-ups)
  local seq = match.lastShotSeq or 0
  local seqChanged = seq ~= s.shotSeq
  for team = 1, 2 do
    local n = match.stats[team].shots
    if n > s.shots[team] then
      local by = (seqChanged and match.lastShotBy and match.lastShotBy.team == team and match.lastShotBy)
        or (b.lastTouch and b.lastTouch.team == team and b.lastTouch) or s.owner
      emit({ type = "shot", team = team, by = by, mode = shotMode(match, by, seqChanged),
             x = by and by.x or b.x, y = by and by.y or b.y })
      s.release = { by = by, kind = "shot", t = s.t, x = b.x, y = b.y }
    end
    s.shots[team] = n
  end
  s.shotSeq = seq

  -- possession changes
  local o, prev = b.owner, s.owner
  if prev and o ~= prev then
    if not o then
      -- shots are counted at kick start (ball still at the feet), so the later release belongs to that shot
      local shotRel = s.release and s.release.kind == "shot" and s.release.by == prev and (s.t - s.release.t) < 0.8
      if not shotRel then
        local k = releaseKind(match, b, prev, false)
        s.release = { by = prev, kind = k, t = s.t, x = prev.x, y = prev.y, speed = math.sqrt(b.vx * b.vx + b.vy * b.vy) }
        emit({ type = "release", team = prev.team, by = prev, kind = k, speed = s.release.speed })
      end
    end
  end
  if o and o ~= prev then
    local from = s.lastOwner
    local rel = s.release
    if from and teamOf(from) == o.team and from ~= o and rel and rel.by == from and rel.kind ~= "shot" then
      emit({ type = "received", team = o.team, by = o, from = from, kind = rel.kind,
             dist = math.sqrt((o.x - rel.x) ^ 2 + (o.y - rel.y) ^ 2) })
    elseif from and teamOf(from) ~= o.team then
      local how = (from.state == "stun") and "tackle" or ((rel and rel.by == from and rel.kind ~= "shot") and "interception" or "loose")
      if o.role == "GK" then how = (rel and rel.kind == "shot") and "save" or "keeper" end
      emit({ type = "won", team = o.team, by = o, from = from, how = how })
    end
    s.lastOwner = o
  end
  s.owner = o

  -- goals, saves, fouls
  for team = 1, 2 do
    if match.score[team] > s.score[team] then emit({ type = "goal", team = team, by = b.lastTouch }) end
    if match.stats[team].saves > s.saves[team] then emit({ type = "save", team = team }) end
    if match.stats[team].fouls > s.fouls[team] then emit({ type = "foul", team = team }) end
    s.score[team], s.saves[team], s.fouls[team] = match.score[team], match.stats[team].saves, match.stats[team].fouls
  end

  -- ball crossing either goal line (y, z = where; inGoal = between posts and under the bar)
  if (s.bx < W and b.x >= W) or (s.bx > 0 and b.x <= 0) then
    local side = (b.x >= W) and 1 or -1
    emit({ type = "goal_line", side = side, y = b.y, z = b.z or 0,
           inGoal = math.abs(b.y - H / 2) < Match.GOAL_HALF and (b.z or 0) < Match.GOAL_H })
  end
  s.bx, s.by = b.x, b.y

  -- set piece stage changes / kick taken
  local sp = match.setpiece
  local stage = sp and sp.stage
  if stage ~= s.spStage then
    if stage then emit({ type = "sp_stage", stage = stage }) end
    s.spStage = stage
  end
  if match.phase ~= "setpiece" and s.wasSetpiece then
    local taker = b.lastTouch
    emit({ type = "sp_kick", kind = s.spKind, placeX = s.spPlaceX or 0, placeY = s.spPlaceY or 0, by = taker })
    if taker then
      s.release = { by = taker, kind = s.spKind or "setpiece", t = s.t, x = b.x, y = b.y }
      s.lastOwner = taker
    end
  end
  s.wasSetpiece = match.phase == "setpiece"
  if sp then s.spKind, s.spPlaceX, s.spPlaceY = sp.kind, sp.placeX, sp.placeY end

  -- penalty shootout kick results (used for penalty practice)
  local so = match.shootout
  local soState = so and so.state
  if soState == "result" and s.soState ~= "result" then
    emit({ type = "penalty", turn = so.turn, outcome = so.lastOutcome })
  end
  s.soState = soState

  -- movement of the controlled player (directions, sprint time, sharp turns)
  local c = match.ctrl
  local mv = s.move
  local mx, my = (input and input.mx) or 0, (input and input.my) or 0
  if c and (mx ~= 0 or my ~= 0) then
    if mx > 0.5 then mv.dirs.right = true elseif mx < -0.5 then mv.dirs.left = true end
    if my > 0.5 then mv.dirs.down = true elseif my < -0.5 then mv.dirs.up = true end
    local l = math.sqrt(mx * mx + my * my)
    local ux, uy = mx / l, my / l
    if (mv.lastDx ~= 0 or mv.lastDy ~= 0) and ux * mv.lastDx + uy * mv.lastDy < -0.2 then mv.turns = mv.turns + 1 end
    mv.lastDx, mv.lastDy = ux, uy
    if input.sprint then mv.sprintT = mv.sprintT + dt end
  end
  if c then mv.dist = mv.dist + math.sqrt((c.vx or 0) ^ 2 + (c.vy or 0) ^ 2) * dt end
  return ev
end

-- Follow one team-1 shot to its result. Call every frame after a "shot" event set st.shot = { t = 0 }.
-- Returns "goal" | "saved" | "miss" (or nil while the ball is still travelling); st.shot.y/z = where it crossed.
function E.trackShot(st, ev, match, dt)
  local sh = st.shot
  if not sh then return nil end
  sh.t = sh.t + dt
  for _, e in ipairs(ev) do
    if e.type == "goal_line" and e.side == 1 then sh.y, sh.z, sh.inGoal = e.y, e.z, e.inGoal end
    if e.type == "goal" and e.team == 1 then
      sh.y, sh.z = sh.y or match.ball.y, sh.z or match.ball.z
      return "goal"
    end
    if e.type == "save" and e.team == 2 then return "saved" end
    if e.type == "won" and e.team == 2 and e.by.role == "GK" then return "saved" end
  end
  if sh.y and not sh.inGoal then return "miss" end
  if match.phase == "out_of_play" or match.phase == "setpiece" then return "miss" end
  if sh.t > 3.5 then return "miss" end
  return nil
end

function E.dirCount(s)
  local n = 0
  for _ in pairs(s.move.dirs) do n = n + 1 end
  return n
end

return E
