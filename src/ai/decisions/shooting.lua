-- ai/decisions/shooting.lua — Shot choice: expected-goal estimate and when to shoot.
-- Installed into the shared AI table (src/ai/core/player_ai.lua); call through AI.<name>.

local Attr = require("src.gameplay.players.attributes.attributes")
local Str = require("src.ai.core.strengths")
local clamp = require("src.physics.interpolation.interpolation").clamp
local Vec = require("src.physics.vectors.vector2d")
local len = Vec.length
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local pointToSeg = require("src.physics.distance.distance").pointToSegment

local ShootingAI = {}

function ShootingAI.install(AI)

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
    if not opp.dismissed and opp.team ~= team and opp.role ~= "GK" then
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
      -- Compare chances weighted by who would take them: a clinical striker's look is worth more.
      local mateXG = AI.shotXG(match, bestMate.x, bestMate.y, p.team) * (0.75 + Str.finisher(bestMate) * 0.5)
      local myXG = xg * (0.75 + Str.finisher(p) * 0.5)
      if mateXG > myXG + 0.14 and AI.laneRisk(match, p, bestMate.x, bestMate.y) < 0.35 then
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

end

return ShootingAI
