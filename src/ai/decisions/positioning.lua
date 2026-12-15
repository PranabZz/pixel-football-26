-- ai/decisions/positioning.lua — Where each AI player should stand: sub-roles, team shape graph, defensive line, tactical targets.
-- Installed into the shared AI table (src/ai/core/player_ai.lua); call through AI.<name>.

local Str = require("src.ai.core.strengths")
local clamp = require("src.physics.interpolation.interpolation").clamp
local Vec = require("src.physics.vectors.vector2d")
local len = Vec.length
local norm = Vec.normalize
local dist = Vec.distance

local PositioningAI = {}

function PositioningAI.install(AI)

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
-- 3. SHAPE GRAPH (Brandes 2025) & TEAM TACTICAL CONTEXT + DEFENSIVE LINE
--------------------------------------------------------------------------------
function AI.computeShapeGraph(match, team)
  local outfield = {}
  local cx, cy = 0, 0
  local atk = match:atkDir(team)
  local defLine, atkLine = nil, nil
  for slot = 2, 11 do
    local p = match:get(team, slot)
    if p and not p.dismissed then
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
    if p and not p.dismissed then xs[#xs + 1] = p.x end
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
      -- Marking: an average DEF (marking ~83) behaves exactly like the old fixed values
      -- (115px pick-up, 18px gap); better markers pick up earlier and stand tighter.
      local markSk = Str.marker(p)
      local bestOpp, bd = nil, 85 + markSk * 36
      for _, opp in ipairs(match.players) do
        if not opp.dismissed and opp.team ~= p.team and opp ~= b.owner and opp.role ~= "GK" then
          local dZ = len(opp.x - tx, opp.y - ty)
          if dZ < bd and math.abs(opp.y - H / 2) < 190 then
            bestOpp, bd = opp, dZ
          end
        end
      end
      if bestOpp then
        markTarget = bestOpp
        -- Stay goal-side of striker while respecting the GK protection floor
        local gap = 26 - markSk * 10 -- elite 16px, poor (marking 50) 26px
        tx = (atk > 0) and math.max(ownX + 68, bestOpp.x - gap) or math.min(ownX - 68, bestOpp.x + gap)
        ty = bestOpp.y * (0.55 + markSk * 0.20) + ty * (0.45 - markSk * 0.20)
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
          if not opp.dismissed and opp.team == o.team and opp ~= o and opp.role ~= "GK" then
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
      -- Strikers: what they attack depends on who they are.
      local shoulderX = oppOffX - atk * 3
      tx = clamp(ballX + atk * 185, 56, W - 56)
      if atk > 0 then tx = math.min(tx, math.max(ballX, shoulderX)) else tx = math.max(tx, math.min(ballX, shoulderX)) end
      ty = clamp(hy * 0.70 + (H / 2) * 0.30, 46, H - 46)
      action = "RUN_LINE"
      wantSprint = (p.stamina or 1) > 0.30 and math.abs(tx - p.x) > 45
      local gx = match:oppGoalX(p.team)
      local ballWide = math.abs(b.y - H / 2) > 120 and math.abs(gx - ballX) < 330
      local aer, pace = Str.aerial(p), Str.runBehind(p)
      if ballWide and aer > pace and aer > 0.45 then
        -- Target man: get into the box between the posts to attack the cross.
        tx = gx - atk * (62 + (1 - aer) * 30)
        ty = H / 2 + ((b.y < H / 2) and 22 or -22) -- far-post side of the delivery
        action = "ATTACK_CROSS"
        wantSprint = (p.stamina or 1) > 0.25
      elseif pace > 0.55 and o and o ~= p and math.abs(gx - ballX) < 520 then
        -- Pace merchant: hug the last defender's shoulder in the channel, ready to spin in behind.
        tx = shoulderX
        ty = clamp(H / 2 + ((p.y < H / 2) and -48 or 48), 46, H - 46)
        action = "RUN_BEHIND"
        wantSprint = (p.stamina or 1) > 0.30
      end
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

end

return PositioningAI
