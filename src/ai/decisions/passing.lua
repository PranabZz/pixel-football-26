-- ai/decisions/passing.lua — Pass choice: lane risk, scoring every team-mate, best / safe reset pass.
-- Installed into the shared AI table (src/ai/core/player_ai.lua); call through AI.<name>.

local Attr = require("src.gameplay.players.attributes.attributes")
local Str = require("src.ai.core.strengths")
local clamp = require("src.physics.interpolation.interpolation").clamp
local Vec = require("src.physics.vectors.vector2d")
local len = Vec.length
local dist = Vec.distance
local pointToSeg = require("src.physics.distance.distance").pointToSegment

local PassingAI = {}

function PassingAI.install(AI)

--------------------------------------------------------------------------------
-- 4. TACTICAI (WANG ET AL., 2024): xG, PASS-LANE RISK & CORNER ROUTINES
--------------------------------------------------------------------------------
function AI.laneRisk(match, p, tx, ty)
  local risk = 0
  if len(tx - p.x, ty - p.y) < 12 then return 0 end
  for _, opp in ipairs(match.players) do
    if not opp.dismissed and opp.team ~= p.team and opp.role ~= "GK" then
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

function AI.evalPass(match, p, q, throughMode)
  local atk = match:atkDir(p.team)
  local tx, ty = q.x, q.y
  if throughMode then
    tx = clamp(q.x + atk * 68, 28, match.W - 28)
    ty = clamp(q.y + (q.vy or 0) * 0.25, 24, match.H - 24)
  end
  local d = len(tx - p.x, ty - p.y)
  -- Vision: how far a player "sees" a pass (ordinary 380px, elite ~420px, poor ~340px).
  local maxSee = 340 + Str.skill(Attr.attrsOf(p).vision) * 80
  if d < 32 or d > maxSee then return -999 end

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
    if not opp.dismissed and opp.team ~= p.team then
      local od = len(opp.x - tx, opp.y - ty)
      if od < minOpp then minOpp = od end
    end
  end
  local spaceVal = clamp(minOpp / 70, 0.15, 1.35)
  local prog = ((tx - p.x) * atk) / 220
  local xg = AI.shotXG(match, tx, ty, p.team)

  -- Switch-play bonus: rewarding diagonal switches to an open far-side wing!
  local switchBonus = (math.abs(ty - p.y) > 210 and minOpp > 60 and risk < 0.30) and (0.12 + Str.switchPlay(p) * 0.45) or 0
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
  -- Through balls: good creators look for them, fast runners are the ones worth finding.
  if throughMode then
    rolePassBonus = rolePassBonus + (Str.throughBall(p) - 0.5) * 0.5 + Str.runBehind(q) * 0.35
  end
  -- Prefer giving chances to the player best suited to finish them.
  local suitXG = xg * (0.7 + Str.finisher(q) * 0.6)
  local threat = 0.42 + prog * 1.15 + suitXG * 1.85 + spaceVal * 0.40 + switchBonus + rolePassBonus
  if throughMode and prog < 0.12 then return -999 end
  return pRec * threat - (risk > 0.72 and 0.65 or 0)
end

function AI.bestPass(match, p, throughMode, maxDist)
  local best, bestScore = nil, 0.14
  for slot = 1, 11 do
    local q = match:get(p.team, slot)
    if q and q ~= p and not q.dismissed and q.state ~= "stun" and (not throughMode or q.role ~= "GK") then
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
    if q and q ~= p and not q.dismissed and q.state ~= "stun" then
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

end

return PassingAI
