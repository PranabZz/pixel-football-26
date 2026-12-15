-- ai/decisions/set_pieces.lua — Set-piece AI: corner setup and delivery, free-kick analysis, wall, runs and the taker's choice.
-- Installed into the shared AI table (src/ai/core/player_ai.lua); call through AI.<name>.

local clamp = require("src.physics.interpolation.interpolation").clamp
local Vec = require("src.physics.vectors.vector2d")
local len = Vec.length
local norm = Vec.normalize
local dist = Vec.distance
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local SetPiecesAI = {}

function SetPiecesAI.install(AI)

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
    if p ~= taker and not p.dismissed then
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
    if p.dismissed then
      -- sent off: stays where he walked off
    elseif slot == 11 then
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
    if q and q ~= taker and not q.dismissed then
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

end

return SetPiecesAI
