-- ratings.lua — Team ratings computed from player records (never typed in by hand).
-- Squad order: 1..11 = starting XI, 12..16 = substitutes. Pure Lua.
local C = require("src.gameplay.players.attributes.catalog")
local R = {}

local function avg(t) if #t == 0 then return 0 end local s = 0 for _, v in ipairs(t) do s = s + v end return s / #t end
local function round(v) return math.floor(v + 0.5) end

-- players: array of records { position=, ovr=, attrs= } in squad order.
function R.team(players)
  local gk, def, mid, att, xi, bench, pace = {}, {}, {}, {}, {}, {}, {}
  for i, p in ipairs(players) do
    if i <= 11 then
      xi[#xi + 1] = p.ovr
      pace[#pace + 1] = ((p.attrs.speed or 50) + (p.attrs.acceleration or 50)) / 2
      local bucket = (p.position == "GK" and gk) or (p.position == "DEF" and def) or (p.position == "MID" and mid) or att
      bucket[#bucket + 1] = p.ovr
    else
      bench[#bench + 1] = p.ovr
    end
  end
  local r = {
    gk = round(avg(gk)), def = round(avg(def)), mid = round(avg(mid)), att = round(avg(att)),
    xi = round(avg(xi)), bench = round(avg(bench)), pace = round(avg(pace)),
  }
  local elite = 0
  for _, p in ipairs(players) do if p.ovr >= 82 then elite = elite + 1 end end
  r.elite = elite
  -- Overall leans on the XI; bench depth still matters over a tournament.
  r.ovr = round(avg(xi) * 0.85 + avg(bench) * 0.15)
  return r
end

-- Old 1..5 {spd, sht, def} summary used by cup simulation, HUD and legacy fallbacks.
function R.legacy(r)
  local function star(v) return C.clamp(round((v - 50) / 7), 1, 5) end
  return { spd = star((r.mid + r.pace) / 2), sht = star(r.att), def = star(r.def * 0.7 + r.gk * 0.3) }
end

return R
