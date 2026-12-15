-- AI substitutions: decided at stoppages from real match state (clock, stamina, cards). Pure Lua.
-- Returns at most one { outSlot, benchIndex } per call; the match executes it through makeSubstitution.
local Catalog = require("src.gameplay.players.attributes.catalog")
local SubsAI = {}

local function ovr(p, role)
  return p.attrs and Catalog.overall(role, p.attrs) or 60
end

local function fraction(match)
  return (match.clock or 0) / math.max(1, 2 * (match.half or 1))
end

-- Best bench player for a role: same role first, then any outfield player; never a keeper for an outfield slot.
function SubsAI.pickBench(match, team, role)
  local bench, best, bestScore = match.bench[team], nil, nil
  for i, b in ipairs(bench) do
    if b.role ~= "GK" or role == "GK" then
      local score = (b.role == role) and 2 or ((role ~= "GK" and b.role ~= "GK") and 1 or 0)
      if score > 0 and (not bestScore or score > bestScore) then best, bestScore = i, score end
    end
  end
  return best
end

-- A change is made only when it helps: an exhausted player (stamina < 0.25), a booked player late on,
-- or a tired one whose replacement is about as good (within 4 overall). Reserves are not thrown on blindly.
function SubsAI.plan(match, team)
  if match:subsLeft(team) <= 0 then return nil end
  local f = fraction(match)
  if f < 0.55 or f > 0.97 then return nil end
  local best
  for slot = 2, match.TEAM_SIZE do
    local p = match:get(team, slot)
    if p and not p.dismissed and p.role ~= "GK" then
      local bi = SubsAI.pickBench(match, team, p.role)
      if bi then
        local st = p.stamina or 1
        local booked = (p.yellowCards or 0) > 0 and f > 0.70
        local close = ovr(match.bench[team][bi], p.role) >= ovr(p, p.role) - 4
        local need = (st < 0.25) and 3 or (booked and close) and 2 or (st < 0.5 and close) and 1 or 0
        if need > 0 and (not best or need > best.need or (need == best.need and st < best.st)) then
          best = { outSlot = slot, benchIndex = bi, need = need, st = st }
        end
      end
    end
  end
  return best
end

return SubsAI
