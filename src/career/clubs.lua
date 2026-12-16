-- career/clubs.lua — Club records (persistent identity + player rows) and the match-ready team table
-- built from them. A club team has the same shape as a nation team, so Match.new, the sprite bake,
-- kit selection and the league engine use it unchanged. Pure Lua, no love.*.
local Cfg = require("src.career.config")
local Seed = require("src.data.db.seed")
local Store = require("src.data.db.store")
local Ratings = require("src.data.ratings")
local Nations = require("src.data.nations")

local Clubs = {}

local GK_KITS = {
  { jersey = "#a8ff24", jersey2 = "#111827", shorts = "#111827", socks = "#a8ff24", jerseyStyle = "plain" },
  { jersey = "#ff62b4", jersey2 = "#ffffff", shorts = "#171923", socks = "#ff62b4", jerseyStyle = "stripe" },
  { jersey = "#08d5ef", jersey2 = "#102a43", shorts = "#102a43", socks = "#08d5ef", jerseyStyle = "plain" },
}

local function kitsFor(primary, secondary, style)
  local light = (primary == "#ffffff" or primary == "#e5e7eb")
  return {
    home = { jersey = primary, jersey2 = secondary, shorts = secondary, socks = primary, jerseyStyle = style },
    away = light and { jersey = "#111827", jersey2 = primary, shorts = "#111827", socks = "#111827", jerseyStyle = "plain" }
      or { jersey = "#f8fafc", jersey2 = primary, shorts = primary, socks = "#f8fafc", jerseyStyle = "plain" },
  }
end

-- Abbreviation from a name: 3+ words -> initials; 2 words -> 2 letters of the first + initial of the last;
-- 1 word -> its first 3 letters.
function Clubs.shortFor(name)
  local words = {}
  for w in (name or ""):gmatch("%a+") do words[#words + 1] = w end
  local s
  if #words >= 3 then s = words[1]:sub(1, 1) .. words[2]:sub(1, 1) .. words[3]:sub(1, 1)
  elseif #words == 2 then s = words[1]:sub(1, 2) .. words[2]:sub(1, 1)
  else s = (words[1] or "CLB") end
  s = s:upper()
  return (s .. "XXX"):sub(1, 3)
end

-- opts: id, name, short, primary, secondary, style, badge, stadium, formation, identity, tier, gk (1..3).
-- Generates 16 player rows with the same seeding as nations (archetypes -> attributes).
function Clubs.newRecord(opts)
  local id = opts.id
  local tier = opts.tier or Cfg.USER_TIER
  local identity = Nations.buildIdentity(id, opts.region or "Europe")
  local rows = Seed.players({ id = id, tier = { spd = tier, sht = tier, def = tier }, identity = identity })
  for _, r in ipairs(rows) do r.powerup = nil end
  return {
    id = id, name = opts.name, short = (opts.short and #opts.short > 0) and opts.short:upper():sub(1, 3) or Clubs.shortFor(opts.name),
    primary = opts.primary or "#1d4ed8", secondary = opts.secondary or "#ffffff", style = opts.style or "plain",
    badge = opts.badge or "shield", stadium = opts.stadium or "global_crown", formation = opts.formation or "4-4-2",
    identity = Cfg.IDENTITY[opts.identity] and opts.identity or "balanced", gk = opts.gk or 1,
    players = rows,
  }
end

-- The match-ready team (cached per record; call Clubs.refresh after squad/attribute changes).
function Clubs.team(rec)
  if rec._team then return rec._team end
  local kits = kitsFor(rec.primary, rec.secondary, rec.style)
  local squad = {}
  for i, r in ipairs(rec.players) do squad[i] = Store.view(r) end
  local ratings = Ratings.team(squad)
  local gk = GK_KITS[((rec.gk or 1) - 1) % #GK_KITS + 1]
  rec._team = {
    id = rec.id, name = rec.name, short = rec.short, isClub = true, continent = "Europe",
    tactic = Cfg.IDENTITY[rec.identity].tactic, formation = rec.formation,
    home = kits.home, away = kits.away, gkHome = gk, gkAway = GK_KITS[(rec.gk or 1) % #GK_KITS + 1],
    badge = { shape = rec.badge, c1 = rec.primary, c2 = rec.secondary },
    squad = squad, ratings = ratings, rating = Ratings.legacy(ratings),
  }
  return rec._team
end

function Clubs.refresh(rec) rec._team = nil; return Clubs.team(rec) end

-- AI clubs for both divisions: config order, strength spread inside each division's band.
function Clubs.generateAI(seed)
  local list, n = {}, Cfg.DIVISION_SIZE
  for i, d in ipairs(Cfg.AI_CLUBS) do
    local div = (i <= n) and 1 or 2
    local band = Cfg.TIER_BANDS[div]
    local k = (div == 1) and (i - 1) or (i - n - 1)
    local span = (div == 1) and (n - 1) or (n - 2)
    local tier = band[2] - (band[2] - band[1]) * (k / math.max(1, span))
    list[i] = Clubs.newRecord({
      id = Cfg.FIRST_CLUB_ID + i, name = d[1], short = d[2], primary = d[3], secondary = d[4], style = d[5],
      badge = d[6], identity = d[7], formation = Cfg.FORMATIONS[(i + (seed or 0)) % #Cfg.FORMATIONS + 1],
      stadium = "global_crown", tier = tier, gk = i % 3 + 1,
    })
    list[i].startDivision = div
  end
  return list
end

-- Random original club name.
function Clubs.randomName(rng)
  rng = rng or math.random
  local a, b, c = Cfg.NAME_A, Cfg.NAME_B, Cfg.NAME_C
  return a[rng(#a)] .. b[rng(#b)] .. " " .. c[rng(#c)]
end

return Clubs
