-- Stadium art regression (pure helpers only; no LÖVE): generated assets exist, crowd seating
-- respects clear zones and camera range, mood -> pose mapping, settings round-trip.
return function(check)
  local Art = require("src.presentation.stadium.stadium_art")
  local Env = require("src.data.environment")
  local Match = require("src.gameplay.match.match")

  -- Every stadium that ships a layout must ship all its layers + 3 previews.
  local need = { "north.png", "north_glow.png", "south.png", "west.png", "east.png", "snow.png",
    "preview_day.png", "preview_evening.png", "preview_night.png" }
  local withArt, missing = 0, {}
  for _, id in ipairs(Env.STADIUM_KEYS) do
    if Art.layout(id) then
      withArt = withArt + 1
      for _, f in ipairs(need) do
        local h = io.open("assets/stadiums/" .. id .. "/" .. f, "rb")
        if h then h:close() else missing[#missing + 1] = id .. "/" .. f end
      end
    end
  end
  check("stadium_art/assets: flagship has art and every layout ships all layers (" .. table.concat(missing, ",") .. ")",
    Art.layout("global_crown") ~= nil and withArt >= 1 and #missing == 0)

  -- Venue gating: art only for pro stadium venues; backyard/mountain keep the procedural look.
  check("stadium_art/applies: packed+empty yes, backyard/mountain/community no",
    Art.applies("global_crown", "packed_stadium") and Art.applies("global_crown", "empty_stadium")
    and not Art.applies("global_crown", "backyard") and not Art.applies("global_crown", "mountain")
    and not Art.applies("global_crown", "community") and not Art.applies("no_such_stadium", "packed_stadium"))

  -- Seating: no fans on the pitch, none inside clear zones (tunnel, dugouts, screens), none past camera reach.
  local L = Art.layout("global_crown")
  local fans = Art.seats(L, L.density, 42)
  local bad = 0
  for _, f in ipairs(fans) do
    if f.x >= 0 and f.x <= Match.W and f.y >= 0 and f.y <= Match.H then bad = bad + 1 end
    if f.side == "north" and f.y < -100 then bad = bad + 1 end
    if f.side == "south" and f.y > Match.H + 100 then bad = bad + 1 end
    for _, c in ipairs(L.clear or {}) do
      if c.side == f.side and f.x >= c.x0 and f.x <= c.x1 and f.y >= c.y0 and f.y <= c.y1 then bad = bad + 1 end
    end
  end
  check("stadium_art/seats: " .. #fans .. " fans, none on pitch/clear zones/out of camera reach", #fans > 2000 and bad == 0)
  check("stadium_art/seats: empty stadium has no crowd", #Art.seats(L, 0, 42) == 0)
  local again = Art.seats(L, L.density, 42)
  check("stadium_art/seats: deterministic per seed", #again == #fans and again[100].x == fans[100].x and again[100].team == fans[100].team)

  -- Ends belong to the teams' supporters (west = home, east = away).
  local west, east = { 0, 0, 0 }, { 0, 0, 0 }
  for _, f in ipairs(fans) do
    if f.side == "west" then west[f.team + 1] = west[f.team + 1] + 1 end
    if f.side == "east" then east[f.team + 1] = east[f.team + 1] + 1 end
  end
  check("stadium_art/allegiance: west end mostly home fans, east end mostly away fans",
    west[2] > west[3] * 3 and east[3] > east[2] * 3)

  -- Mood -> crowd set -> pose: home goal makes home fans celebrate and away fans slump.
  local home = { team = 1, phase = 0, excitable = 0.9, flag = false }
  local away = { team = 2, phase = 0, excitable = 0.9, flag = false }
  check("stadium_art/mood: goal moods map to home/away sets, attack to tension, else calm",
    Art.setForMood("home_goal") == "home" and Art.setForMood("opp_goal") == "away"
    and Art.setForMood("home_attack") == "tension" and Art.setForMood("idle") == "calm" and Art.setForMood(nil) == "calm")
  check("stadium_art/pose: scorer's fans celebrate, rivals slump",
    Art.pose(home, "home", 0) == "armsup" and Art.pose(away, "home", 0) == "slump" and Art.pose(away, "away", 1) == "armsup")
  local varied = {}
  for _, f in ipairs(fans) do varied[(Art.pose(f, "calm", 0))] = true end
  check("stadium_art/pose: calm crowd mixes idle variants and clappers", varied.idle and varied.idle2 and varied.clapA)

  -- Lighting / crowd detail are presentation-only settings with safe defaults.
  check("stadium_art/lighting: 3 lightings, unknown falls back to day",
    #Env.LIGHTING_KEYS == 3 and Env.getLighting("bogus").id == "day" and Art.previewPath("global_crown", "night"):match("preview_night"))
  check("stadium_art/crowd detail: defaults to auto, offers low (simplified) option",
    Env.crowdDetail == "auto" and Env.CROWD_DETAILS[#Env.CROWD_DETAILS] == "low")
  local roll = Env.randomCombo()
  check("stadium_art/random roll includes lighting", Env.LIGHTINGS[roll.lighting] ~= nil and Env.LIGHTING_KEYS[roll.lIdx] == roll.lighting)
end
