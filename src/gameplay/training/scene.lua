-- Training scene helpers: place real match players for a drill, choose the opposition level, set props.
-- Only positions/possession are set here; everything after that is the normal match simulation.
-- Pure Lua (no love.*). Team 1 = human, attacking right (goal at x = W).
local Match = require("src.gameplay.match.match")

local S = {}
local W, H = Match.W, Match.H
S.W, S.H = W, H

-- Opposition levels for practice drills and skill games (all use the real AI; only numbers/difficulty change).
S.LEVELS = {
  { id = "none",    name = "NO DEFENDERS" },
  { id = "gk",      name = "KEEPER ONLY" },
  { id = "passive", name = "PASSIVE" },        -- shadow and block, never tackle (difficulty training_passive)
  { id = "active",  name = "ACTIVE" },         -- normal AI defending
  { id = "full",    name = "FULL PRESSURE" },  -- extra pressers, pro-level AI
}
function S.levelIndex(id)
  for i, l in ipairs(S.LEVELS) do if l.id == id then return i end end
  return 4
end

local function key(p) return p.team .. ":" .. p.slot end

-- Park everyone not in `keep` along the far touchline (out of play: no pickups, no AI movement).
function S.park(match, keep)
  local bx = { 90, 180 }
  for _, p in ipairs(match.players) do
    p.vx, p.vy, p.stunT, p.t = 0, 0, 0, 0
    p.charge, p.passCharge, p.throughCharge = 0, 0, 0
    p.pendingShot, p.queuedShot, p.aerialIntent, p.runTarget = nil, nil, nil, nil
    p.trainingRun, p.trainingAnchor = nil, nil
    p.slideCool = 0
    if p.state == "frozen" or p.state == "stun" or p.state == "kick" or p.state == "dive" then p.state = "idle" end
    if keep[key(p)] then
      p.trainingParked, p.dismissed, p.noPickup, p.state = false, false, 0, "idle"
    else
      -- parked = off the pitch: `dismissed` makes AI passing, switching and updates skip them
      p.trainingParked, p.dismissed, p.noPickup, p.state = true, true, 999, "idle"
      p.x, p.y = bx[p.team], 24 + p.slot * 4
      bx[p.team] = bx[p.team] + 26
    end
  end
end

-- Everyone back on the pitch (set pieces use the full teams with their real positioning).
function S.unparkAll(match)
  for _, p in ipairs(match.players) do p.trainingParked, p.dismissed, p.noPickup = false, false, 0 end
end

function S.giveBall(match, p)
  local b = match.ball
  b.owner, b.lastTouch = p, p
  b.x, b.y, b.z = p.x + (p.dirx or 1) * 8, p.y + (p.diry or 0) * 6, 0
  b.vx, b.vy, b.vz, b.spin = 0, 0, 0, 0
  b.throughPower, b.passTarget, b.passTargetX, b.passTargetY, b.passFrom = nil, nil, nil, nil, nil
  b.spinnerCurve, b.restartKind, b.releaseBy = nil, nil, nil
  p.gain = 0.6
  if p.team == 1 then match.ctrl = p end
end

local function put(p, x, y, dx, dy)
  p.x, p.y = x, y
  p.dirx, p.diry = dx or ((p.team == 1) and 1 or -1), dy or 0
end

-- Reset match flow so a drill starts from clean open play (no set piece, no goal celebration, clock frozen).
function S.resetFlow(match)
  match.phase, match.phaseT = "play", 0
  match.setpiece, match.outOfPlay, match.outOfPlayState = nil, nil, "BALL_IN_PLAY"
  match.shootout = nil
  match.banner, match.bannerT = nil, 0
  match.trainingTarget, match.trainingProps = nil, {}
  match.trainingCones = {}
  match.gkRush = false
  match.freezeRemaining = 0
end

-- spec = {
--   ctrl = { slot, x, y },              team-1 controlled player
--   mates = { { slot, x, y, run = {x,y} } },  team-1 AI teammates: hold x,y in possession; run = make that run now
--   opps = { { slot, x, y } },          team-2 outfield players
--   gk1 = bool | {x,y}, gk2 = bool | {x,y},
--   ball = "ctrl" | "none" | { team, slot } ,
--   difficulty = Match.DIFFICULTIES key for team 2,
--   cones = { {x,y} }, props = { ... } (see render.lua drawTrainingProps)
-- }
function S.setup(match, spec)
  S.resetFlow(match)
  local keep = {}
  local function mark(team, slot) keep[team .. ":" .. slot] = true end
  if spec.ctrl then mark(1, spec.ctrl.slot) end
  for _, m in ipairs(spec.mates or {}) do mark(1, m.slot) end
  for _, o in ipairs(spec.opps or {}) do mark(2, o.slot) end
  if spec.gk1 then mark(1, 1) end
  if spec.gk2 then mark(2, 1) end
  S.park(match, keep)
  match.difficulty = spec.difficulty or "normal"

  if spec.gk1 then local g = spec.gk1; put(match:get(1, 1), type(g) == "table" and g.x or 32, type(g) == "table" and g.y or H / 2, 1, 0) end
  if spec.gk2 then local g = spec.gk2; put(match:get(2, 1), type(g) == "table" and g.x or W - 32, type(g) == "table" and g.y or H / 2, -1, 0) end
  local ctrl
  if spec.ctrl then
    ctrl = match:get(1, spec.ctrl.slot)
    put(ctrl, spec.ctrl.x, spec.ctrl.y, spec.ctrl.dx, spec.ctrl.dy)
    match.ctrl = ctrl
  end
  for _, m in ipairs(spec.mates or {}) do
    local p = match:get(1, m.slot)
    put(p, m.x, m.y, m.dx, m.dy)
    p.trainingAnchor = { x = m.x, y = m.y }                  -- hold this support spot (AI drill role)
    if m.run then p.trainingRun = { x = m.run.x, y = m.run.y } end
  end
  for _, o in ipairs(spec.opps or {}) do
    local p = match:get(2, o.slot)
    put(p, o.x, o.y, o.dx, o.dy)
    if o.anchor then p.trainingAnchor = { x = o.x, y = o.y } end
  end

  local b = match.ball
  if spec.ball == "ctrl" and ctrl then
    S.giveBall(match, ctrl)
  elseif type(spec.ball) == "table" then
    local p = match:get(spec.ball[1], spec.ball[2])
    S.giveBall(match, p)
    if p.team ~= 1 and ctrl then match.ctrl = ctrl end
  else
    b.owner = nil
    b.x, b.y, b.z, b.vx, b.vy, b.vz = W / 2, 8, 0, 0, 0, 0
  end
  match.trainingCones = spec.cones or {}
  match.trainingProps = spec.props or {}
  return ctrl
end

-- Apply an opposition level to a list of defenders (most important first) and an optional list of extra
-- pressers used only at "full". Returns opps list, gk2 flag and difficulty for S.setup.
function S.opposition(level, defenders, extra)
  if level == "none" then return {}, false, "normal" end
  if level == "gk" then return {}, true, "normal" end
  local opps = {}
  for _, d in ipairs(defenders or {}) do opps[#opps + 1] = d end
  if level == "full" then for _, d in ipairs(extra or {}) do opps[#opps + 1] = d end end
  local diff = (level == "passive" and "training_passive") or (level == "full" and "pro") or "normal"
  return opps, true, diff
end

-- Set up a penalty in the real shootout flow: turn 1 = you shoot, turn 2 = you keep goal.
function S.penalty(match, turn)
  S.resetFlow(match)
  S.park(match, {})
  S.unparkAll(match)
  match:startShootout()
  local so = match.shootout
  so.turn = turn
  match:setupShootoutKick()
  match.banner, match.bannerT = nil, 0
  match.phase = "shootout"
  -- everyone except taker + keeper waits off the drill area
  for _, p in ipairs(match.players) do
    if p ~= so.taker and p ~= so.gk then p.trainingParked, p.dismissed = true, true end
  end
end

-- Geometry helper: did segment (ax,ay)->(bx,by) cross gate (x1,y1)-(x2,y2)?
function S.crosses(ax, ay, bx, by, x1, y1, x2, y2)
  local function side(px, py, qx, qy, rx, ry) return (qx - px) * (ry - py) - (qy - py) * (rx - px) end
  local d1, d2 = side(x1, y1, x2, y2, ax, ay), side(x1, y1, x2, y2, bx, by)
  local d3, d4 = side(ax, ay, bx, by, x1, y1), side(ax, ay, bx, by, x2, y2)
  return (d1 > 0) ~= (d2 > 0) and (d3 > 0) ~= (d4 > 0)
end

function S.dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

return S
