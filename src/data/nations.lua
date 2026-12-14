-- game/nations.lua — Data-driven Global National Teams database (64 countries across all 6 continents).
-- Pure Lua (zero required love.* calls in data generation; Nations.drawFlag is a lightweight LÖVE helper).
-- Original fictional player identities & original kit designs (zero unlicensed trademarks or real likenesses).
local Attr = require("src.gameplay.players.attributes.attributes")
local Nations = {}

Nations.CONTINENTS = { "Europe", "South America", "Asia", "Africa", "North America", "Oceania" }

local function kit(j, j2, sh, so, style)
  return { jersey = j, jersey2 = j2, shorts = sh, socks = so, jerseyStyle = style or "plain" }
end

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

-- Regional fictional name pools (first & last names) for authentic cultural variety without real player likenesses
local NAME_POOLS = {
  Europe = {
    first = { "Lukas", "Mateo", "Hugo", "Marco", "Liam", "Tomas", "Niko", "Stefan", "Arthur", "Julian", "Milan", "Theo", "Henrik", "Oliver", "Victor", "Adrian" },
    last  = { "Vogel", "Moreau", "Rossi", "Bauer", "Silva", "Kovac", "Lind", "Novak", "Richter", "Mendes", "Berg", "Costa", "Keller", "Hansen", "Vidal", "Soren" },
  },
  ["South America"] = {
    first = { "Thiago", "Mateo", "Gabriel", "Lucas", "Rafael", "Diego", "Bruno", "Caio", "Enzo", "Felipe", "Joaquin", "Nicolas", "Renato", "Samuel", "Danilo", "Hector" },
    last  = { "Oliveira", "Rojas", "Mendoza", "Ferreira", "Vargas", "Pereira", "Salazar", "Almeida", "Castillo", "Morales", "Cardozo", "Duarte", "Ibarra", "Borges", "Gomes", "Paredes" },
  },
  Asia = {
    first = { "Kenji", "Min-Jun", "Aarav", "Rohan", "Haruto", "Ji-Hoon", "Suman", "Kiran", "Tariq", "Omar", "Reza", "Sora", "Nabin", "Arjun", "Yusuf", "Daiki" },
    last  = { "Tanaka", "Kim", "Thapa", "Sharma", "Sato", "Park", "Gurung", "Al-Mansoor", "Hosseini", "Watanabe", "Rai", "Lee", "Nasser", "Shrestha", "Suzuki", "Chhetri" },
  },
  Africa = {
    first = { "Youssef", "Ibrahima", "Kwame", "Chidi", "Tarek", "Moussa", "Samuel", "Amadou", "Kofi", "Idrissa", "Karim", "Bamba", "Nabil", "Ousmane", "Sadio", "Tunde" },
    last  = { "Diallo", "Mensah", "Okafor", "Benali", "Traore", "Kouyate", "Hassan", "Ndiaye", "Boateng", "Camara", "Zaki", "Keita", "Bello", "Toure", "Fofana", "Sarr" },
  },
  ["North America"] = {
    first = { "Tyler", "Carlos", "Devon", "Mateo", "Jordan", "Luis", "Caleb", "Miguel", "Ethan", "Andre", "Javier", "Noah", "Raul", "Marcus", "Hector", "Dylan" },
    last  = { "Brooks", "Ramirez", "Carter", "Herrera", "Walker", "Cruz", "Miller", "Ortega", "Reid", "Vega", "Grant", "Delgado", "Cole", "Navarro", "Hayes", "Pineda" },
  },
  Oceania = {
    first = { "Callum", "Liam", "Tama", "Jack", "Rory", "Kahu", "Lachlan", "Sam", "Mika", "Finn", "Tane", "Owen", "Kieran", "Noah", "Aidan", "Jono" },
    last  = { "Fraser", "Wilson", "Rangi", "Thomson", "Reid", "Kauri", "bell", "McLeod", "Tui", "Stewart", "Vaka", "Murray", "Scott", "Boyd", "Kerr", "Nolan" },
  },
}

local NUMS = { 1, 2, 4, 5, 3, 6, 8, 7, 11, 9, 10, 13, 14, 15, 16, 19 }
local ROLES = { "GK", "DEF", "DEF", "DEF", "DEF", "MID", "MID", "MID", "MID", "FWD", "FWD", "GK", "DEF", "DEF", "MID", "FWD" }

local function buildSquad(seed, continent, r)
  local pool = NAME_POOLS[continent] or NAME_POOLS.Europe
  local list = {}
  local function jitter(i, off) return ((seed * 19 + i * 29 + off * 11) % 13) - 6 end
  for i = 1, 16 do
    local role = ROLES[i]
    local fn = pool.first[((seed * 3 + i * 5) % #pool.first) + 1]
    local ln = pool.last[((seed * 7 + i * 11) % #pool.last) + 1]
    local name = fn .. " " .. ln:sub(1, 1):upper() .. ln:sub(2)
    local pwr = (i == 7) and "tiki_taka" or ((i == 10) and "power_shot" or nil)
    local p = { name = name, num = NUMS[i], role = role, powerup = pwr }
    if role == "GK" then
      p.div = clamp(64 + r.def * 5 + jitter(i, 1), 60, 96)
      p.pas = clamp(60 + r.spd * 4 + jitter(i, 2), 58, 92)
    elseif role == "DEF" then
      p.def = clamp(66 + r.def * 5 + jitter(i, 1), 60, 96)
      p.pas = clamp(62 + r.spd * 3 + jitter(i, 2), 58, 90)
      p.sht = clamp(54 + r.sht * 3 + jitter(i, 3), 50, 82)
    elseif role == "MID" then
      p.pas = clamp(68 + r.spd * 4 + jitter(i, 1), 62, 96)
      p.def = clamp(62 + r.def * 4 + jitter(i, 2), 58, 90)
      p.sht = clamp(62 + r.sht * 4 + jitter(i, 3), 58, 92)
    else
      p.sht = clamp(68 + r.sht * 5 + jitter(i, 1), 62, 96)
      p.pas = clamp(63 + r.spd * 3 + jitter(i, 2), 58, 90)
      p.def = clamp(52 + r.def * 2 + jitter(i, 3), 48, 78)
    end
    p.attrs = Attr.generate(role, r, seed * 37 + i, i)
    p.spd = (i <= 11) and (82 + 3.8 * r.spd) or clamp(80 + r.spd * 3 + jitter(i, 4), 76, 98)
    p.ovr = math.floor(((p.spd or 80) + (p.pas or 65) + (p.def or 65) + (p.sht or 65) + (p.div or 65)) / 5)
    list[i] = p
  end
  return list
end

local GK_PALETTES = {
  { jersey="#a8ff24", jersey2="#111827", shorts="#111827", socks="#a8ff24", jerseyStyle="plain" },
  { jersey="#ff62b4", jersey2="#ffffff", shorts="#171923", socks="#ff62b4", jerseyStyle="stripe" },
  { jersey="#08d5ef", jersey2="#102a43", shorts="#102a43", socks="#08d5ef", jerseyStyle="plain" },
  { jersey="#ff8a18", jersey2="#21150b", shorts="#21150b", socks="#ff8a18", jerseyStyle="stripe" },
  { jersey="#782bda", jersey2="#f5c518", shorts="#171923", socks="#782bda", jerseyStyle="hoops" },
  { jersey="#f5d400", jersey2="#152238", shorts="#152238", socks="#f5d400", jerseyStyle="plain" },
}

-- Compact data-driven definitions:
-- { name, short, continent, tactic, formation, spd, sht, def, homeKit, awayKit, flag={dir, c1, c2, c3} }
local RAW = {
  -- EUROPE (20)
  { "France",       "FRA", "Europe", "counter",    "4-2-3-1", 5, 5, 4, kit("#1d4ed8","#ffffff","#ffffff","#dc2626","plain"),   kit("#ffffff","#1d4ed8","#1d4ed8","#ffffff","stripe"), { "v", "#1d4ed8", "#ffffff", "#dc2626" } },
  { "Spain",        "ESP", "Europe", "tiki_taka",  "4-3-3",   4, 5, 4, kit("#dc2626","#facc15","#1e3a8a","#dc2626","plain"),   kit("#facc15","#dc2626","#dc2626","#facc15","sleeves"),{ "h", "#dc2626", "#facc15", "#dc2626" } },
  { "Germany",      "GER", "Europe", "gegenpress", "4-2-3-1", 4, 5, 4, kit("#f8fafc","#111827","#111827","#f8fafc","stripe"),  kit("#111827","#facc15","#111827","#111827","plain"),  { "h", "#111827", "#dc2626", "#facc15" } },
  { "England",      "ENG", "Europe", "counter",    "4-2-3-1", 4, 5, 4, kit("#f8fafc","#1d4ed8","#1e3a8a","#f8fafc","plain"),   kit("#dc2626","#f8fafc","#dc2626","#dc2626","sleeves"),{ "cross", "#ffffff", "#dc2626", "#dc2626" } },
  { "Portugal",     "POR", "Europe", "tiki_taka",  "4-3-3",   5, 5, 4, kit("#b91c1c","#15803d","#15803d","#b91c1c","plain"),   kit("#f8fafc","#1e3a8a","#1e3a8a","#f8fafc","hoops"),  { "v", "#15803d", "#b91c1c", "#facc15" } },
  { "Italy",        "ITA", "Europe", "park_bus",   "3-5-2",   4, 4, 5, kit("#2563eb","#ffffff","#ffffff","#2563eb","plain"),   kit("#ffffff","#2563eb","#2563eb","#ffffff","stripe"), { "v", "#16a34a", "#ffffff", "#dc2626" } },
  { "Netherlands",  "NED", "Europe", "gegenpress", "4-3-3",   4, 4, 4, kit("#f97316","#111827","#111827","#f97316","plain"),   kit("#1e3a8a","#f97316","#1e3a8a","#f97316","sleeves"),{ "h", "#dc2626", "#ffffff", "#1d4ed8" } },
  { "Belgium",      "BEL", "Europe", "counter",    "4-3-3",   4, 4, 4, kit("#b91c1c","#facc15","#111827","#b91c1c","plain"),   kit("#38bdf8","#ffffff","#1e293b","#38bdf8","plain"),  { "v", "#111827", "#facc15", "#dc2626" } },
  { "Croatia",      "CRO", "Europe", "tiki_taka",  "4-3-3",   4, 4, 4, kit("#dc2626","#ffffff","#ffffff","#1d4ed8","hoops"),   kit("#1e3a8a","#dc2626","#1e3a8a","#1e3a8a","stripe"), { "h", "#dc2626", "#ffffff", "#1d4ed8" } },
  { "Switzerland",  "SUI", "Europe", "park_bus",   "3-4-3",   4, 3, 4, kit("#dc2626","#ffffff","#ffffff","#dc2626","plain"),   kit("#ffffff","#dc2626","#dc2626","#ffffff","plain"),  { "cross", "#dc2626", "#ffffff", "#ffffff" } },
  { "Denmark",      "DEN", "Europe", "gegenpress", "4-3-3",   4, 4, 4, kit("#dc2626","#ffffff","#ffffff","#dc2626","sleeves"), kit("#ffffff","#dc2626","#dc2626","#ffffff","plain"),  { "cross", "#dc2626", "#ffffff", "#ffffff" } },
  { "Austria",      "AUT", "Europe", "gegenpress", "4-2-3-1", 4, 4, 3, kit("#dc2626","#ffffff","#ffffff","#dc2626","plain"),   kit("#111827","#38bdf8","#111827","#111827","plain"),  { "h", "#dc2626", "#ffffff", "#dc2626" } },
  { "Sweden",       "SWE", "Europe", "long_ball",  "4-4-2",   4, 4, 3, kit("#facc15","#1d4ed8","#1d4ed8","#facc15","plain"),   kit("#1e3a8a","#facc15","#1e3a8a","#1e3a8a","stripe"), { "cross", "#1d4ed8", "#facc15", "#facc15" } },
  { "Norway",       "NOR", "Europe", "long_ball",  "4-4-2",   4, 5, 3, kit("#dc2626","#1d4ed8","#ffffff","#1d4ed8","plain"),   kit("#ffffff","#1d4ed8","#1d4ed8","#ffffff","stripe"), { "cross", "#dc2626", "#1d4ed8", "#ffffff" } },
  { "Poland",       "POL", "Europe", "counter",    "3-5-2",   3, 4, 4, kit("#f8fafc","#dc2626","#dc2626","#f8fafc","plain"),   kit("#dc2626","#f8fafc","#f8fafc","#dc2626","plain"),  { "h", "#ffffff", "#ffffff", "#dc2626" } },
  { "Turkey",       "TUR", "Europe", "gegenpress", "4-2-3-1", 4, 4, 3, kit("#dc2626","#ffffff","#dc2626","#dc2626","hoops"),   kit("#ffffff","#dc2626","#ffffff","#dc2626","plain"),  { "h", "#dc2626", "#dc2626", "#dc2626" } },
  { "Serbia",       "SRB", "Europe", "long_ball",  "3-5-2",   3, 4, 4, kit("#b91c1c","#facc15","#1e3a8a","#b91c1c","plain"),   kit("#ffffff","#1d4ed8","#1d4ed8","#ffffff","plain"),  { "h", "#dc2626", "#1d4ed8", "#ffffff" } },
  { "Ukraine",      "UKR", "Europe", "counter",    "4-1-4-1", 4, 4, 3, kit("#facc15","#1d4ed8","#facc15","#facc15","plain"),   kit("#1d4ed8","#facc15","#1d4ed8","#1d4ed8","plain"),  { "h", "#2563eb", "#2563eb", "#facc15" } },
  { "Scotland",     "SCO", "Europe", "long_ball",  "5-4-1",   3, 3, 4, kit("#1e3a8a","#ffffff","#ffffff","#1e3a8a","plain"),   kit("#f8fafc","#1e3a8a","#1e3a8a","#f8fafc","hoops"),  { "cross", "#1d4ed8", "#ffffff", "#ffffff" } },
  { "Czechia",      "CZE", "Europe", "gegenpress", "4-4-2",   3, 3, 4, kit("#dc2626","#1d4ed8","#1d4ed8","#dc2626","plain"),   kit("#ffffff","#dc2626","#1d4ed8","#ffffff","plain"),  { "h", "#ffffff", "#dc2626", "#1d4ed8" } },

  -- SOUTH AMERICA (10)
  { "Brazil",       "BRA", "South America", "tiki_taka",  "4-3-3",   5, 5, 4, kit("#facc15","#16a34a","#1d4ed8","#ffffff","plain"),   kit("#1d4ed8","#facc15","#ffffff","#1d4ed8","plain"),  { "h", "#16a34a", "#facc15", "#16a34a" } },
  { "Argentina",    "ARG", "South America", "tiki_taka",  "4-3-3",   5, 5, 5, kit("#60a5fa","#ffffff","#111827","#ffffff","stripe"),  kit("#1e3a8a","#60a5fa","#1e3a8a","#1e3a8a","plain"),  { "h", "#60a5fa", "#ffffff", "#60a5fa" } },
  { "Uruguay",      "URU", "South America", "gegenpress", "4-3-3",   4, 5, 4, kit("#38bdf8","#111827","#111827","#111827","plain"),   kit("#ffffff","#38bdf8","#38bdf8","#ffffff","plain"),  { "h", "#ffffff", "#38bdf8", "#ffffff" } },
  { "Colombia",     "COL", "South America", "counter",    "4-2-3-1", 5, 4, 4, kit("#facc15","#1d4ed8","#1d4ed8","#dc2626","plain"),   kit("#111827","#f97316","#111827","#111827","plain"),  { "h", "#facc15", "#1d4ed8", "#dc2626" } },
  { "Ecuador",      "ECU", "South America", "gegenpress", "4-4-2",   5, 4, 4, kit("#facc15","#1e3a8a","#1e3a8a","#dc2626","stripe"),  kit("#1e3a8a","#facc15","#1e3a8a","#1e3a8a","plain"),  { "h", "#facc15", "#1d4ed8", "#dc2626" } },
  { "Chile",        "CHI", "South America", "gegenpress", "4-3-3",   4, 4, 3, kit("#dc2626","#ffffff","#1d4ed8","#ffffff","plain"),   kit("#ffffff","#dc2626","#1d4ed8","#ffffff","plain"),  { "h", "#ffffff", "#dc2626", "#1d4ed8" } },
  { "Paraguay",     "PAR", "South America", "park_bus",   "4-4-2",   3, 3, 4, kit("#dc2626","#ffffff","#1d4ed8","#1d4ed8","stripe"),  kit("#1e3a8a","#ffffff","#1e3a8a","#1e3a8a","plain"),  { "h", "#dc2626", "#ffffff", "#1d4ed8" } },
  { "Peru",         "PER", "South America", "counter",    "4-2-3-1", 4, 3, 3, kit("#ffffff","#dc2626","#ffffff","#ffffff","stripe"),  kit("#dc2626","#ffffff","#dc2626","#dc2626","plain"),  { "v", "#dc2626", "#ffffff", "#dc2626" } },
  { "Venezuela",    "VEN", "South America", "counter",    "4-4-2",   4, 3, 3, kit("#7f1d1d","#facc15","#7f1d1d","#7f1d1d","plain"),   kit("#ffffff","#7f1d1d","#7f1d1d","#ffffff","plain"),  { "h", "#facc15", "#1d4ed8", "#dc2626" } },
  { "Bolivia",      "BOL", "South America", "long_ball",  "5-4-1",   3, 3, 3, kit("#15803d","#facc15","#15803d","#15803d","plain"),   kit("#ffffff","#15803d","#15803d","#ffffff","plain"),  { "h", "#dc2626", "#facc15", "#16a34a" } },

  -- ASIA (14)
  { "Japan",        "JPN", "Asia", "tiki_taka",  "4-2-3-1", 5, 4, 4, kit("#1d4ed8","#ffffff","#1e3a8a","#1d4ed8","plain"),   kit("#ffffff","#dc2626","#1e3a8a","#ffffff","plain"),  { "h", "#ffffff", "#dc2626", "#ffffff" } },
  { "South Korea",  "KOR", "Asia", "gegenpress", "4-2-3-1", 5, 4, 4, kit("#dc2626","#111827","#111827","#dc2626","plain"),   kit("#111827","#dc2626","#111827","#111827","plain"),  { "h", "#ffffff", "#dc2626", "#1d4ed8" } },
  { "Nepal",        "NEP", "Asia", "gegenpress", "4-3-3",   4, 4, 3, kit("#dc143c","#003893","#003893","#dc143c","plain"),   kit("#003893","#ffffff","#003893","#dc143c","stripe"), { "h", "#dc143c", "#003893", "#dc143c" } },
  { "India",        "IND", "Asia", "counter",    "4-2-3-1", 4, 3, 3, kit("#2563eb","#f97316","#2563eb","#2563eb","plain"),   kit("#ffffff","#f97316","#16a34a","#ffffff","plain"),  { "h", "#f97316", "#ffffff", "#16a34a" } },
  { "Australia",    "AUS", "Asia", "long_ball",  "4-4-2",   4, 4, 4, kit("#facc15","#15803d","#15803d","#facc15","plain"),   kit("#15803d","#facc15","#15803d","#15803d","plain"),  { "h", "#1e3a8a", "#ffffff", "#dc2626" } },
  { "Iran",         "IRN", "Asia", "park_bus",   "4-4-2",   4, 4, 4, kit("#ffffff","#16a34a","#ffffff","#dc2626","plain"),   kit("#dc2626","#ffffff","#dc2626","#dc2626","plain"),  { "h", "#16a34a", "#ffffff", "#dc2626" } },
  { "Saudi Arabia", "KSA", "Asia", "tiki_taka",  "4-3-3",   4, 3, 4, kit("#15803d","#ffffff","#15803d","#15803d","plain"),   kit("#ffffff","#15803d","#15803d","#ffffff","plain"),  { "h", "#15803d", "#ffffff", "#15803d" } },
  { "Qatar",        "QAT", "Asia", "counter",    "3-5-2",   4, 4, 3, kit("#7f1d1d","#ffffff","#7f1d1d","#7f1d1d","plain"),   kit("#ffffff","#7f1d1d","#7f1d1d","#ffffff","plain"),  { "v", "#ffffff", "#7f1d1d", "#7f1d1d" } },
  { "Uzbekistan",   "UZB", "Asia", "counter",    "4-2-3-1", 4, 3, 4, kit("#ffffff","#0284c7","#ffffff","#0284c7","plain"),   kit("#0284c7","#ffffff","#0284c7","#0284c7","plain"),  { "h", "#0284c7", "#ffffff", "#16a34a" } },
  { "Iraq",         "IRQ", "Asia", "long_ball",  "4-4-2",   3, 4, 3, kit("#16a34a","#ffffff","#16a34a","#16a34a","plain"),   kit("#ffffff","#16a34a","#16a34a","#ffffff","plain"),  { "h", "#dc2626", "#ffffff", "#111827" } },
  { "China",        "CHN", "Asia", "park_bus",   "4-4-2",   3, 3, 3, kit("#dc2626","#facc15","#dc2626","#dc2626","plain"),   kit("#ffffff","#dc2626","#dc2626","#ffffff","plain"),  { "h", "#dc2626", "#facc15", "#dc2626" } },
  { "Thailand",     "THA", "Asia", "tiki_taka",  "4-3-3",   4, 3, 3, kit("#1d4ed8","#dc2626","#1d4ed8","#1d4ed8","plain"),   kit("#dc2626","#ffffff","#dc2626","#dc2626","plain"),  { "h", "#dc2626", "#ffffff", "#1e3a8a" } },
  { "Vietnam",      "VIE", "Asia", "counter",    "5-4-1",   4, 3, 3, kit("#dc2626","#facc15","#dc2626","#dc2626","plain"),   kit("#ffffff","#dc2626","#dc2626","#ffffff","plain"),  { "h", "#dc2626", "#facc15", "#dc2626" } },
  { "Indonesia",    "IDN", "Asia", "gegenpress", "3-4-3",   4, 3, 3, kit("#dc2626","#ffffff","#ffffff","#dc2626","plain"),   kit("#ffffff","#dc2626","#dc2626","#ffffff","plain"),  { "h", "#dc2626", "#dc2626", "#ffffff" } },

  -- AFRICA (10)
  { "Morocco",      "MAR", "Africa", "park_bus",   "4-1-4-1", 5, 4, 5, kit("#b91c1c","#15803d","#15803d","#b91c1c","plain"),   kit("#ffffff","#b91c1c","#ffffff","#b91c1c","plain"),  { "h", "#b91c1c", "#15803d", "#b91c1c" } },
  { "Senegal",      "SEN", "Africa", "gegenpress", "4-3-3",   5, 4, 4, kit("#ffffff","#16a34a","#ffffff","#16a34a","plain"),   kit("#15803d","#facc15","#15803d","#15803d","plain"),  { "v", "#16a34a", "#facc15", "#dc2626" } },
  { "Nigeria",      "NGA", "Africa", "counter",    "4-2-3-1", 5, 5, 4, kit("#16a34a","#ffffff","#ffffff","#16a34a","stripe"),  kit("#14532d","#a3e635","#14532d","#14532d","plain"),  { "v", "#16a34a", "#ffffff", "#16a34a" } },
  { "Egypt",        "EGY", "Africa", "counter",    "4-3-3",   4, 5, 4, kit("#dc2626","#111827","#ffffff","#111827","plain"),   kit("#ffffff","#111827","#111827","#ffffff","plain"),  { "h", "#dc2626", "#ffffff", "#111827" } },
  { "Ghana",        "GHA", "Africa", "gegenpress", "4-2-3-1", 5, 4, 3, kit("#ffffff","#111827","#ffffff","#111827","plain"),   kit("#dc2626","#facc15","#dc2626","#dc2626","plain"),  { "h", "#dc2626", "#facc15", "#16a34a" } },
  { "Ivory Coast",  "CIV", "Africa", "gegenpress", "4-3-3",   5, 4, 4, kit("#f97316","#16a34a","#f97316","#f97316","plain"),   kit("#ffffff","#f97316","#16a34a","#ffffff","plain"),  { "v", "#f97316", "#ffffff", "#16a34a" } },
  { "Cameroon",     "CMR", "Africa", "long_ball",  "4-3-3",   4, 4, 4, kit("#15803d","#dc2626","#dc2626","#facc15","plain"),   kit("#ffffff","#15803d","#15803d","#ffffff","plain"),  { "v", "#16a34a", "#dc2626", "#facc15" } },
  { "Algeria",      "ALG", "Africa", "tiki_taka",  "4-3-3",   4, 4, 4, kit("#ffffff","#16a34a","#ffffff","#16a34a","plain"),   kit("#16a34a","#ffffff","#16a34a","#16a34a","plain"),  { "v", "#16a34a", "#ffffff", "#dc2626" } },
  { "Tunisia",      "TUN", "Africa", "park_bus",   "5-4-1",   3, 3, 4, kit("#dc2626","#ffffff","#dc2626","#dc2626","plain"),   kit("#ffffff","#dc2626","#ffffff","#dc2626","plain"),  { "h", "#dc2626", "#ffffff", "#dc2626" } },
  { "South Africa", "RSA", "Africa", "counter",    "4-2-3-1", 4, 3, 3, kit("#facc15","#15803d","#15803d","#facc15","plain"),   kit("#15803d","#facc15","#15803d","#15803d","plain"),  { "h", "#dc2626", "#16a34a", "#1d4ed8" } },

  -- NORTH AMERICA (6)
  { "USA",          "USA", "North America", "gegenpress", "4-3-3",   5, 4, 4, kit("#f8fafc","#1d4ed8","#1d4ed8","#f8fafc","plain"),   kit("#1e3a8a","#dc2626","#1e3a8a","#1e3a8a","hoops"),  { "h", "#dc2626", "#ffffff", "#1d4ed8" } },
  { "Mexico",       "MEX", "North America", "gegenpress", "4-3-3",   4, 4, 4, kit("#15803d","#dc2626","#ffffff","#dc2626","plain"),   kit("#f8fafc","#7f1d1d","#15803d","#f8fafc","plain"),  { "v", "#15803d", "#ffffff", "#dc2626" } },
  { "Canada",       "CAN", "North America", "counter",    "4-4-2",   5, 4, 3, kit("#dc2626","#ffffff","#dc2626","#dc2626","plain"),   kit("#ffffff","#dc2626","#ffffff","#dc2626","plain"),  { "v", "#dc2626", "#ffffff", "#dc2626" } },
  { "Costa Rica",   "CRC", "North America", "park_bus",   "5-4-1",   3, 3, 4, kit("#dc2626","#1d4ed8","#1d4ed8","#ffffff","plain"),   kit("#ffffff","#1d4ed8","#1d4ed8","#ffffff","plain"),  { "h", "#1d4ed8", "#dc2626", "#1d4ed8" } },
  { "Jamaica",      "JAM", "North America", "counter",    "4-4-2",   5, 3, 3, kit("#facc15","#111827","#111827","#facc15","plain"),   kit("#111827","#16a34a","#111827","#111827","plain"),  { "h", "#16a34a", "#facc15", "#111827" } },
  { "Panama",       "PAN", "North America", "park_bus",   "5-4-1",   4, 3, 4, kit("#dc2626","#ffffff","#dc2626","#dc2626","plain"),   kit("#ffffff","#1d4ed8","#1d4ed8","#ffffff","plain"),  { "h", "#ffffff", "#dc2626", "#1d4ed8" } },

  -- OCEANIA (4)
  { "New Zealand",  "NZL", "Oceania", "long_ball",  "4-4-2",   4, 3, 4, kit("#f8fafc","#111827","#f8fafc","#f8fafc","plain"),   kit("#111827","#f8fafc","#111827","#111827","plain"),  { "h", "#1e3a8a", "#dc2626", "#1e3a8a" } },
  { "Fiji",         "FIJ", "Oceania", "counter",    "4-4-2",   4, 3, 2, kit("#ffffff","#111827","#111827","#ffffff","plain"),   kit("#38bdf8","#ffffff","#111827","#38bdf8","plain"),  { "h", "#38bdf8", "#38bdf8", "#dc2626" } },
  { "Tahiti",       "TAH", "Oceania", "counter",    "4-3-3",   3, 3, 2, kit("#dc2626","#ffffff","#dc2626","#dc2626","plain"),   kit("#ffffff","#dc2626","#dc2626","#ffffff","plain"),  { "h", "#dc2626", "#ffffff", "#dc2626" } },
  { "Papua NG",     "PNG", "Oceania", "long_ball",  "4-4-2",   3, 2, 3, kit("#dc2626","#111827","#111827","#facc15","plain"),   kit("#facc15","#111827","#111827","#facc15","plain"),  { "h", "#111827", "#dc2626", "#facc15" } },
}

Nations.list = {}
Nations.byIdMap = {}

for i, d in ipairs(RAW) do
  local id = 100 + i
  local r = { spd = d[6], sht = d[7], def = d[8] }
  local homeGK = ((i - 1) % #GK_PALETTES) + 1
  local awayGK = (homeGK % #GK_PALETTES) + 1
  local t = {
    id = id,
    name = d[1],
    short = d[2],
    continent = d[3],
    tactic = d[4],
    formation = d[5],
    rating = r,
    home = d[9],
    away = d[10],
    gkHome = GK_PALETTES[homeGK],
    gkAway = GK_PALETTES[awayGK],
    flag = d[11],
    squad = buildSquad(id, d[3], r),
    isNation = true,
  }
  Nations.list[i] = t
  Nations.byIdMap[id] = t
end

function Nations.all() return Nations.list end
function Nations.byId(id) return Nations.byIdMap[id] end

function Nations.byContinent(cont)
  if not cont or cont == "All" then return Nations.list end
  local out = {}
  for _, t in ipairs(Nations.list) do
    if t.continent == cont then out[#out + 1] = t end
  end
  return out
end

local function hexCol(hex)
  hex = (hex or "#ffffff"):gsub("#", "")
  return { tonumber(hex:sub(1,2), 16)/255, tonumber(hex:sub(3,4), 16)/255, tonumber(hex:sub(5,6), 16)/255, 1 }
end

-- Crisp 16-bit pixel flag renderer for menus & scoreboards (LÖVE only)
function Nations.drawFlag(team, x, y, w, h)
  if not (love and love.graphics) then return end
  local fl = team and team.flag
  if not fl then
    local c1 = hexCol(team and team.home and team.home.jersey or "#2563eb")
    love.graphics.setColor(c1); love.graphics.rectangle("fill", x, y, w, h)
    return
  end
  local dir, c1, c2, c3 = fl[1], hexCol(fl[2]), hexCol(fl[3]), hexCol(fl[4])
  if dir == "v" then
    local w1 = math.floor(w / 3)
    love.graphics.setColor(c1); love.graphics.rectangle("fill", x, y, w1, h)
    love.graphics.setColor(c2); love.graphics.rectangle("fill", x + w1, y, w - w1 * 2, h)
    love.graphics.setColor(c3); love.graphics.rectangle("fill", x + w - w1, y, w1, h)
  elseif dir == "cross" then
    love.graphics.setColor(c1); love.graphics.rectangle("fill", x, y, w, h)
    local cw = math.max(2, math.floor(h * 0.28))
    love.graphics.setColor(c2)
    love.graphics.rectangle("fill", x, y + math.floor((h - cw) / 2), w, cw)
    love.graphics.rectangle("fill", x + math.floor(w * 0.36), y, cw, h)
  else -- horizontal tricolor
    local h1 = math.floor(h / 3)
    love.graphics.setColor(c1); love.graphics.rectangle("fill", x, y, w, h1)
    love.graphics.setColor(c2); love.graphics.rectangle("fill", x, y + h1, w, h - h1 * 2)
    love.graphics.setColor(c3); love.graphics.rectangle("fill", x, y + h - h1, w, h1)
  end
  love.graphics.setColor(0.05, 0.08, 0.14, 0.85)
  love.graphics.rectangle("line", x, y, w, h)
  love.graphics.setColor(1, 1, 1, 1)
end

return Nations
