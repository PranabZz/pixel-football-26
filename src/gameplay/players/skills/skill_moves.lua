-- skill_moves.lua — the six dribbling skill moves (pure Lua, no love.*).
-- A move is a short player state ("skill"): it steers the carrier's VELOCITY and the owned ball's
-- ANCHOR (match:updateBall eases the ball toward it, so the ball follows the foot and never jumps).
-- Possession is real: a failed touch or a knock-on releases the ball into normal ball physics.
-- Input never calls this directly: match.lua receives input.skillDir from any device and calls
-- Skills.resolve + Skills.start, so keyboard, touch and gamepad share one execution path.
local Attr = require("src.gameplay.players.attributes.attributes")

local Sk = {}
local rand, sqrt, cos, sin, atan2, pi = math.random, math.sqrt, math.cos, math.sin, math.atan2 or math.atan, math.pi

-- dur = seconds for an average player (divided by Attr.skillMove(p).pace).
-- deceiveAt / failAt = point (0..1) where defenders get fooled / a bad touch escapes.
Sk.MOVES = {
  step_over  = { label = "STEP OVER",  anim = "skill_stepover", dur = 0.44, deceiveAt = 0.55, failAt = 0.55 },
  body_feint = { label = "BODY FEINT", anim = "skill_feint",    dur = 0.38, deceiveAt = 0.45, failAt = 0.45 },
  ball_roll  = { label = "BALL ROLL",  anim = "skill_roll",     dur = 0.50, deceiveAt = 0.60, failAt = 0.50 },
  drag_back  = { label = "DRAG BACK",  anim = "skill_dragback", dur = 0.46, deceiveAt = 0.50, failAt = 0.40 },
  quick_turn = { label = "QUICK TURN", anim = "skill_turn",     dur = 0.34, deceiveAt = 0.50, failAt = 0.50 },
  knock_on   = { label = "KNOCK-ON",   anim = "skill_knock",    dur = 0.30, releaseAt = 0.25 },
}
Sk.ORDER = { "step_over", "body_feint", "ball_roll", "drag_back", "quick_turn", "knock_on" }
-- 8 zones counted anticlockwise from the carrier's facing direction (left = his left).
Sk.ZONES = { "FORWARD", "FWD-LEFT", "LEFT", "BACK-LEFT", "BACK", "BACK-RIGHT", "RIGHT", "FWD-RIGHT" }
local ZONE_MOVE = {
  { "step_over", 0 }, { "body_feint", 1 }, { "ball_roll", 1 }, { "quick_turn", 1 },
  { "drag_back", 0 }, { "quick_turn", -1 }, { "ball_roll", -1 }, { "body_feint", -1 },
}
Sk.DIR_THRESHOLD = 0.35 -- stick/keys below this = neutral = sprint knock-on

local norm = require("src.physics.vectors.vector2d").normalize

-- Screen direction (dx, dy) relative to a facing (fx, fy) -> zone 1..8 (nil = neutral).
function Sk.zone(dx, dy, fx, fy, threshold)
  local _, _, mag = norm(dx, dy)
  if mag < (threshold or Sk.DIR_THRESHOLD) then return nil end
  local fwdC = dx * fx + dy * fy
  local leftC = dx * fy - dy * fx            -- left of facing; screen y grows down
  local a = atan2(leftC, fwdC)
  return math.floor((a + pi / 8) / (pi / 4)) % 8 + 1
end

-- Input direction -> { id, side, zone }. Same table for every device.
function Sk.resolve(dx, dy, fx, fy, threshold)
  local z = Sk.zone(dx, dy, fx, fy, threshold)
  if not z then return { id = "knock_on", side = 0 } end
  local m = ZONE_MOVE[z]
  return { id = m[1], side = m[2], zone = z }
end

-- Arcade selection: the direction sets the odds, the situation removes what can't be done.
-- Weights per zone group; side = +1 left / -1 right of the carrier, 0 = decided at start.
local POOLS = {
  forward = { { "step_over", 3, 0 }, { "body_feint", 2, 0 }, { "knock_on", 2, 0 }, { "ball_roll", 1, 0 } },
  diag    = { { "body_feint", 3, 1 }, { "step_over", 2, 1 }, { "ball_roll", 1, 1 } },
  side    = { { "ball_roll", 3, 1 }, { "body_feint", 1, 1 }, { "step_over", 1, 1 } },
  backdiag = { { "quick_turn", 3, 1 }, { "drag_back", 2, 0 } },
  back    = { { "drag_back", 3, 0 }, { "quick_turn", 2, 0 } },
  neutral = { { "step_over", 2, 0 }, { "knock_on", 2, 0 }, { "body_feint", 1, 0 }, { "ball_roll", 1, 0 }, { "drag_back", 1, 0 } },
}
local ZONE_POOL = { "forward", "diag", "side", "backdiag", "back", "backdiag", "side", "diag" }
local ZONE_SIDE = { 0, 1, 1, 1, 0, -1, -1, -1 }
Sk.ADVANCED = { body_feint = true, quick_turn = true } -- need skill >= 0.5; the rest are for everyone
Sk.ADVANCED_SKILL = 0.5

local function clearAhead(match, p, fx, fy)
  local W, H = match.W, match.H
  local ax, ay = p.x + fx * 90, p.y + fy * 90
  if ax < 10 or ax > W - 10 or ay < 10 or ay > H - 10 then return false end
  for _, q in ipairs(match.players) do
    if q.team ~= p.team and not q.dismissed then
      local dx, dy = q.x - p.x, q.y - p.y
      local along = dx * fx + dy * fy
      if along > 0 and along < 80 and math.abs(dx * fy - dy * fx) < along * 0.55 + 10 then return false end
    end
  end
  return true
end

-- Returns { id, side, zone, pool = "name:w ..." } or nil + reason when nothing fits.
function Sk.choose(match, p, dx, dy, rnd)
  rnd = rnd or rand
  local fx, fy = norm(p.dirx or 0, p.diry or 0)
  if fx == 0 and fy == 0 then fx, fy = match:atkDir(p.team), 0 end
  local z = Sk.zone(dx, dy, fx, fy, 0.05)
  local pool = POOLS[z and ZONE_POOL[z] or "neutral"]
  local zside = z and ZONE_SIDE[z] or 0
  local skill = Attr.skillMove(p).skill
  local lx, ly = fy, -fx
  local list, total, desc = {}, 0, {}
  for _, c in ipairs(pool) do
    local id, w, side = c[1], c[2], (c[3] ~= 0) and zside or 0
    local why
    if Sk.ADVANCED[id] and skill < Sk.ADVANCED_SKILL then why = "skill" end
    if id == "knock_on" and not clearAhead(match, p, fx, fy) then why = "no space" end
    if id == "ball_roll" and side ~= 0 then   -- don't roll it over the touchline
      local ry = p.y + ly * side * 40
      local rx = p.x + lx * side * 40
      if ry < 12 or ry > match.H - 12 or rx < 12 or rx > match.W - 12 then why = "line" end
    end
    if not why then
      if id == p.lastSkill then w = w * 0.25 end            -- avoid the same move twice running
      w = w * (0.75 + 0.5 * skill)                          -- better dribblers: fuller, steadier spread
      list[#list + 1] = { id, w, side }
      total = total + w
    end
    desc[#desc + 1] = why and (id .. "(" .. why .. ")") or id
  end
  if total <= 0 then return nil, "no move fits here" end
  local r = rnd() * total
  for _, c in ipairs(list) do
    r = r - c[2]
    if r <= 0 then return { id = c[1], side = c[3], zone = z, pool = table.concat(desc, " ") } end
  end
  local c = list[#list]
  return { id = c[1], side = c[3], zone = z, pool = table.concat(desc, " ") }
end

-- Why a move may not start right now (nil = allowed).
function Sk.blocked(match, p)
  local b = match.ball
  if match.phase ~= "play" then return "not in open play" end
  if b.owner ~= p then return "no possession" end
  if p.skill then return "move already running" end
  if (p.skillCool or 0) > 0 then return "recovering" end
  if p.state ~= "run" and p.state ~= "idle" then return "busy (" .. tostring(p.state) .. ")" end
  if p.keeperHands then return "ball in keeper's hands" end
  if (b.z or 0) > 2 then return "ball in the air" end
  if (p.gain or 0) < 0.12 then return "ball not settled" end
  if p.pendingShot or (p.charge or 0) > 0 or (p.passCharge or 0) > 0 or (p.throughCharge or 0) > 0 then
    return "charging a kick"
  end
end

local function nearestOpp(match, p, maxD)
  local best, bd
  for _, q in ipairs(match.players) do
    if q.team ~= p.team and not q.dismissed then
      local d = sqrt((q.x - p.x) ^ 2 + (q.y - p.y) ^ 2)
      if d < maxD and (not bd or d < bd) then best, bd = q, d end
    end
  end
  return best, bd
end

-- Recent attempts for the Dev input visualiser / combo system (newest last, max 12).
function Sk.log(match, e)
  match.skillLog = match.skillLog or {}
  e.clock = match.clock
  local L = match.skillLog
  L[#L + 1] = e
  if #L > 12 then table.remove(L, 1) end
  if match.audioEvents and e.kind == "start" then match:queueAudio("dribble", 0.5, match.ball) end
end

function Sk.start(match, p, id, side, device, zone, pool)
  local def = Sk.MOVES[id]
  local why = (not def and "unknown move") or Sk.blocked(match, p)
  if why then
    Sk.log(match, { kind = "rejected", id = id, reason = why, device = device, zone = zone, player = p })
    return false, why
  end
  local fx, fy = norm(p.dirx or 0, p.diry or 0)
  if fx == 0 and fy == 0 then fx, fy = match:atkDir(p.team), 0 end
  local lx, ly = fy, -fx
  local opp, od = nearestOpp(match, p, 80)
  if side == 0 and id ~= "drag_back" and id ~= "knock_on" then
    -- step over: break away from the nearest opponent's side
    local lat = opp and ((opp.x - p.x) * lx + (opp.y - p.y) * ly) or (rand() - 0.5)
    side = (lat > 0) and -1 or 1
  end
  local prof = Attr.skillMove(p)
  local okChance = prof.success - ((od and od < 20) and 0.08 or 0)
  p.skill = {
    id = id, def = def, t = 0, dur = def.dur / prof.pace, fx = fx, fy = fy, lx = lx, ly = ly,
    side = side or 0, clean = rand() < okChance, prof = prof, device = device,
  }
  p.state, p.t = "skill", 0
  p.pendingShot, p.queuedShot, p.lastSkill = nil, nil, id
  Sk.log(match, { kind = "start", id = id, side = side, device = device, zone = zone, pool = pool, player = p })
  return true
end

-- Target velocity (as a fraction of top speed), ball anchor and facing at progress u (local frame).
local function shape(s, u)
  local f1, f2, l1, l2, sd = s.fx, s.fy, s.lx, s.ly, s.side
  local id = s.id
  if id == "step_over" then
    if u < 0.6 then return f1 * 0.45, f2 * 0.45, f1 * 8, f2 * 8, f1, f2 end
    local a = sd * 0.62
    local gx, gy = f1 * cos(a) + l1 * sin(a), f2 * cos(a) + l2 * sin(a)
    return gx * 1.05, gy * 1.05, gx * 8, gy * 8, gx, gy
  elseif id == "body_feint" then
    if u < 0.45 then
      return f1 * 0.25 - l1 * sd * 0.5, f2 * 0.25 - l2 * sd * 0.5, f1 * 7, f2 * 7, f1, f2
    end
    local gx, gy = norm(f1 * 0.75 + l1 * sd * 0.66, f2 * 0.75 + l2 * sd * 0.66)
    return gx * 1.08, gy * 1.08, gx * 8, gy * 8, gx, gy
  elseif id == "ball_roll" then
    return l1 * sd * 0.55 + f1 * 0.1, l2 * sd * 0.55 + f2 * 0.1,
      f1 * 4 + l1 * sd * 7, f2 * 4 + l2 * sd * 7, f1, f2
  elseif id == "drag_back" then
    if u < 0.5 then
      local k = 8 - 28 * u                     -- sole pulls the ball from +8 to -6
      return f1 * 0.3 * (1 - 2 * u), f2 * 0.3 * (1 - 2 * u), f1 * k, f2 * k, f1, f2
    end
    local m = 0.7 * (u - 0.5) * 2
    return -f1 * m, -f2 * m, -f1 * 8, -f2 * 8, -f1, -f2
  elseif id == "quick_turn" then
    local gx, gy = norm(-f1 + l1 * sd, -f2 + l2 * sd)
    local w = math.min(1, u * 2.2)
    local hx, hy = norm(f1 + (gx - f1) * w, f2 + (gy - f2) * w)
    if hx == 0 and hy == 0 then hx, hy = l1 * sd, l2 * sd end
    local m = 0.35 + 0.6 * u
    return hx * m, hy * m, hx * 7, hy * 7, hx, hy
  else -- knock_on
    return f1 * 1.15, f2 * 1.15, f1 * 10, f2 * 10, f1, f2
  end
end

-- Ball anchor for match:updateBall (world coords) while the carrier performs a move.
function Sk.anchor(p)
  local s = p.skill
  local _, _, ax, ay = shape(s, s.t / s.dur)
  return p.x + ax, p.y + ay
end

-- Defender reading: chance a nearby defender is wrong-footed by a clean move.
function Sk.fooledChance(prof, read)
  return math.max(0.08, math.min(0.9, 0.15 + prof.deceive * 0.9 - read * 0.6))
end

local function deceive(match, p, s)
  for _, q in ipairs(match.players) do
    if q.team ~= p.team and not q.dismissed and q.role ~= "GK" then
      local dx, dy = q.x - p.x, q.y - p.y
      if dx * dx + dy * dy < 48 * 48 and dx * s.fx + dy * s.fy > -8 then
        local read = Attr.readSkill(q)
        if rand() < Sk.fooledChance(s.prof, read) then
          q.beatenT = 0.3 + 0.6 * s.prof.deceive * (1.1 - read)
          s.fooled = (s.fooled or 0) + 1
          Sk.log(match, { kind = "beat", id = s.id, player = p, victim = q })
        end
      end
    end
  end
end

local function release(match, p, vx, vy)
  local b = match.ball
  b.owner, b.lastTouch, b.passTarget = nil, p, nil
  b.vx, b.vy, b.vz, b.spin = vx, vy, 0, 0
  p.gain = 0
end

-- Advance the move. Returns true while it is still running.
function Sk.update(match, p, dt)
  local s = p.skill
  if not s then return false end
  local b = match.ball
  s.t = s.t + dt
  p.t = s.t
  local u = math.min(1, s.t / s.dur)
  local def = s.def
  local owns = b.owner == p
  local vx, vy, _, _, hx, hy = shape(s, u)
  local sp = p.spd or 160
  if s.failed then vx, vy = vx * 0.5, vy * 0.5 end
  local k = math.min(1, dt * 14)
  p.vx, p.vy = p.vx + (vx * sp - p.vx) * k, p.vy + (vy * sp - p.vy) * k
  if hx ~= 0 or hy ~= 0 then p.dirx, p.diry = hx, hy end

  if s.id == "knock_on" then
    if owns and u >= def.releaseAt and not s.released then
      s.released = true
      release(match, p, s.fx * (sp * 1.75 + 50), s.fy * (sp * 1.75 + 50))
      p.noPickup = 0.2 / s.prof.pace
    end
  elseif owns and not s.clean and not s.failed and u >= def.failAt then
    -- heavy touch: the ball escapes into real physics, half sideways
    s.failed = true
    local wob = (rand() - 0.5) * 1.6
    local dx, dy = norm(hx + s.lx * wob, hy + s.ly * wob)
    local spd = 85 + 60 * rand()
    release(match, p, dx * spd, dy * spd)
    p.noPickup = 0.3
    Sk.log(match, { kind = "fail", id = s.id, player = p })
  elseif owns and s.clean and not s.deceived and u >= def.deceiveAt then
    s.deceived = true
    deceive(match, p, s)
  end

  -- lost the ball to a tackle mid-move (not our own release) -> stop at once
  local lost = not owns and not s.released and not s.failed
  if u >= 1 or lost then
    local ok = not lost and not s.failed and (s.released or b.owner == p)
    Sk.log(match, { kind = "done", id = s.id, ok = ok, fooled = s.fooled or 0, player = p })
    p.skill = nil
    p.state, p.t = "run", 0
    p.skillCool = s.failed and 0.45 or 0.15
    return false
  end
  return true
end

-- Steal-rate multiplier for a defender next to a carrier doing a move (used by updateBall).
function Sk.stealMul(carrier, q)
  if (q.beatenT or 0) > 0 then return 0 end
  local s = carrier.skill
  if s and s.clean then return 0.35 + 0.5 * Attr.readSkill(q) end
  return 1
end

return Sk
