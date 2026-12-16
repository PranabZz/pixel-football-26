-- Broadcast camera director: decides WHAT the camera looks at for event presentation. Pure Lua, no love.*.
-- It only reads the match; it never changes ball, players or outcome. main.lua asks it each frame:
--   D.update(d, match, dt)  -> live time scale (1, or < 1 while a power shot flies at goal)
--   D.camera(d, match)      -> fx, fy, zoom, lerp   (nil = use the normal live camera)
-- Priority (high -> low), enforced in main.lua: power-up cinematic > red-card moment > replay
--   > director states below > normal play camera.
-- States owned here: NORMAL_PLAY, FOUL_REACTION, REFEREE_PRESENTATION, SHOT_ANTICIPATION, BALL_TRACKING,
--   GOALKEEPER_ACTION, SHOT_OUTCOME, GOAL_PRESENTATION. Each has a hard max time, so none can stick.
local Pacing = require("src.gameplay.match.pacing")

local D = {}

function D.new(match)
  return { state = "NORMAL_PLAY", t = 0, shotSeq = match and match.lastShotSeq or 0, shot = nil, slowT = 0,
    goalSeq = match and match.goalSequence or 0 }
end

local function speed(b) return math.sqrt((b.vx or 0) ^ 2 + (b.vy or 0) ^ 2) end

local function set(d, state) if d.state ~= state then d.state, d.t = state, 0 end end

local function endShot(d) d.shot = nil; set(d, "NORMAL_PLAY") end

function D.update(d, match, dt)
  d.t = d.t + dt
  local b, ph = match.ball, match.phase
  local oop = match.outOfPlay

  -- every goal (power shot or not): hold on the ball in the net, then hand over to the celebration camera
  local gs = match.goalSequence or 0
  if gs ~= d.goalSeq then
    d.goalSeq = gs
    if ph == "goal" then d.goalX = (b.x > (match.W or 1120) / 2) and (match.W or 1120) or 0; set(d, "GOAL_PRESENTATION") end
  end
  if d.state == "GOAL_PRESENTATION" then
    if d.t >= Pacing.goalNetHold or ph ~= "goal" then endShot(d) end
    return 1
  end

  -- fouls: framing follows the match's own dead-ball window
  if ph == "out_of_play" and oop and oop.cause == "foul" then
    d.shot = nil
    local refAt = (oop.minDuration or 2) - Pacing.foulReferee[math.max(1, math.min(3, oop.severity or 1))]
    set(d, (oop.timer or 0) >= refAt and "REFEREE_PRESENTATION" or "FOUL_REACTION")
    return 1
  elseif d.state == "FOUL_REACTION" or d.state == "REFEREE_PRESENTATION" then
    set(d, "NORMAL_PLAY")
  end

  -- new shot (human or AI): start the anticipation beat on the kicker
  local seq = match.lastShotSeq or 0
  if seq ~= d.shotSeq then
    d.shotSeq = seq
    if ph == "play" and match.lastShotBy then
      d.shot = { kicker = match.lastShotBy, team = match.lastShotBy.team, goalX = match:oppGoalX(match.lastShotBy.team) }
      d.slowT = 0
      set(d, "SHOT_ANTICIPATION")
    end
  end
  local s = d.shot
  if not s then return 1 end

  if ph ~= "play" and ph ~= "out_of_play" then
    endShot(d); return 1
  end

  if d.state == "SHOT_ANTICIPATION" then
    if (b.owner == nil and speed(b) > 120) or d.t >= Pacing.shotAnticipation + 0.35 then set(d, "BALL_TRACKING") end
  elseif d.state == "BALL_TRACKING" then
    local gk = b.owner and b.owner.role == "GK" and b.owner.team ~= s.team
    local deflected = not b.owner and b.lastTouch and b.lastTouch.role == "GK" and b.lastTouch.team ~= s.team
    if gk or deflected then s.keeper = b.owner or b.lastTouch; set(d, "GOALKEEPER_ACTION")
    elseif ph == "out_of_play" then set(d, "SHOT_OUTCOME")
    elseif b.owner or speed(b) < 50 or d.t >= Pacing.shotTrackMax then endShot(d) end
  elseif d.state == "GOALKEEPER_ACTION" then
    if d.t >= Pacing.saveHold then endShot(d) end
  elseif d.state == "SHOT_OUTCOME" then
    if d.t >= Pacing.missHold or ph ~= "out_of_play" then endShot(d) end
  end

  -- live slow motion only for a power shot actually flying towards goal, capped in real time
  if d.state == "BALL_TRACKING" and b.powerShot and not b.owner and ph == "play"
    and (b.vx or 0) * (s.goalX - b.x) > 0 and d.slowT < Pacing.powerSlowmoMax then
    d.slowT = d.slowT + dt
    local edge = math.min(1, d.slowT / 0.12, (Pacing.powerSlowmoMax - d.slowT) / 0.12)
    return 1 - (1 - Pacing.powerSlowmo) * math.max(0, edge)
  end
  return 1
end

-- Camera target in world coords. Render draws the ball at y - z, so track the projected ball.
function D.camera(d, match)
  local b, st, s = match.ball, d.state, d.shot
  if st == "FOUL_REACTION" or st == "REFEREE_PRESENTATION" then
    local oop = match.outOfPlay
    local v, o = oop and oop.victim, oop and oop.actor
    if not v then return nil end
    local ox, oy = (o and not o.dismissed) and o.x or v.x, (o and not o.dismissed) and o.y or v.y
    if st == "FOUL_REACTION" then return v.x * 0.65 + ox * 0.35, v.y * 0.65 + oy * 0.35 - 6, 1.14, 4 end
    return v.x * 0.5 + ox * 0.5, v.y * 0.5 + oy * 0.5, 1.06, 3   -- wider: spot, offender and card
  elseif st == "SHOT_ANTICIPATION" and s then
    local k = s.kicker
    return k.x * 0.7 + b.x * 0.3, k.y * 0.7 + (b.y - (b.z or 0)) * 0.3, 1.12, 8
  elseif st == "BALL_TRACKING" and s then
    local la = Pacing.shotLookAhead
    local fx, fy = b.x + (b.vx or 0) * la, b.y - (b.z or 0) + (b.vy or 0) * la
    -- lean towards the goal so keeper and goal mouth stay in shot
    fx, fy = fx * 0.78 + s.goalX * 0.22, fy * 0.85 + (match.H / 2) * 0.15
    return fx, fy, 1.04, 7
  elseif st == "GOALKEEPER_ACTION" and s and s.keeper then
    return s.keeper.x * 0.6 + b.x * 0.4, s.keeper.y * 0.6 + (b.y - (b.z or 0)) * 0.4, 1.10, 5
  elseif st == "SHOT_OUTCOME" then
    return b.x, b.y - (b.z or 0), 1.04, 4
  elseif st == "GOAL_PRESENTATION" then
    return b.x * 0.7 + (d.goalX or b.x) * 0.3, b.y - (b.z or 0), 1.14, 6
  end
  return nil
end

return D
