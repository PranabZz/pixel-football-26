-- seed.lua — Initial player records for every national team. Runs only when the store is
-- created or a player row is missing. Deterministic: player id = teamId * 100 + squadSlot,
-- so reseeding never duplicates a player.
--
-- Team strength comes from the static `tier` = { spd, sht, def } (1..5) on each team: it sets
-- the *average* level of each line. Individual players then spread around it, stars get a big
-- boost and weaker nations still get at least one star, so squads are uneven like real ones.
local Arch = require("src.gameplay.players.attributes.archetypes")
local Seed = {}

function Seed.playerId(teamId, slot) return teamId * 100 + slot end

-- team: static team table with .id, .tier and .identity (array of {name,num,role,powerup}).
function Seed.players(team)
  local rng = Arch.rng(team.id * 7919 + 17)
  local t = team.tier or { spd = 3, sht = 3, def = 3 }
  local tierAvg = (t.spd + t.sht + t.def) / 3
  local base = 48 + tierAvg * 7 -- 2.33 -> 64, 5 -> 83
  local zone = { FWD = t.sht, MID = t.spd, DEF = t.def, GK = t.def }

  -- Stars: strong nations have several, weak nations at least one individual exception.
  local nStars = math.max(1, math.floor(tierAvg - 1.6))
  local stars = {}
  while #stars < nStars do
    local s = rng(2, 11)
    local dup = false
    for _, x in ipairs(stars) do if x == s then dup = true end end
    if not dup then stars[#stars + 1] = s end
  end
  local isStar = {}
  for _, s in ipairs(stars) do isStar[s] = true end
  local weakLink = rng(2, 11) -- even strong XIs have a weaker starter

  local bag, out = {}, {}
  for slot, id in ipairs(team.identity) do
    local role = id.role
    local q = base + (zone[role] - tierAvg) * 3 + rng(-4, 4)
    if slot > 11 then q = q - 6 end
    if isStar[slot] then q = q + 9 end
    if slot == weakLink and not isStar[slot] then q = q - 6 end
    local arch = Arch.pick(role, rng, bag)
    local attrs = Arch.generate(role, q, arch, rng)
    local height = math.floor(165 + (attrs.jumping + attrs.strength) / 12 + rng(0, 8) + (role == "GK" and 8 or 0))
    out[slot] = {
      id = Seed.playerId(team.id, slot), teamId = team.id, squadSlot = slot,
      name = id.name, num = id.num, position = role, powerup = id.powerup,
      archetype = arch.id, foot = (rng() < 0.24) and "L" or "R", height = height,
      attrs = attrs,
    }
  end
  return out
end

function Seed.teamRow(team)
  return {
    id = team.id, name = team.name, short = team.short,
    country = team.name,
    kind = "nation",
    flag = team.isNation and team.short or nil, -- flag drawn from nations.lua data by code
  }
end

return Seed
