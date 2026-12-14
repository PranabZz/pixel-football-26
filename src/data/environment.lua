-- game/environment.lua — Pure-Lua Global Stadiums (7), Weathers (6) & Venues (6), surface physics & persistence.
-- Zero love.* dependencies in logic so it stays 100% headless-testable.
local Env = {}

Env.WEATHER_KEYS = { "sunny", "cloudy", "light_rain", "heavy_rain", "light_snow", "heavy_snow" }
Env.WEATHERS = {
  sunny = {
    id = "sunny", name = "SUNNY", short = "DRY PITCH", kind = "sunny", intensity = 0,
    desc = "Clear daylight, crisp grass and normal ball physics.",
    ballDrag = 1.00, ballBounce = 1.00, playerAccel = 1.00, playerTurn = 1.00, playerSpeed = 1.00,
    highVisBall = false, puddles = false, breath = false,
  },
  cloudy = {
    id = "cloudy", name = "CLOUDY", short = "COOL DRY", kind = "cloudy", intensity = 0,
    desc = "Overcast sky, cooler lighting and fast dry turf.",
    ballDrag = 0.98, ballBounce = 1.00, playerAccel = 1.00, playerTurn = 1.00, playerSpeed = 1.00,
    highVisBall = false, puddles = false, breath = false,
  },
  light_rain = {
    id = "light_rain", name = "LIGHT RAIN", short = "DAMP TURF", kind = "rain", intensity = 0.55,
    desc = "Gentle shower, slicker pass zip and subtle wet sheen.",
    ballDrag = 0.91, ballBounce = 0.93, playerAccel = 0.93, playerTurn = 0.91, playerSpeed = 0.98,
    highVisBall = false, puddles = true, breath = false,
  },
  heavy_rain = {
    id = "heavy_rain", name = "HEAVY RAIN", short = "WET SKID", kind = "rain", intensity = 1.00,
    desc = "Pouring rain, sideline puddles, skidding ball and slick turns.",
    ballDrag = 0.85, ballBounce = 0.87, playerAccel = 0.87, playerTurn = 0.84, playerSpeed = 0.95,
    highVisBall = false, puddles = true, breath = false,
  },
  light_snow = {
    id = "light_snow", name = "LIGHT SNOW", short = "FROSTED", kind = "snow", intensity = 0.55,
    desc = "Light flurries, frosted turf and high-vis winter ball.",
    ballDrag = 1.10, ballBounce = 0.86, playerAccel = 0.89, playerTurn = 0.89, playerSpeed = 0.95,
    highVisBall = true, puddles = false, breath = true,
  },
  heavy_snow = {
    id = "heavy_snow", name = "HEAVY SNOW", short = "HEAVY SNOW", kind = "snow", intensity = 1.00,
    desc = "Heavy snowfall, slower snow roll and high-vis winter ball.",
    ballDrag = 1.18, ballBounce = 0.78, playerAccel = 0.82, playerTurn = 0.82, playerSpeed = 0.92,
    highVisBall = true, puddles = false, breath = true,
  },
}
-- Backward-compatible aliases
Env.WEATHERS.rainy = Env.WEATHERS.heavy_rain
Env.WEATHERS.snow  = Env.WEATHERS.heavy_snow

Env.VENUE_KEYS = { "packed_stadium", "empty_stadium", "mountain", "basantapur", "backyard", "community" }
Env.VENUES = {
  packed_stadium = {
    id = "packed_stadium", name = "PACKED STADIUM", short = "STADIUM",
    desc = "Full international stadium, roaring crowd and floodlights.",
    crowdGain = 1.00, crowdReactions = true, hasTunnel = true, hasConfetti = true,
    ballDrag = 1.00, ballBounce = 1.00, surface = "grass",
  },
  empty_stadium = {
    id = "empty_stadium", name = "EMPTY STADIUM", short = "EMPTY",
    desc = "Professional stadium with empty stands and quiet echo.",
    crowdGain = 0.08, crowdReactions = false, hasTunnel = true, hasConfetti = false,
    ballDrag = 1.00, ballBounce = 1.00, surface = "grass",
  },
  mountain = {
    id = "mountain", name = "MOUNTAIN GROUND", short = "MOUNTAIN",
    desc = "Alpine mountain pitch framed by snow peaks and prayer flags.",
    crowdGain = 0.28, crowdReactions = true, hasTunnel = false, hasConfetti = false,
    ballDrag = 1.04, ballBounce = 0.96, surface = "mountain",
  },
  basantapur = {
    id = "basantapur", name = "STREET GROUND", short = "STREET",
    desc = "Heritage brick street football courtyard with pagoda roofs.",
    crowdGain = 0.36, crowdReactions = true, hasTunnel = false, hasConfetti = false,
    ballDrag = 0.92, ballBounce = 1.08, surface = "brick",
  },
  backyard = {
    id = "backyard", name = "BACKYARD", short = "BACKYARD",
    desc = "Informal neighborhood pitch behind a house with fences.",
    crowdGain = 0.12, crowdReactions = false, hasTunnel = false, hasConfetti = false,
    ballDrag = 1.05, ballBounce = 0.94, surface = "lawn",
  },
  community = {
    id = "community", name = "COMMUNITY PITCH", short = "COMMUNITY",
    desc = "Local town park ground with small bleachers and trees.",
    crowdGain = 0.32, crowdReactions = true, hasTunnel = false, hasConfetti = false,
    ballDrag = 1.02, ballBounce = 0.98, surface = "grass",
  },
}

-- 7 Original Global Fictional Stadiums across every continent
Env.STADIUM_KEYS = { "euro_arena", "sa_cauldron", "asia_dome", "africa_fortress", "na_coliseum", "oceania_park", "global_crown" }
Env.STADIUMS = {
  euro_arena      = { id = "euro_arena",      name = "ALPINE GRAND ARENA",    region = "EUROPE",        themeIdx = 1, grassA = "#3b9844", grassB = "#33893b", roof = "#131c2e", lights = true  },
  sa_cauldron     = { id = "sa_cauldron",     name = "ESTADIO SOL DEL SUR",   region = "SOUTH AMERICA", themeIdx = 3, grassA = "#569c3e", grassB = "#4c8e35", roof = "#2a1618", lights = false },
  asia_dome       = { id = "asia_dome",       name = "HIMALAYA NATIONAL BOWL",region = "ASIA",          themeIdx = 2, grassA = "#2f7f3c", grassB = "#277133", roof = "#0e1628", lights = true  },
  africa_fortress = { id = "africa_fortress", name = "SAVANNA UNITY STADIUM", region = "AFRICA",        themeIdx = 3, grassA = "#6d963a", grassB = "#608732", roof = "#2e1c14", lights = false },
  na_coliseum     = { id = "na_coliseum",     name = "LIBERTY METRO PARK",    region = "NORTH AMERICA", themeIdx = 1, grassA = "#349448", grassB = "#2c843e", roof = "#141d2e", lights = true  },
  oceania_park    = { id = "oceania_park",    name = "HARBOUR BREEZE OVAL",   region = "OCEANIA",       themeIdx = 1, grassA = "#3ca052", grassB = "#349048", roof = "#102430", lights = false },
  global_crown    = { id = "global_crown",    name = "WORLD CROWN ARENA",     region = "INTERNATIONAL", themeIdx = 2, grassA = "#2e8442", grassB = "#267438", roof = "#0b1120", lights = true  },
}

function Env.getWeather(id) return Env.WEATHERS[id] or Env.WEATHERS.sunny end
function Env.getVenue(id) return Env.VENUES[id] or Env.VENUES.packed_stadium end
function Env.getStadium(id) return Env.STADIUMS[id] or Env.STADIUMS.global_crown end

function Env.physics(weatherId, venueId)
  local w = Env.getWeather(weatherId)
  local v = Env.getVenue(venueId)
  return {
    ballDrag       = w.ballDrag * v.ballDrag,
    ballBounce     = w.ballBounce * v.ballBounce,
    playerAccel    = w.playerAccel,
    playerTurn     = w.playerTurn,
    playerSpeed    = w.playerSpeed,
    highVisBall    = w.highVisBall,
    crowdGain      = v.crowdGain,
    crowdReactions = v.crowdReactions,
  }
end

local SAVE_FILE = "env.cfg"

function Env.save(weatherId, venueId, stadiumId)
  if not (love and love.filesystem and love.filesystem.write) then return false end
  local w = Env.getWeather(weatherId).id
  local v = Env.getVenue(venueId).id
  local s = Env.getStadium(stadiumId).id
  return pcall(love.filesystem.write, SAVE_FILE, ("weather=%s\nvenue=%s\nstadium=%s\n"):format(w, v, s))
end

function Env.load()
  local w, v, s = "sunny", "packed_stadium", "global_crown"
  if love and love.filesystem and love.filesystem.read then
    local ok, body = pcall(love.filesystem.read, SAVE_FILE)
    if ok and body then
      for k, val in body:gmatch("([%w_]+)=([%w_]+)") do
        if k == "weather" and Env.WEATHERS[val] then w = Env.WEATHERS[val].id
        elseif k == "venue" and Env.VENUES[val] then v = val
        elseif k == "stadium" and Env.STADIUMS[val] then s = val end
      end
    end
  end
  return w, v, s
end

local WEATHER_WEIGHTS = {
  { "sunny", 28 }, { "cloudy", 20 }, { "light_rain", 18 },
  { "heavy_rain", 12 }, { "light_snow", 12 }, { "heavy_snow", 10 },
}
local VENUE_WEIGHTS = {
  { "packed_stadium", 42 }, { "mountain", 18 }, { "basantapur", 15 },
  { "community", 13 }, { "backyard", 7 }, { "empty_stadium", 5 },
}

local function pickWeighted(tbl)
  local total = 0
  for _, row in ipairs(tbl) do total = total + row[2] end
  local r = math.random() * total
  for _, row in ipairs(tbl) do
    r = r - row[2]
    if r <= 0 then return row[1] end
  end
  return tbl[1][1]
end

local function indexOf(list, val)
  for i, v in ipairs(list) do if v == val then return i end end
  return 1
end

-- Roll a fresh varied weather + venue + global stadium combo for every match (avoids repeating prev!)
function Env.randomCombo(prev)
  local w, v, s
  for _ = 1, 6 do
    w = pickWeighted(WEATHER_WEIGHTS)
    v = pickWeighted(VENUE_WEIGHTS)
    s = Env.STADIUM_KEYS[math.random(#Env.STADIUM_KEYS)]
    if not prev or w ~= prev.weather or v ~= prev.venue or s ~= prev.stadium then break end
  end
  return {
    weather = w, venue = v, stadium = s,
    wIdx = indexOf(Env.WEATHER_KEYS, w),
    vIdx = indexOf(Env.VENUE_KEYS, v),
    sIdx = indexOf(Env.STADIUM_KEYS, s),
  }
end

return Env
