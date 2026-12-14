-- Modular EA FC / eFootball-Inspired 11v11 Football AI System (pure Lua, zero love.* calls).
-- Architecture:
--   1. TacticalMatchContext & TeamTacticalManager (possession transitions, Shape Graphs, Defensive Line)
--   2. PlayerRoleController (auto-inferred CB / LB / RB / DM / CM / LM / RM / ST for all 12 formations)
--   3. DynamicPositioningController (contextual shifting, GK-aware defensive floor, cover & spacing)
--   4. OpponentAdaptationSystem (lightweight observable pattern detection: wings, through-balls, long shots)
--   5. UtilityDecisionSystem (TacticAI xG/pass-lane risk, switch-play, retention passes, risk-aware tackling)
--   6. Steering & Hysteresis (smooth target interpolation, deadzone arrival, offside-aware runs)
local AI = {}
local Attr = require("src.gameplay.players.attributes.attributes")

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
local function len(x, y) return math.sqrt(x * x + y * y) end
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local function norm(x, y)
  local l = len(x, y)
  if l < 1e-6 then return 0, 0, 0 end
  return x / l, y / l, l
end
local function dist(a, b) return len(a.x - b.x, a.y - b.y) end

local function pointToSeg(px, py, ax, ay, bx, by)
  local abx, aby = bx - ax, by - ay
  local ab2 = abx * abx + aby * aby
  if ab2 < 1e-6 then return len(px - ax, py - ay), 0 end
  local t = clamp(((px - ax) * abx + (py - ay) * aby) / ab2, 0, 1)
  return len(px - (ax + abx * t), py - (ay + aby * t)), t
end

--------------------------------------------------------------------------------
-- 1. PLAYER ROLE CONTROLLER (fine-grained sub-roles inferred from any formation)
--------------------------------------------------------------------------------
function AI.subRole(match, p)
  if p.role == "GK" then return "GK" end
  local form = match:formationOf(p.team)
  local fp = form.pos[p.slot] or { 0.3, 0.5 }
  local fx, fy = fp[1], fp[2]
  if p.role == "DEF" then
    if fy <= 0.22 then return "LB"
    elseif fy >= 0.78 then return "RB"
    else return "CB" end
  elseif p.role == "MID" then
    if fy <= 0.22 then return "LM"
    elseif fy >= 0.78 then return "RM"
    elseif fx <= 0.30 then return "DM"
    else return "CM" end
  else
    if fy <= 0.24 then return "LW"
    elseif fy >= 0.76 then return "RW"
    else return "ST" end
  end
end

--------------------------------------------------------------------------------
-- 2. OPPONENT ADAPTATION SYSTEM (observable patterns only, decays over time)
--------------------------------------------------------------------------------
local function ensureAdapt(match, team)
  match.adapt = match.adapt or {}
  if not match.adapt[team] then
    match.adapt[team] = { leftWing = 0, rightWing = 0, throughBalls = 0, longShots = 0, cutInside = 0 }
  end
  return match.adapt[team]
end

-- Record an observable opponent attacking pattern so `defTeam` adapts realistically
function AI.recordPattern(match, defTeam, kind, amount)
  local a = ensureAdapt(match, defTeam)
  if a[kind] ~= nil then
    a[kind] = clamp(a[kind] + (amount or 0.35), 0, 1.0)
  end
end

function AI.decayAdaptation(match, dt)
  if not match.adapt then return end
  for _, a in pairs(match.adapt) do
    for k, v in pairs(a) do
      a[k] = math.max(0, v - dt * 0.022) -- gentle ~45s decay so adaptation never permanently locks strategies
    end
  end
end

--------------------------------------------------------------------------------
-- 3. SHAPE GRAPH (Brandes 2025) & TEAM TACTICAL CONTEXT + DEFENSIVE LINE
--------------------------------------------------------------------------------
function AI.computeShapeGraph(match, team)
  local outfield = {}
  local cx, cy = 0, 0
  local atk = match:atkDir(team)
  local defLine, atkLine = nil, nil
  for slot = 2, 11 do
    local p = match:get(team, slot)
    if p then
      outfield[#outfield + 1] = p
      cx, cy = cx + p.x, cy + p.y
      if not defLine or (atk > 0 and p.x < defLine) or (atk < 0 and p.x > defLine) then defLine = p.x end
      if not atkLine or (atk > 0 and p.x > atkLine) or (atk < 0 and p.x < atkLine) then atkLine = p.x end
    end
  end
  local n = math.max(1, #outfield)
  cx, cy = cx / n, cy / n

  local edges = {}
  for i = 1, #outfield do
    local p = outfield[i]
    local nbs = {}
    for j = 1, #outfield do
      if i ~= j then
        local q = outfield[j]
        local d = dist(p, q)
        if #nbs < 3 then
          nbs[#nbs + 1] = { p = q, d = d }
          table.sort(nbs, function(u, v) return u.d < v.d end)
        elseif d < nbs[3].d then
          nbs[3] = { p = q, d = d }
          table.sort(nbs, function(u, v) return u.d < v.d end)
        end
      end
    end
    edges[p.slot] = nbs
  end

  local graph = {
    cx = cx, cy = cy,
    defLine = defLine or match.W / 2,
    atkLine = atkLine or match.W / 2,
    edges = edges,
  }
  match.shapeGraphs = match.shapeGraphs or {}
  match.shapeGraphs[team] = graph
  return graph
end

-- Computes the second-last defender X for `defTeam` (used for real Offside + offside-aware AI runs!)
function AI.offsideLineX(match, defTeam)
  local atk = match:atkDir(defTeam) -- defending goal is at ownGoalX(defTeam)
  local xs = {}
  for slot = 1, 11 do
    local p = match:get(defTeam, slot)
    if p then xs[#xs + 1] = p.x end
  end
  if atk > 0 then
    -- Own goal at x=0 -> sort ascending, 2nd element is second-last defender
    table.sort(xs)
  else
    -- Own goal at x=W -> sort descending, 2nd element is second-last defender
    table.sort(xs, function(a, b) return a > b end)
  end
  return xs[2] or match.W / 2
end

-- Updates TacticalMatchContext for both teams:
--   - Possession phase & transition timers (attack -> defense recovery, defense -> attack spread)
--   - Coordinated Defensive Line X (GK-aware: NEVER retreats into 6-yard box!)
--   - Observable opponent wing/backpass tracking
function AI.updateContext(match, dt)
  AI.decayAdaptation(match, dt)
  local b = match.ball
  local W, H = match.W, match.H
  match.tactCtx = match.tactCtx or {}

  -- Track ball backward movement (when opponent passes backwards -> defenders step up!)
  local prevBx = match._prevBallX or b.x
  local ballDx = (b.x - prevBx) / math.max(1e-3, dt)
  match._prevBallX = b.x

  local possTeam = (b.owner and b.owner.team) or (b.lastTouch and b.lastTouch.team) or 0
  if possTeam ~= (match._lastPossTeam or 0) and possTeam ~= 0 then
    match._lastPossTeam = possTeam
    match._transT = 2.2 -- 2.2s tactical transition window!
  end
  match._transT = math.max(0, (match._transT or 0) - dt)

  -- Observe wing pressure for Opponent Adaptation
  if b.owner then
    local defTeam = 3 - b.owner.team
    local atk = match:atkDir(b.owner.team)
    local inOppHalf = (atk > 0 and b.x > W * 0.56) or (atk < 0 and b.x < W * 0.44)
    if inOppHalf then
      if b.y < H * 0.24 then AI.recordPattern(match, defTeam, "leftWing", dt * 0.14)
      elseif b.y > H * 0.76 then AI.recordPattern(match, defTeam, "rightWing", dt * 0.14) end
    end
  end

  for team = 1, 2 do
    local graph = AI.computeShapeGraph(match, team)
    local atk = match:atkDir(team)
    local ownX = match:ownGoalX(team)
    local tac = match:tacticOf(team)
    local adapt = ensureAdapt(match, team)
    local hasBall = (possTeam == team)

    -- Compute coordinated Defensive Line X relative to ball, tactic, and GK protection floor!
    local ballProg = (atk > 0) and (b.x / W) or (1 - b.x / W) -- 0 = own goal, 1 = opp goal
    local baseDepth = 0.08 + tac.defLine * 0.26 - adapt.throughBalls * 0.055
    local desiredProg = baseDepth + ballProg * (hasBall and 0.48 or 0.46)
    -- When opponent passes backwards (ball moving away from our goal), defenders step up!
    local oppBackPass = (not hasBall) and ((atk > 0 and ballDx > 45) or (atk < 0 and ballDx < -45))
    if oppBackPass then desiredProg = desiredProg + 0.05 end
    desiredProg = clamp(desiredProg, 0.08, hasBall and 0.56 or 0.46)

    -- STRICT GK-AWARE FLOOR: Defenders NEVER retreat inside the 6-yard box / crowd the GK!
    local gk = match:get(team, 1)
    local gkBuffer = 68 -- minimum distance ahead of own goal line
    local lineX
    if atk > 0 then
      lineX = math.max(ownX + gkBuffer, gk and (gk.x + 44) or gkBuffer, desiredProg * W)
    else
      lineX = math.min(ownX - gkBuffer, gk and (gk.x - 44) or (W - gkBuffer), (1 - desiredProg) * W)
    end

    match.tactCtx[team] = {
      hasBall = hasBall,
      inTransition = (match._transT or 0) > 0,
      defLineX = lineX,
      oppOffsideX = AI.offsideLineX(match, 3 - team),
      ballProg = ballProg,
      oppBackPass = oppBackPass,
      adapt = adapt,
      graph = graph,
    }
  end
end

--------------------------------------------------------------------------------
-- 4. TACTICAI (WANG ET AL., 2024): xG, PASS-LANE RISK & CORNER ROUTINES
--------------------------------------------------------------------------------
function AI.laneRisk(match, p, tx, ty)
  local risk = 0
  if len(tx - p.x, ty - p.y) < 12 then return 0 end
  for _, opp in ipairs(match.players) do
    if opp.team ~= p.team and opp.role ~= "GK" then
      local d, t = pointToSeg(opp.x, opp.y, p.x, p.y, tx, ty)
      if t > 0.08 and t < 0.96 then
        local reach = 18 + t * 14
        if d < reach then
          local r = 1 - d / reach
          if r > risk then risk = r end
        end
      end
    end
  end
  return clamp(risk, 0, 1)
end

function AI.shotXG(match, x, y, team)
  local gx = match:oppGoalX(team)
  local H = match.H
  local dx, dy = math.abs(gx - x), math.abs(y - H / 2)
  local d = len(dx, dy)
  if d > 360 then return 0 end

  local a1 = atan2((H / 2 - 46) - y, gx - x)
  local a2 = atan2((H / 2 + 46) - y, gx - x)
  local ang = math.abs(a2 - a1)
  if ang > math.pi then ang = 2 * math.pi - ang end
  local angleFactor = clamp(ang / 0.65, 0.08, 1.0)
  local distFactor = clamp(1 - (d / 350) ^ 1.35, 0, 1)

  local blockPen = 0
  for _, opp in ipairs(match.players) do
    if opp.team ~= team and opp.role ~= "GK" then
      local sd, t = pointToSeg(opp.x, opp.y, x, y, gx, H / 2)
      if t > 0.02 and t < 0.75 and sd < 18 then
        blockPen = math.max(blockPen, (1 - sd / 18) * 0.55)
      end
    end
  end
  return clamp(distFactor * angleFactor * (1 - blockPen), 0, 1)
end

-- Balanced AI shooting evaluator: considers distance, angle, xG, pressure, balance,
-- GK position, player shooting attribute, difficulty IQ, and whether a teammate has a better look!
function AI.shouldShoot(match, p, dt)
  local gx = match:oppGoalX(p.team)
  local H = match.H
  local atk = match:atkDir(p.team)
  local dg = len(gx - p.x, H / 2 - p.y)
  if dg > 350 or p.gain < 0.14 then return false, 0 end

  local xg = AI.shotXG(match, p.x, p.y, p.team)
  local wideOff = math.abs(p.y - H / 2)
  local dxGoal = math.abs(gx - p.x)
  -- Poor acute angle near byline -> prefer cross/cutback instead of shooting!
  if wideOff > 125 and dxGoal < 140 then return false, xg end

  -- Must be reasonably balanced & facing toward goal
  local facing = (p.dirx or atk) * atk
  if facing < 0.15 and dg > 110 then return false, xg end

  -- Check immediate defensive pressure
  local _, nearD = match:nearestEnemy(p)
  local pressured = (nearD and nearD < 30)

  -- If a teammate in the box has a clearly better shooting chance + clean lane, prefer passing!
  if dg > 165 then
    local bestMate = AI.bestPass(match, p, false, 280)
    if bestMate then
      local mateXG = AI.shotXG(match, bestMate.x, bestMate.y, p.team)
      if mateXG > xg + 0.14 and AI.laneRisk(match, p, bestMate.x, bestMate.y) < 0.35 then
        return false, xg
      end
    end
  end

  local df = match:diffFor(p.team)
  local iq = df.iq or 0.9
  local inBox = ((atk > 0 and p.x > match.W - match.PEN_W) or (atk < 0 and p.x < match.PEN_W))
    and wideOff <= match.PEN_HALF
  local attrs = p.attrs or Attr.generate(p.role or "MID", nil, p.slot or 5, p.slot or 5)
  local shotQ = Attr.shotProfile(p, inBox, dg, wideOff, pressured, clamp(facing, 0, 1), false)

  -- Position + individual attribute shot discipline:
  -- DEF: rarely shoots from outside unless elite longShots; prefers passing/clearing.
  if (p.role == "DEF" or p.role == "GK") and not inBox and (attrs.longShots or 45) < 75 then
    return false, xg
  end
  -- MID inside box: look for an open striker with a better look first if finishing is modest
  if p.role == "MID" and inBox and (attrs.finishing or 50) < 72 then
    local bestMate = AI.bestPass(match, p, false, 180)
    if bestMate and bestMate.role == "FWD" and AI.shotXG(match, bestMate.x, bestMate.y, p.team) > xg + 0.05
      and AI.laneRisk(match, p, bestMate.x, bestMate.y) < 0.38 then
      return false, xg
    end
  end

  -- Realistic per-second shot rate by zone (dangerous close/in-box, selective outside, rare long-range!)
  local rate = 0
  if dg < 195 and xg >= 0.13 then
    rate = 28.0 + xg * 28.0        -- close range with good angle: clinical finish
  elseif dg < 275 and xg >= 0.09 then
    rate = 16.5 + xg * 20.0        -- inside/edge of penalty box
  elseif dg < 330 and xg >= 0.08 and not pressured then
    rate = 6.2 + xg * 8.0          -- outside box: open long-range look
  elseif xg >= 0.07 and not pressured and (attrs.longShots or 60) >= 70 then
    rate = 1.25                    -- long-distance strike for capable long-shot takers
  end

  -- Role-based tactical multiplier (modulated by individual shot quality!)
  local roleMul = 1.0
  if p.role == "DEF" or p.role == "GK" then
    roleMul = inBox and 0.35 or 0.25
  elseif p.role == "MID" then
    roleMul = inBox and ((attrs.finishing or 50) >= 72 and 1.05 or 0.45) or 1.65
  else -- FWD / ST
    roleMul = inBox and 1.95 or 1.45
  end

  if pressured and dg > 125 then rate = rate * 0.40 end
  rate = rate * roleMul * clamp(0.60 + shotQ * 0.90, 0.40, 1.45) * (0.80 + iq * 0.25)
  return (rate > 0 and math.random() < dt * rate), xg
end

function AI.evalPass(match, p, q, throughMode)
  local atk = match:atkDir(p.team)
  local tx, ty = q.x, q.y
  if throughMode then
    tx = clamp(q.x + atk * 68, 28, match.W - 28)
    ty = clamp(q.y + (q.vy or 0) * 0.25, 24, match.H - 24)
  end
  local d = len(tx - p.x, ty - p.y)
  if d < 32 or d > 380 then return -999 end

  -- Offside awareness: avoid passing to a teammate clearly standing offside!
  local ctx = match.tactCtx and match.tactCtx[p.team]
  if ctx then
    local inOppHalf = (atk > 0 and q.x > match.W * 0.5) or (atk < 0 and q.x < match.W * 0.5)
    local aheadBall = (atk > 0 and q.x > p.x + 10) or (atk < 0 and q.x < p.x - 10)
    local aheadDef  = (atk > 0 and q.x > ctx.oppOffsideX + 10) or (atk < 0 and q.x < ctx.oppOffsideX - 10)
    if inOppHalf and aheadBall and aheadDef then return -999 end
  end

  local risk = AI.laneRisk(match, p, tx, ty)
  local pRec = 1 - risk * 0.84
  local minOpp = 200
  for _, opp in ipairs(match.players) do
    if opp.team ~= p.team then
      local od = len(opp.x - tx, opp.y - ty)
      if od < minOpp then minOpp = od end
    end
  end
  local spaceVal = clamp(minOpp / 70, 0.15, 1.35)
  local prog = ((tx - p.x) * atk) / 220
  local xg = AI.shotXG(match, tx, ty, p.team)

  -- Switch-play bonus: rewarding diagonal switches to an open far-side wing!
  local switchBonus = (math.abs(ty - p.y) > 210 and minOpp > 60 and risk < 0.30) and 0.35 or 0
  -- Position & attribute passing tendencies (DEF safe to MID, MID playmaker through-balls to FWD, FWD simple layoffs)
  local attrs = p.attrs
  local rolePassBonus = 0
  if p.role == "DEF" then
    if q.role == "MID" and risk < 0.35 then rolePassBonus = rolePassBonus + 0.26 end
    if throughMode and ((attrs and attrs.throughAccuracy) or 50) < 70 then rolePassBonus = rolePassBonus - 0.45 end
  elseif p.role == "MID" then
    if throughMode and q.role == "FWD" then rolePassBonus = rolePassBonus + 0.32 end
    if q.role == "FWD" and minOpp > 45 then rolePassBonus = rolePassBonus + 0.16 end
  elseif p.role == "FWD" then
    if not throughMode and d < 165 and risk < 0.30 then rolePassBonus = rolePassBonus + 0.15 end
    if throughMode and ((attrs and attrs.throughAccuracy) or 55) < 70 then rolePassBonus = rolePassBonus - 0.28 end
  end
  local threat = 0.42 + prog * 1.15 + xg * 1.85 + spaceVal * 0.40 + switchBonus + rolePassBonus
  if throughMode and prog < 0.12 then return -999 end
  return pRec * threat - (risk > 0.72 and 0.65 or 0)
end

function AI.bestPass(match, p, throughMode, maxDist)
  local best, bestScore = nil, 0.14
  for slot = 1, 11 do
    local q = match:get(p.team, slot)
    if q and q ~= p and q.state ~= "stun" and (not throughMode or q.role ~= "GK") then
      local d = dist(p, q)
      if not maxDist or d <= maxDist then
        local sc = AI.evalPass(match, p, q, throughMode)
        if sc > bestScore then bestScore, best = sc, q end
      end
    end
  end
  return best, bestScore
end

-- Safe retention / backwards reset pass when forward lanes are blocked under pressure
function AI.safeResetPass(match, p)
  local best, bestScore = nil, 0.15
  for slot = 2, 11 do
    local q = match:get(p.team, slot)
    if q and q ~= p and q.state ~= "stun" then
      local d = dist(p, q)
      if d > 45 and d < 240 then
        local risk = AI.laneRisk(match, p, q.x, q.y)
        if risk < 0.25 then
          local sc = (1 - risk) * 0.9
          if sc > bestScore then bestScore, best = sc, q end
        end
      end
    end
  end
  return best
end

function AI.setupCorner(match, team, taker, sx, sy)
  local W, H = match.W, match.H
  local atk = match:atkDir(team)
  local gx = match:oppGoalX(team)
  local nearSign = (sy < H / 2) and -1 or 1

  local atkRoles = {
    { x = gx - atk * 62,  y = H / 2 + nearSign * 44 },
    { x = gx - atk * 88,  y = H / 2 },
    { x = gx - atk * 68,  y = H / 2 - nearSign * 46 },
    { x = gx - atk * 112, y = H / 2 - nearSign * 26 },
    { x = gx - atk * 158, y = H / 2 + nearSign * 14 },
    { x = sx - atk * 34,  y = clamp(sy - nearSign * 46, 26, H - 26) },
  }
  local idx, restIdx, boxThreats = 1, 0, {}
  for slot = 2, 11 do
    local p = match:get(team, slot)
    if p ~= taker then
      if slot >= 6 and atkRoles[idx] then
        p.x, p.y = clamp(atkRoles[idx].x, 24, W - 24), clamp(atkRoles[idx].y, 24, H - 24)
        p.dirx, p.diry = atk, 0
        boxThreats[#boxThreats + 1] = p
        idx = idx + 1
      else
        restIdx = restIdx + 1
        p.x = clamp(W / 2 - atk * 20, 40, W - 40)
        p.y = clamp(H * (0.24 + restIdx * 0.18), 48, H - 48)
        p.dirx, p.diry = atk, 0
      end
    end
  end

  local defTeam = 3 - team
  local dgk = match:get(defTeam, 1)
  dgk.x, dgk.y, dgk.dirx, dgk.diry = gx - atk * 16, H / 2 + nearSign * 6, -atk, 0

  local zonalSpots = {
    { x = gx - atk * 48, y = H / 2 + nearSign * 34 },
    { x = gx - atk * 50, y = H / 2 },
  }
  local zIdx, mIdx = 1, 1
  for slot = 2, 11 do
    local p = match:get(defTeam, slot)
    if slot == 11 then
      p.x, p.y = W / 2 - atk * 45, H / 2 - nearSign * 40
      p.dirx, p.diry = -atk, 0
    elseif zIdx <= #zonalSpots then
      p.x, p.y = zonalSpots[zIdx].x, zonalSpots[zIdx].y
      p.dirx, p.diry = -atk, 0
      zIdx = zIdx + 1
    elseif boxThreats[mIdx] then
      local th = boxThreats[mIdx]
      p.x, p.y = clamp(th.x + atk * 14, 18, W - 18), clamp(th.y, 20, H - 20)
      p.dirx, p.diry = norm(sx - p.x, sy - p.y)
      mIdx = mIdx + 1
    else
      p.x, p.y = gx - atk * 145, clamp(H / 2 + (slot - 8) * 38, 36, H - 36)
      p.dirx, p.diry = -atk, 0
    end
  end
end

function AI.pickCornerDelivery(match, sp)
  local taker = sp.taker
  local best, bestScore = nil, -999
  for slot = 2, 11 do
    local q = match:get(sp.team, slot)
    if q and q ~= taker then
      local d = dist(taker, q)
      if d > 36 and d < 340 then
        local sc = AI.evalPass(match, taker, q, false) + AI.shotXG(match, q.x, q.y, sp.team) * 0.9
        if sc > bestScore then bestScore, best = sc, q end
      end
    end
  end
  if not best then return nil end
  local dx, dy, d = norm(best.x - taker.x, best.y - taker.y)
  local isShort = (d < 110)
  local speed = isShort and clamp(d * 1.95, 150, 220) or clamp(d * 1.35, 210, 295)
  local vz = isShort and 12 or 124
  return dx, dy, speed, vz, best
end

--------------------------------------------------------------------------------
-- 4B. INTELLIGENT FREE-KICK POSITIONING & SET-PIECE AI
--------------------------------------------------------------------------------
local function attrOf(p, key, fallback)
  return (p and p.attrs and p.attrs[key]) or fallback or 65
end

local function aerialScore(p)
  return attrOf(p, "heading", 60) * 0.45 + attrOf(p, "jumping", 60) * 0.30
    + attrOf(p, "strength", 60) * 0.15 + attrOf(p, "finishing", 55) * 0.10
end

local function fkTakerScore(p, preferCross)
  if preferCross then
    return attrOf(p, "passing", 65) * 0.50 + attrOf(p, "throughAccuracy", 60) * 0.30
      + attrOf(p, "longShots", 60) * 0.20
  end
  return attrOf(p, "longShots", 60) * 0.48 + attrOf(p, "passing", 65) * 0.28
    + attrOf(p, "finishing", 60) * 0.24
end

local function markScore(p)
  return attrOf(p, "defPositioning", 60) * 0.35 + attrOf(p, "heading", 60) * 0.30
    + attrOf(p, "strength", 60) * 0.20 + attrOf(p, "tackling", 60) * 0.15
end

-- Analyze free-kick location, angle, distance, tactical zone, wall size & best taker
function AI.analyzeFreeKick(match, team, sx, sy, indirect)
  local W, H = match.W, match.H
  local gx = match:oppGoalX(team)
  local atk = match:atkDir(team)
  local dGoal = len(gx - sx, H / 2 - sy)
  local wideOff = math.abs(sy - H / 2)
  local sideSign = (sy < H / 2) and -1 or 1
  local dxGoal = math.max(1, math.abs(gx - sx))
  local angle = atan2(wideOff, dxGoal)

  local zone
  if indirect then
    zone = "indirect"
  elseif dGoal < 335 and wideOff <= match.GOAL_HALF + 85 then
    zone = "central_close"
  elseif dGoal < 430 and wideOff > match.GOAL_HALF + 85 then
    zone = "wide"
  else
    zone = "long"
  end

  local canDirectShot = (not indirect) and (zone == "central_close" or (dGoal < 365 and wideOff < 155))
  local preferCross = (zone == "wide") or (zone == "indirect" and dGoal < 360 and wideOff > 75)

  -- Realistic wall count by distance & angle (0..4, never unrealistically huge)
  local wallCount = 0
  if zone == "central_close" then
    wallCount = (dGoal < 235) and 4 or ((dGoal < 290) and 3 or 2)
  elseif zone == "wide" then
    wallCount = (dGoal < 300) and 2 or 1
  elseif zone == "indirect" then
    wallCount = (dGoal < 260) and 3 or ((dGoal < 340) and 2 or 0)
  elseif dGoal < 390 and wideOff <= match.GOAL_HALF + 95 then
    wallCount = 2
  end

  -- Select the best free-kick taker on the attacking team using individual attributes
  local taker, bestSc = nil, -1
  for slot = 2, match.TEAM_SIZE do
    local p = match:get(team, slot)
    if p and not p.dismissed then
      local sc = fkTakerScore(p, preferCross)
      if sc > bestSc then bestSc, taker = sc, p end
    end
  end

  return {
    zone = zone,
    indirect = indirect and true or false,
    dGoal = dGoal,
    wideOff = wideOff,
    sideSign = sideSign,
    angle = angle,
    canDirectShot = canDirectShot,
    preferCross = preferCross,
    wallCount = wallCount,
    taker = taker,
    gx = gx,
    atk = atk,
  }
end

-- Helper: push target point clear of existing assigned spots & optional wall exclusion zone
local function separateSpot(x, y, used, minSep, W, H, wallCenter, wallExclR)
  local rx, ry = clamp(x, 24, W - 24), clamp(y, 24, H - 24)
  for _ = 1, 8 do
    if wallCenter and wallExclR then
      local dx, dy, d = norm(rx - wallCenter.x, ry - wallCenter.y)
      if d < wallExclR then
        if d < 1e-4 then dx, dy = 0, 1 end
        rx = clamp(wallCenter.x + dx * (wallExclR + 4), 24, W - 24)
        ry = clamp(wallCenter.y + dy * (wallExclR + 4), 24, H - 24)
      end
    end
    for _, u in ipairs(used) do
      local sep = u.r or minSep
      local dx, dy, d = norm(rx - u.x, ry - u.y)
      if d < sep then
        if d < 1e-4 then dx, dy = 0, 1 end
        rx = clamp(rx + dx * (sep - d + 2), 24, W - 24)
        ry = clamp(ry + dy * (sep - d + 2), 24, H - 24)
      end
    end
  end
  used[#used + 1] = { x = rx, y = ry, r = minSep }
  return rx, ry
end

-- Context-aware free-kick organizer using ACTUAL pitch geometry (wall-first, zero overlap!)
function AI.setupFreeKick(match, team, sx, sy, indirect)
  local W, H = match.W, match.H
  local PEN_W, PEN_HALF, GOAL_HALF = match.PEN_W, match.PEN_HALF, match.GOAL_HALF
  local plan = AI.analyzeFreeKick(match, team, sx, sy, indirect)
  local atk, gx, sideSign = plan.atk, plan.gx, plan.sideSign
  local taker = plan.taker
  local defTeam = 3 - team
  local uxGoal, uyGoal = norm(gx - sx, H / 2 - sy)
  if uxGoal == 0 and uyGoal == 0 then uxGoal, uyGoal = atk, 0 end

  -- Exclusion registry: every assigned spot reserves clear space around it
  local used = { { x = sx, y = sy, r = 24 } }

  -- Clear stale fkPlan tags
  for _, p in ipairs(match.players) do p.fkPlan = nil end

  -- 1) TAKER: behind the ball facing goal/delivery lane
  if taker then
    taker.x = clamp(sx - uxGoal * 16, 20, W - 20)
    taker.y = clamp(sy - uyGoal * 16, 20, H - 20)
    taker.dirx, taker.diry = uxGoal, uyGoal
    taker.fkPlan = { tx = taker.x, ty = taker.y, runX = taker.x, runY = taker.y, role = "taker" }
    used[#used + 1] = { x = taker.x, y = taker.y, r = 26 }
  end

  -- 2) DEFENSIVE WALL FIRST (so NO attacker, marker or rebounder ever overlaps the wall!)
  local wall = {}
  local assignedDef = {}
  local defenders = {}
  for slot = 2, match.TEAM_SIZE do
    local p = match:get(defTeam, slot)
    if p and not p.dismissed then defenders[#defenders + 1] = p end
  end

  local wallCenter, wallExclR = nil, nil
  if plan.wallCount > 0 then
    -- Place wall ~9.15m (94px) along the ball->goal ray, but NEVER deeper than 68px from goal line
    local wallDist = math.min(96, math.max(72, plan.dGoal - 74))
    local wallX = clamp(sx + uxGoal * wallDist, 28, W - 28)
    local wallY = clamp(sy + uyGoal * wallDist, 28, H - 28)
    -- Keep wall out of the 6-yard box
    if atk > 0 then wallX = math.min(wallX, gx - 68) else wallX = math.max(wallX, gx + 68) end
    local nx, ny = -uyGoal, uxGoal -- strictly perpendicular to direct-shot vector!

    local wallCands = {}
    for _, p in ipairs(defenders) do
      -- Prefer midfielders & taller players for the wall so top CBs stay free to mark in the box
      local pref = (p.role == "MID" and -35 or (p.role == "FWD" and -15 or 20)) + len(p.x - wallX, p.y - wallY)
      wallCands[#wallCands + 1] = { p = p, score = pref }
    end
    table.sort(wallCands, function(a, b) return a.score < b.score end)

    local cnt = clamp(math.min(plan.wallCount, #wallCands), 1, 4)
    local wallSpacing = 14 -- crisp shoulder-to-shoulder alignment
    wallCenter = { x = wallX, y = wallY }
    wallExclR = (cnt * wallSpacing) * 0.5 + 30

    for i = 1, cnt do
      local p = wallCands[i].p
      local offset = (i - (cnt + 1) / 2) * wallSpacing
      local wx = clamp(wallX + nx * offset, 24, W - 24)
      local wy = clamp(wallY + ny * offset, 24, H - 24)
      p.x, p.y = wx, wy
      p.dirx, p.diry = -uxGoal, -uyGoal
      p.fkPlan = { tx = wx, ty = wy, runX = wx, runY = wy, role = "wall" }
      assignedDef[p] = true
      wall[#wall + 1] = p
      used[#used + 1] = { x = wx, y = wy, r = 24 }
    end
  end

  -- 3) GOALKEEPER POSITIONING (wall-aware for direct shots, cross-ready for wide kicks)
  local gk = match:get(defTeam, 1)
  if gk then
    local defAtk = match:atkDir(defTeam)
    local ownGX = match:ownGoalX(defTeam)
    local gtx, gty
    if plan.zone == "central_close" or (plan.zone == "indirect" and plan.dGoal < 280) then
      -- Wall guards the near-post half; GK protects the opposite half with clear sightline!
      gtx = clamp(ownGX + defAtk * 14, 12, W - 12)
      gty = clamp(H / 2 - sideSign * math.min(22, plan.wideOff * 0.18 + 10), H / 2 - GOAL_HALF + 9, H / 2 + GOAL_HALF - 9)
    elseif plan.zone == "wide" then
      gtx = clamp(ownGX + defAtk * 20, 14, W - 14)
      gty = clamp(H / 2 - sideSign * 8, H / 2 - GOAL_HALF + 10, H / 2 + GOAL_HALF - 10)
    else
      gtx = clamp(ownGX + defAtk * 26, 16, W - 16)
      gty = H / 2
    end
    gk.x, gk.y = gtx, gty
    gk.dirx, gk.diry = norm(sx - gk.x, sy - gk.y)
    gk.fkPlan = { tx = gtx, ty = gty, runX = gtx, runY = gty, role = "gk" }
    used[#used + 1] = { x = gtx, y = gty, r = 26 }
  end

  -- 4) ATTACKING TEAM ORGANIZATION (spread naturally across actual penalty area & pitch!)
  local attackers = {}
  for slot = 2, match.TEAM_SIZE do
    local p = match:get(team, slot)
    if p and p ~= taker and not p.dismissed then attackers[#attackers + 1] = p end
  end
  local byAerial = {}
  for i, p in ipairs(attackers) do byAerial[i] = p end
  table.sort(byAerial, function(a, b) return aerialScore(a) > aerialScore(b) end)

  local assignedAtk = {}
  local boxThreats = {}

  local function assignAtk(p, tx, ty, runX, runY, role, isBoxThreat)
    if not p or assignedAtk[p] then return end
    tx, ty = separateSpot(tx, ty, used, 30, W, H, wallCenter, wallExclR)
    runX, runY = clamp(runX or tx, 26, W - 26), clamp(runY or ty, 26, H - 26)
    assignedAtk[p] = true
    p.fkPlan = { tx = tx, ty = ty, runX = runX, runY = runY, role = role }
    -- Keep starting position within reasonable jogging distance so players arrive smoothly
    if len(p.x - tx, p.y - ty) > 160 then
      local dx, dy = norm(p.x - tx, p.y - ty)
      p.x, p.y = clamp(tx + dx * 52, 24, W - 24), clamp(ty + dy * 52, 24, H - 24)
    end
    p.dirx, p.diry = norm(sx - p.x, sy - p.y)
    if isBoxThreat then boxThreats[#boxThreats + 1] = p end
  end

  local function pickShortPartner()
    local best, bSc = nil, -1
    for _, p in ipairs(attackers) do
      if not assignedAtk[p] then
        local sc = attrOf(p, "passing", 65) + attrOf(p, "longShots", 60) * 0.5
        if sc > bSc then bSc, best = sc, p end
      end
    end
    return best
  end

  local shortPartner = nil
  if plan.zone == "central_close" then
    -- Short-pass / decoy option cleanly beside the ball (away from wall)
    shortPartner = pickShortPartner()
    if shortPartner then
      local perpX, perpY = -uyGoal * sideSign, uxGoal * sideSign
      assignAtk(shortPartner, sx + perpX * 36 - uxGoal * 10, sy + perpY * 36 - uyGoal * 10,
        sx + perpX * 36 + uxGoal * 10, sy + perpY * 36 + uyGoal * 10, "short_option", false)
    end
    -- Spread attackers across FULL penalty box geometry (near post, penalty spot, far post, edge)
    local boxSpots = {
      { tx = gx - atk * 62,  ty = H / 2 + sideSign * 86, rx = gx - atk * 44, ry = H / 2 + sideSign * 64, role = "near_post" },
      { tx = gx - atk * 106, ty = H / 2 - sideSign * 14, rx = gx - atk * 80, ry = H / 2 - sideSign * 8,  role = "penalty_spot" },
      { tx = gx - atk * 66,  ty = H / 2 - sideSign * 92, rx = gx - atk * 46, ry = H / 2 - sideSign * 68, role = "far_post" },
      { tx = gx - atk * 144, ty = H / 2 - sideSign * 68, rx = gx - atk * 116, ry = H / 2 - sideSign * 52, role = "central" },
    }
    local bIdx = 1
    for _, p in ipairs(byAerial) do
      if not assignedAtk[p] and boxSpots[bIdx] then
        local spSpot = boxSpots[bIdx]
        assignAtk(p, spSpot.tx, spSpot.ty, spSpot.rx, spSpot.ry, spSpot.role, true)
        bIdx = bIdx + 1
      end
    end
    -- Rebounders outside the box at clean angles
    local rebSpots = {
      { tx = gx - atk * (PEN_W + 42), ty = H / 2 - sideSign * 92 },
      { tx = gx - atk * (PEN_W + 48), ty = H / 2 + sideSign * 96 },
    }
    local rIdx = 1
    for _, p in ipairs(attackers) do
      if not assignedAtk[p] and rebSpots[rIdx] then
        assignAtk(p, rebSpots[rIdx].tx, rebSpots[rIdx].ty, rebSpots[rIdx].tx + atk * 16, rebSpots[rIdx].ty, "rebound", false)
        rIdx = rIdx + 1
      end
    end
  elseif plan.zone == "wide" then
    -- Short combination option infield
    shortPartner = pickShortPartner()
    if shortPartner then
      assignAtk(shortPartner, sx - atk * 22, clamp(sy - sideSign * 64, 34, H - 34),
        sx + atk * 10, clamp(sy - sideSign * 56, 34, H - 34), "short_option", false)
    end
    -- Distinct crossing targets spread across the full penalty box!
    local wideBox = {
      { tx = gx - atk * 58,  ty = H / 2 + sideSign * 78, rx = gx - atk * 42, ry = H / 2 + sideSign * 54, role = "near_post" },
      { tx = gx - atk * 102, ty = H / 2 + sideSign * 8,  rx = gx - atk * 76, ry = H / 2,                 role = "penalty_spot" },
      { tx = gx - atk * 62,  ty = H / 2 - sideSign * 88, rx = gx - atk * 46, ry = H / 2 - sideSign * 62, role = "far_post" },
      { tx = gx - atk * 136, ty = H / 2 - sideSign * 42, rx = gx - atk * 104, ry = H / 2 - sideSign * 28, role = "central" },
    }
    local bIdx = 1
    for _, p in ipairs(byAerial) do
      if not assignedAtk[p] and wideBox[bIdx] then
        local spSpot = wideBox[bIdx]
        assignAtk(p, spSpot.tx, spSpot.ty, spSpot.rx, spSpot.ry, spSpot.role, true)
        bIdx = bIdx + 1
      end
    end
    local rebSpots = {
      { tx = gx - atk * (PEN_W + 38), ty = H / 2 + sideSign * 42 },
      { tx = gx - atk * (PEN_W + 44), ty = H / 2 - sideSign * 72 },
    }
    local rIdx = 1
    for _, p in ipairs(attackers) do
      if not assignedAtk[p] and rebSpots[rIdx] then
        assignAtk(p, rebSpots[rIdx].tx, rebSpots[rIdx].ty, rebSpots[rIdx].tx + atk * 16, rebSpots[rIdx].ty, "rebound", false)
        rIdx = rIdx + 1
      end
    end
  elseif plan.zone == "indirect" then
    shortPartner = pickShortPartner()
    if shortPartner then
      assignAtk(shortPartner, sx + atk * 18, clamp(sy - sideSign * 34, 34, H - 34),
        sx + atk * 26, clamp(sy - sideSign * 28, 34, H - 34), "layoff", false)
    end
    local indSpots = {
      { tx = gx - atk * 62,  ty = H / 2 + sideSign * 82, rx = gx - atk * 44, ry = H / 2 + sideSign * 58, role = "near_post" },
      { tx = gx - atk * 104, ty = H / 2,                 rx = gx - atk * 78, ry = H / 2,                 role = "penalty_spot" },
      { tx = gx - atk * 64,  ty = H / 2 - sideSign * 86, rx = gx - atk * 46, ry = H / 2 - sideSign * 60, role = "far_post" },
    }
    local bIdx = 1
    for _, p in ipairs(byAerial) do
      if not assignedAtk[p] and indSpots[bIdx] then
        local spSpot = indSpots[bIdx]
        assignAtk(p, spSpot.tx, spSpot.ty, spSpot.rx, spSpot.ry, spSpot.role, true)
        bIdx = bIdx + 1
      end
    end
  else -- "long" free kick: short pass options + forward runners (no box crowding!)
    shortPartner = pickShortPartner()
    if shortPartner then
      assignAtk(shortPartner, sx + atk * 66, clamp(sy - sideSign * 78, 44, H - 44),
        sx + atk * 80, clamp(sy - sideSign * 72, 44, H - 44), "short_option", false)
    end
    local secondShort = pickShortPartner()
    if secondShort then
      assignAtk(secondShort, sx - atk * 44, clamp(sy + sideSign * 88, 44, H - 44),
        sx - atk * 30, clamp(sy + sideSign * 80, 44, H - 44), "short_option", false)
    end
    local runners = {}
    for _, p in ipairs(attackers) do
      if not assignedAtk[p] and (p.role == "FWD" or p.role == "MID") then runners[#runners + 1] = p end
    end
    table.sort(runners, function(a, b) return attrOf(a, "speed", 70) > attrOf(b, "speed", 70) end)
    local runOffsets = { -135, 0, 135 }
    for i = 1, math.min(3, #runners) do
      local rx = clamp(sx + atk * 225, 52, W - 52)
      if atk > 0 then rx = math.min(rx, W - PEN_W - 22) else rx = math.max(rx, PEN_W + 22) end
      local ry = clamp(H / 2 + runOffsets[i], 52, H - 52)
      assignAtk(runners[i], rx, ry, clamp(rx + atk * 50, 40, W - 40), ry, "runner", false)
    end
  end

  -- Remaining attackers hold wide rest-defense near midfield (zero overlap!)
  local restY = { H * 0.22, H * 0.50, H * 0.78, H * 0.36, H * 0.64 }
  local restIdx = 0
  for _, p in ipairs(attackers) do
    if not assignedAtk[p] then
      restIdx = restIdx + 1
      local rx = clamp(W * 0.5 - atk * 95, 64, W - 64)
      local ry = restY[((restIdx - 1) % #restY) + 1]
      assignAtk(p, rx, ry, rx, ry, "rest_def", false)
    end
  end

  -- 5) DEFENDING TEAM (Non-wall): 1-to-1 Man-Marking + Zonal Near/Far + Rebound + Counter
  local remDefs = {}
  for _, p in ipairs(defenders) do
    if not assignedDef[p] then remDefs[#remDefs + 1] = p end
  end
  table.sort(remDefs, function(a, b) return markScore(a) > markScore(b) end)

  local function assignDef(p, tx, ty, role, markTarget)
    if not p or assignedDef[p] then return end
    -- Respect 9.15m restart distance (push away from ball, NOT onto the wall!)
    local dBall = len(tx - sx, ty - sy)
    if dBall < 108 then
      local dx, dy = norm(tx - sx, ty - sy)
      if dx == 0 and dy == 0 then dx, dy = atk, sideSign * 0.5 end
      tx, ty = sx + dx * 114, sy + dy * 114
    end
    tx, ty = separateSpot(tx, ty, used, 28, W, H, wallCenter, wallExclR)
    assignedDef[p] = true
    p.fkPlan = { tx = tx, ty = ty, runX = tx, runY = ty, role = role, markTarget = markTarget }
    if len(p.x - tx, p.y - ty) > 160 then
      local dx, dy = norm(p.x - tx, p.y - ty)
      p.x, p.y = clamp(tx + dx * 52, 24, W - 24), clamp(ty + dy * 52, 24, H - 24)
    end
    p.dirx, p.diry = norm(sx - p.x, sy - p.y)
  end

  -- Assign ONE strong aerial defender per dangerous box attacker (goal-side, 24px clear)
  local dIdx = 1
  for _, threat in ipairs(boxThreats) do
    local marker = remDefs[dIdx]
    if marker and threat.fkPlan then
      local gdx, gdy = norm(gx - threat.fkPlan.tx, H / 2 - threat.fkPlan.ty)
      local mx = clamp(threat.fkPlan.tx + gdx * 24, 24, W - 24)
      local my = clamp(threat.fkPlan.ty + gdy * 24, 24, H - 24)
      assignDef(marker, mx, my, "mark", threat)
      dIdx = dIdx + 1
    end
  end

  -- Zonal near-post, far-post & rebound protection for crossing / close zones
  if plan.zone == "wide" or plan.zone == "central_close" or plan.zone == "indirect" then
    local zonal = {
      { x = gx - atk * 38, y = H / 2 + sideSign * 52, role = "near_post_zonal" },
      { x = gx - atk * 40, y = H / 2 - sideSign * 56, role = "far_post_zonal" },
      { x = gx - atk * (PEN_W + 26), y = H / 2 - sideSign * 30, role = "rebound_def" },
    }
    for _, z in ipairs(zonal) do
      if remDefs[dIdx] then
        assignDef(remDefs[dIdx], z.x, z.y, z.role, nil)
        dIdx = dIdx + 1
      end
    end
  end

  -- Remaining defenders: spread across edge/midfield + 1 counter outlet
  local defY = { H * 0.20, H * 0.80, H * 0.36, H * 0.64, H * 0.50 }
  local dSpread = 0
  for i = dIdx, #remDefs do
    local p = remDefs[i]
    dSpread = dSpread + 1
    if i == #remDefs and p.role == "FWD" then
      assignDef(p, clamp(W * 0.5 - atk * 80, 64, W - 64), clamp(H / 2 - sideSign * 95, 52, H - 52), "counter", nil)
    else
      local defX = (plan.zone == "long") and clamp(sx + atk * 185, 64, W - 64) or clamp(gx - atk * (PEN_W + 78), 64, W - 64)
      assignDef(p, defX, defY[((dSpread - 1) % #defY) + 1], "cover", nil)
    end
  end

  plan.wall = wall
  plan.wallCenter = wallCenter
  plan.shortPartner = shortPartner
  plan.boxThreats = boxThreats
  return plan
end

-- Smooth, natural positioning into assigned slots (stable once positioned, zero overlapping!)
function AI.updateFreeKickMovement(match, sp, dt)
  if not sp or sp.kind ~= "freekick" then return end
  local W, H = match.W, match.H
  local atk = match:atkDir(sp.team)
  local gx = match:oppGoalX(sp.team)
  -- Gentle, short positioning run only right before kick (no wild running around!)
  local runBlend = (sp.t >= sp.ready * 0.9) and clamp((sp.t - sp.ready * 0.9) / 1.4, 0, 0.55) or 0

  for _, p in ipairs(match.players) do
    local fp = p.fkPlan
    if fp and fp.role ~= "taker" and fp.role ~= "gk" and not p.dismissed then
      local tx, ty = fp.tx, fp.ty
      if fp.role ~= "wall" then
        if p.team == sp.team then
          tx = fp.tx + (fp.runX - fp.tx) * runBlend
          ty = fp.ty + (fp.runY - fp.ty) * runBlend
        elseif fp.markTarget and not fp.markTarget.dismissed then
          local gdx, gdy = norm(gx - fp.markTarget.x, H / 2 - fp.markTarget.y)
          tx = clamp(fp.markTarget.x + gdx * 22, 24, W - 24)
          ty = clamp(fp.markTarget.y + gdy * 22, 24, H - 24)
        end
        -- Defending non-wall players always respect 9.15m restart circle
        if p.team ~= sp.team and len(tx - sp.x, ty - sp.y) < 104 then
          local dx, dy = norm(tx - sp.x, ty - sp.y)
          if dx == 0 and dy == 0 then dx, dy = atk, 0 end
          tx, ty = clamp(sp.x + dx * 108, 24, W - 24), clamp(sp.y + dy * 108, 24, H - 24)
        end
      end

      local dx, dy, d = norm(tx - p.x, ty - p.y)
      if d > 2.0 then
        local spd = math.min(d * 5.2, (p.spd or 95) * (fp.role == "wall" and 1.25 or 1.05))
        p.x = clamp(p.x + dx * spd * dt, 20, W - 20)
        p.y = clamp(p.y + dy * spd * dt, 20, H - 20)
        p.dirx, p.diry = dx, dy
        p.state = "run"
      else
        p.x, p.y = tx, ty
        p.state = "idle"
        if fp.role == "wall" then
          p.dirx, p.diry = norm(sp.x - p.x, sp.y - p.y)
        else
          p.dirx, p.diry = norm(sp.x - p.x, sp.y - p.y)
        end
      end
    end
  end

  -- Soft pairwise separation so moving players never walk straight through each other!
  for i = 1, #match.players do
    local a = match.players[i]
    if not a.dismissed and a.fkPlan and a.fkPlan.role ~= "wall" and a.fkPlan.role ~= "taker" and a.fkPlan.role ~= "gk" then
      for j = i + 1, #match.players do
        local b = match.players[j]
        if not b.dismissed and b.fkPlan and b.fkPlan.role ~= "wall" and b.fkPlan.role ~= "taker" and b.fkPlan.role ~= "gk" then
          local dx, dy, d = norm(a.x - b.x, a.y - b.y)
          if d > 0.01 and d < 20 then
            local push = (20 - d) * 0.5
            a.x, a.y = clamp(a.x + dx * push, 20, W - 20), clamp(a.y + dy * push, 20, H - 20)
            b.x, b.y = clamp(b.x - dx * push, 20, W - 20), clamp(b.y - dy * push, 20, H - 20)
          end
        end
      end
    end
  end
end

-- Context-aware AI free-kick execution selector (direct shot vs cross vs indirect layoff vs long pass)
function AI.pickFreeKickAction(match, sp)
  local plan = sp.fkPlan
  if not plan then return nil end
  local taker = sp.taker
  local gx, H, atk = plan.gx, match.H, plan.atk

  -- 1. Indirect free kick: MUST touch another player before a goal counts -> short layoff or cross!
  if plan.indirect then
    if plan.shortPartner and not plan.shortPartner.dismissed then
      local dx, dy, d = norm(plan.shortPartner.x - sp.x, plan.shortPartner.y - sp.y)
      return { kind = "pass", dx = dx, dy = dy, speed = clamp(d * 2.2 + 95, 145, 260), vz = 0, receiver = plan.shortPartner }
    end
  end

  -- 2. Central close free kick: realistic dipping/curling direct shot OVER the wall!
  if plan.zone == "central_close" and plan.canDirectShot then
    local gk = match:get(3 - sp.team, 1)
    local openSide = (gk and gk.y > H / 2) and -1 or 1
    local ty = H / 2 + openSide * (match.GOAL_HALF - 8)
    local dx, dy = norm(gx - sp.x, ty - sp.y)
    local spd = clamp(370 + (335 - plan.dGoal) * 0.30, 365, 440)
    return { kind = "shot", dx = dx, dy = dy, speed = spd, vz = 168, spin = openSide * -2.6 }
  end

  -- 3. Wide free kick: whip an aerial cross to the best-positioned tall target in the box!
  if plan.zone == "wide" and plan.boxThreats and #plan.boxThreats > 0 then
    local bestT, bestSc = nil, -1
    for _, t in ipairs(plan.boxThreats) do
      if not t.dismissed then
        local sc = aerialScore(t) + (math.random() * 18)
        if sc > bestSc then bestSc, bestT = sc, t end
      end
    end
    if bestT then
      local tx = (bestT.fkPlan and bestT.fkPlan.runX) or bestT.x
      local ty = (bestT.fkPlan and bestT.fkPlan.runY) or bestT.y
      local dx, dy, d = norm(tx - sp.x, ty - sp.y)
      local flight = clamp(d / 285, 0.62, 1.08)
      local spd = clamp((d / flight) * 1.08 + 10, 195, 430)
      local vz = clamp(255 * flight + 24, 120, 265)
      return { kind = "cross", dx = dx, dy = dy, speed = spd, vz = vz, receiver = bestT, spin = plan.sideSign * -2.0 }
    end
  end

  -- 4. Long free kick: crisp short pass or lofted ball to open runner
  local q = match:bestPassTarget(taker, true, 370) or plan.shortPartner or match:bestPassTarget(taker, false, 320)
  if q then
    local dx, dy, d = norm(q.x - sp.x, q.y - sp.y)
    local loft = d > 225
    if loft then
      local flight = clamp(d / 300, 0.62, 1.08)
      return { kind = "cross", dx = dx, dy = dy, speed = clamp((d / flight) * 1.08 + 8, 185, 480), vz = clamp(265 * flight + 25, 120, 290), receiver = q }
    end
    return { kind = "pass", dx = dx, dy = dy, speed = clamp(d * 1.65 + 95, 165, 360), vz = 0, receiver = q }
  end
  return nil
end

--------------------------------------------------------------------------------
-- 5. DYNAMIC POSITIONING + ROLE CONTROLLER + UTILITY DEFENSIVE/ATTACKING AI
--------------------------------------------------------------------------------
function AI.dribbleVector(match, p)
  local gx = match:oppGoalX(p.team)
  local ux, uy = norm(gx - p.x, match.H / 2 - p.y)
  for _, opp in ipairs(match.players) do
    if opp.team ~= p.team then
      local dx, dy, d = norm(p.x - opp.x, p.y - opp.y)
      if d > 1 and d < 76 then
        local w = ((1 - d / 76) ^ 2) * 1.65
        ux, uy = ux + dx * w, uy + dy * w
      end
    end
  end
  if p.y < 42 then uy = uy + 0.65 end
  if p.y > match.H - 42 then uy = uy - 0.65 end
  local nx, ny = norm(ux, uy)
  return nx, ny
end

-- Risk-aware defensive tackle utility (don't lunge recklessly if last defender without cover!)
function AI.shouldChallenge(match, p, o, df, tac, dt)
  local d = dist(p, o)
  if d > 36 or p.slideCool > 0 then return nil end
  -- Check if we have defensive cover behind us
  local atk = match:atkDir(p.team)
  local hasCover = false
  for slot = 2, 11 do
    local mate = match:get(p.team, slot)
    if mate and mate ~= p and dist(mate, p) < 120 then
      if (atk > 0 and mate.x < p.x - 10) or (atk < 0 and mate.x > p.x + 10) then
        hasCover = true; break
      end
    end
  end
  local riskMul = hasCover and 1.15 or 0.62 -- more patient when last defender without cover!
  local iq = df.iq or 1.0
  local attrs = p.attrs
  local tklStat = (attrs and attrs.tackling) or (50 + (p.def or 2) * 8)
  local defRoleMul = (p.role == "DEF" and 1.04) or (p.role == "MID" and 0.95) or (tklStat >= 65 and 0.85 or 0.55)
  local statMul = clamp(0.75 + (tklStat - 40) * 0.007, 0.70, 1.08)
  if d < 23 then
    if math.random() < dt * (1.6 + 0.35 * p.def) * tac.tackleAgg * df.tackle * riskMul * iq * defRoleMul * statMul then
      return "stand"
    end
  elseif d < 35 and hasCover then
    if math.random() < dt * (0.55 + 0.18 * p.def) * tac.tackleAgg * df.tackle * iq * defRoleMul * statMul then
      return "slide"
    end
  end
  return nil
end

-- Unified Dynamic Tactical Positioning Controller (EA FC / eFootball style):
-- Computes role-aware, GK-aware, shape-graph-aware, adaptive, offside-aware target (tx, ty)
-- plus action label & mark target for debug visualization.
function AI.computeTacticalTarget(match, p, teamHasBall)
  local b = match.ball
  local W, H = match.W, match.H
  local atk = match:atkDir(p.team)
  local ownX = match:ownGoalX(p.team)
  local ctx = match.tactCtx and match.tactCtx[p.team]
  local adapt = ctx and ctx.adapt or { leftWing = 0, rightWing = 0, throughBalls = 0, longShots = 0, cutInside = 0 }
  local sub = AI.subRole(match, p)
  p.subRole = sub

  local hx, hy = match:home(p)
  local tac = match:tacticOf(p.team)
  local df = match:diffFor(p.team)
  local iq = df.iq or 1.0
  local action = teamHasBall and "SUPPORT" or "SHAPE"
  local markTarget = nil
  local wantSprint = false

  -- Base dynamic horizontal shift relative to ball & coordinated defensive line
  local defLineX = ctx and ctx.defLineX or (atk > 0 and W * 0.22 or W * 0.78)
  local shiftY = (b.y - H / 2) * (teamHasBall and 0.16 or 0.26)
  local tx, ty = hx, clamp(hy + shiftY, 26, H - 26)

  if not teamHasBall then
    -------------------------------- DEFENSIVE PHASE --------------------------------
    if sub == "CB" then
      -- Centre-backs lock strictly to the coordinated defensive line (NEVER crowd GK!)
      tx = defLineX
      -- Narrow toward central channel when ball is wide
      ty = hy * 0.68 + (H / 2) * 0.14 + b.y * 0.18
      action = "LINE"
      -- Track opposing striker entering CB's central zone
      local bestOpp, bd = nil, 115
      for _, opp in ipairs(match.players) do
        if opp.team ~= p.team and opp ~= b.owner and opp.role ~= "GK" then
          local dZ = len(opp.x - tx, opp.y - ty)
          if dZ < bd and math.abs(opp.y - H / 2) < 190 then
            bestOpp, bd = opp, dZ
          end
        end
      end
      if bestOpp then
        markTarget = bestOpp
        -- Stay goal-side of striker while respecting the GK protection floor
        tx = (atk > 0) and math.max(ownX + 68, bestOpp.x - 18) or math.min(ownX - 68, bestOpp.x + 18)
        ty = bestOpp.y * 0.72 + ty * 0.28
        action = "TRACK"
        wantSprint = len(bestOpp.vx, bestOpp.vy) > 65
      end
    elseif sub == "LB" or sub == "RB" then
      -- Full-backs: hold defensive line + protect wide channel, narrow when ball is on opposite wing!
      local isTop = (sub == "LB")
      local ballOnMySide = (isTop and b.y < H * 0.5) or ((not isTop) and b.y >= H * 0.5)
      local caution = isTop and adapt.leftWing or adapt.rightWing
      tx = defLineX + atk * (ballOnMySide and (12 - caution * 24) or -6)
      if ballOnMySide then
        ty = clamp(hy * 0.55 + b.y * 0.45, 22, H - 22)
        action = "CHANNEL"
      else
        -- Far-side full-back tucks inside to support CBs without abandoning the far side
        ty = hy * 0.72 + (H / 2) * 0.28
        action = "TUCK"
      end
    elseif sub == "DM" then
      -- Defensive Midfielder: screen space directly in front of CBs + close shooting lanes!
      tx = defLineX + atk * (78 + adapt.longShots * 18)
      ty = clamp(H / 2 * 0.45 + b.y * 0.55, 42, H - 42)
      action = "SCREEN"
    elseif sub == "CM" or sub == "LM" or sub == "RM" then
      -- Midfielders: form compact second bank ahead of defLine + step into passing-lane shadows!
      tx = defLineX + atk * 135
      ty = clamp(hy * 0.65 + b.y * 0.35, 28, H - 28)
      action = "MID_BLOCK"
      if b.owner and iq >= 0.85 then
        local o = b.owner
        local bestThreat, bestD = nil, 230
        for _, opp in ipairs(match.players) do
          if opp.team == o.team and opp ~= o and opp.role ~= "GK" then
            local mx, my = (o.x + opp.x) * 0.5, (o.y + opp.y) * 0.5
            local dm = len(mx - tx, my - ty)
            if dm < bestD then bestD, bestThreat = dm, opp end
          end
        end
        if bestThreat and bestD < 115 then
          local mx, my = o.x * 0.42 + bestThreat.x * 0.58, o.y * 0.42 + bestThreat.y * 0.58
          tx = clamp(tx * 0.52 + mx * 0.48, 32, W - 32)
          ty = clamp(ty * 0.52 + my * 0.48, 26, H - 26)
          action = "SHADOW"
          markTarget = bestThreat
        end
      end
    else
      -- Forwards out of possession: stay high enough for counter outlet while screening CB build-up
      tx = defLineX + atk * 260
      ty = clamp(hy * 0.75 + b.y * 0.25, 36, H - 36)
      action = "OUTLET"
    end

    -- Enforce strict GK-aware defensive floor on ALL outfield defenders!
    if p.role == "DEF" then
      if atk > 0 then tx = math.max(tx, ownX + 68) else tx = math.min(tx, ownX - 68) end
    end
  else
    -------------------------------- ATTACKING PHASE --------------------------------
    local o = b.owner
    local ballX = o and o.x or b.x
    local oppOffX = ctx and ctx.oppOffsideX or (atk > 0 and W * 0.75 or W * 0.25)

    if sub == "CB" then
      -- Centre-backs step up to halfway to support recycling & protect against counters
      tx = defLineX
      ty = hy
      action = "REST_DEF"
    elseif sub == "LB" or sub == "RB" then
      -- Overlapping full-back run when ball is on their wing in the opponent's half!
      local isTop = (sub == "LB")
      local ballOnSide = (isTop and b.y < H * 0.48) or ((not isTop) and b.y >= H * 0.52)
      if ballOnSide and ((atk > 0 and ballX > W * 0.45) or (atk < 0 and ballX < W * 0.55)) then
        tx = clamp(ballX + atk * 85, 44, W - 44)
        ty = isTop and 46 or (H - 46)
        action = "OVERLAP"
        wantSprint = (p.stamina or 1) > 0.40
      else
        tx = defLineX + atk * 55
        ty = hy
        action = "SUPPORT"
      end
    elseif sub == "DM" or sub == "CM" then
      -- Offer clean triangle support & late box runs
      tx = clamp(ballX + atk * (sub == "DM" and -55 or 95), 48, W - 48)
      ty = clamp(hy * 0.75 + b.y * 0.25, 36, H - 36)
      action = "TRIANGLE"
    elseif sub == "LM" or sub == "RM" or sub == "LW" or sub == "RW" then
      -- Hold width for switches or make diagonal inside run into the box!
      local isTop = (sub == "LM" or sub == "LW")
      local ballOpposite = (isTop and b.y > H * 0.56) or ((not isTop) and b.y < H * 0.44)
      tx = clamp(ballX + atk * 165, 52, W - 52)
      ty = ballOpposite and clamp(hy + (isTop and 68 or -68), 44, H - 44) or hy
      action = ballOpposite and "DIAG_RUN" or "WIDTH"
      wantSprint = ballOpposite and (p.stamina or 1) > 0.34
    else
      -- Strikers: attack the space on the shoulder of the defensive line & into the box!
      local shoulderX = oppOffX - atk * 3
      tx = clamp(ballX + atk * 185, 56, W - 56)
      if atk > 0 then tx = math.min(tx, math.max(ballX, shoulderX)) else tx = math.max(tx, math.min(ballX, shoulderX)) end
      ty = clamp(hy * 0.70 + (H / 2) * 0.30, 46, H - 46)
      action = "RUN_LINE"
      wantSprint = (p.stamina or 1) > 0.30 and math.abs(tx - p.x) > 45
    end

    -- Offside-safety clamp for ALL attacking teammates (still allows bursts level with ball/line!)
    local onsideCap = oppOffX - atk * 3
    if atk > 0 and tx > W * 0.5 then tx = math.min(tx, math.max(ballX, onsideCap))
    elseif atk < 0 and tx < W * 0.5 then tx = math.max(tx, math.min(ballX, onsideCap)) end

    -- Cover-shadow evasion (Smit 2023): if hidden behind a defender from ball-carrier, dart into open lane!
    if o and p ~= o and dist(p, o) > 55 and dist(p, o) < 270 and iq >= 0.85 then
      if AI.laneRisk(match, o, tx, ty) > 0.35 then
        local dx, dy = norm(tx - o.x, ty - o.y)
        local px, py = -dy, dx
        local side = (p.y < H / 2) and 1 or -1
        tx = clamp(tx + px * side * 44, 34, W - 34)
        ty = clamp(ty + py * side * 44, 28, H - 28)
        action = "OPEN_LANE"
      end
    end
  end

  -- Brandes et al. (2025) Shape Graph neighbor separation (prevents any teammates stacking!)
  local graph = ctx and ctx.graph
  local nbs = graph and graph.edges[p.slot]
  if nbs then
    local idealEdge = teamHasBall and 106 or (p.role == "DEF" and 84 or 90)
    local fx, fy = 0, 0
    for _, nb in ipairs(nbs) do
      local q = nb.p
      local dx, dy, d = norm(tx - q.x, ty - q.y)
      if d > 1 and d < idealEdge then
        local push = (idealEdge - d) * 0.35
        fx, fy = fx + dx * push, fy + dy * push
      end
    end
    tx, ty = tx + fx, ty + fy
  end

  tx = clamp(tx, 34, W - 34)
  ty = clamp(ty, 26, H - 26)
  p.aiTx, p.aiTy, p.aiAction, p.aiMark = tx, ty, action, markTarget
  return tx, ty, wantSprint
end

return AI
