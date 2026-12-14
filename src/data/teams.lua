-- 8 original Nepali-inspired fictional clubs (no copyrighted names).
-- Per-player stats (60..95):
--   Outfield: pas (passing), def (defending), sht (shooting)
--   GK:       div (diving),  pas (passing)
-- Powerups: 2 star players per team ("power_shot" | "tiki_taka" | "time_warp")
local Attr = require("src.gameplay.players.attributes.attributes")
local function kit(j, j2, sh, so, style)
  return { jersey = j, jersey2 = j2, shorts = sh, socks = so, jerseyStyle = style }
end

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

local NUM_SETS = {
  { 1, 2, 4, 5, 3, 6, 8, 7, 11, 9, 10 },
  { 1, 2, 4, 6, 3, 5, 8, 14, 7, 9, 10 },
  { 1, 2, 5, 4, 3, 6, 8, 17, 11, 9, 10 },
  { 1, 2, 4, 5, 12, 6, 8, 16, 7, 9, 10 },
  { 1, 2, 4, 5, 3, 6, 14, 8, 11, 19, 10 },
  { 1, 2, 5, 4, 3, 6, 8, 18, 7, 9, 10 },
  { 1, 2, 4, 5, 3, 6, 8, 21, 11, 9, 10 },
  { 1, 2, 4, 5, 3, 6, 8, 23, 7, 9, 10 },
}

local function squad(seed, r, names, powerSlots)
  local list = {}
  local nums = NUM_SETS[((seed - 1) % #NUM_SETS) + 1]
  local roles = { "GK", "DEF", "DEF", "DEF", "DEF", "MID", "MID", "MID", "MID", "FWD", "FWD",
    "GK", "DEF", "DEF", "MID", "FWD" }
  local function jitter(i, off) return ((seed * 17 + i * 31 + off * 13) % 13) - 6 end
  for i = 1, 16 do
    local role = roles[i]
    local name = names[i] or (names[1]:match("^%S+") .. " Reserve " .. (i - 11))
    local p = { name = name, num = nums[i] or (30 + i - 12), role = role, powerup = powerSlots[i] }
    if role == "GK" then
      p.div = clamp(66 + r.def * 5 + jitter(i, 1), 62, 95)
      p.pas = clamp(62 + r.spd * 4 + jitter(i, 2), 60, 92)
    elseif role == "DEF" then
      p.def = clamp(68 + r.def * 5 + jitter(i, 1), 64, 95)
      p.pas = clamp(64 + r.spd * 3 + jitter(i, 2), 60, 90)
      p.sht = clamp(56 + r.sht * 3 + jitter(i, 3), 52, 82)
    elseif role == "MID" then
      p.pas = clamp(70 + r.spd * 4 + jitter(i, 1), 66, 95)
      p.def = clamp(64 + r.def * 4 + jitter(i, 2), 60, 90)
      p.sht = clamp(64 + r.sht * 4 + jitter(i, 3), 60, 92)
    else -- FWD
      p.sht = clamp(70 + r.sht * 5 + jitter(i, 1), 66, 96)
      p.pas = clamp(65 + r.spd * 3 + jitter(i, 2), 60, 90)
      p.def = clamp(54 + r.def * 2 + jitter(i, 3), 50, 78)
    end
    p.attrs = Attr.generate(role, r, seed * 31 + i, i)
    p.spd = (i <= 11) and (84 + 3.6 * r.spd) or clamp(82 + r.spd * 3 + jitter(i, 4), 80, 99)
    p.ovr = math.floor(((p.spd or 80) + (p.pas or 65) + (p.def or 65) + (p.sht or 65) + (p.div or 65)) / 5)
    list[i] = p
  end
  return list
end

local teams = {
  { id=1, name="Kathmandu Gorkhas", short="KTM", tactic="gegenpress", formation="4-3-3", rating={spd=4,sht=4,def=3},
    home=kit("#d62828","#f2f2f2","#f2f2f2","#d62828","plain"),  away=kit("#f2f2f2","#d62828","#d62828","#f2f2f2","stripe"),
    squad=squad(1, {spd=4,sht=4,def=3},
      { "Bishal Magar", "Suman Thapa", "Rabin Rai", "Deepak Shrestha", "Nabin Karki",
        "Anil Tamang", "Prakash Gurung", "Suraj Adhikari", "Kiran Lama", "Rohit Basnet", "Dipendra KC" },
      { [7] = "tiki_taka", [10] = "power_shot" }) },
  { id=2, name="Pokhara Lakesiders", short="PKR", tactic="park_bus", formation="5-4-1", rating={spd=3,sht=3,def=5},
    home=kit("#2b5fd9","#f2f2f2","#1d3557","#2b5fd9","stripe"), away=kit("#f2f2f2","#2b5fd9","#2b5fd9","#f2f2f2","hoops"),
    squad=squad(2, {spd=3,sht=3,def=5},
      { "Sagar Pun", "Kamal Gurung", "Bikram Rana", "Hari Poudel", "Manoj Subedi",
        "Ramesh Baral", "Bibek Thakali", "Santosh GC", "Pawan Sherchan", "Aashish Chhetri", "Niraj Bista" },
      { [3] = "time_warp", [10] = "power_shot" }) },
  { id=3, name="Lalitpur Artisans", short="LAL", tactic="counter", formation="4-4-2", rating={spd=5,sht=3,def=3},
    home=kit("#f5c518","#111827","#111827","#f5c518","plain"),  away=kit("#111827","#f5c518","#f5c518","#111827","sleeves"),
    squad=squad(3, {spd=5,sht=3,def=3},
      { "Sujit Maharjan", "Prajwal Shakya", "Umesh Bajracharya", "Roshan Tuladhar", "Binod Dangol",
        "Sabin Joshi", "Kushal Amatya", "Dipak Manandhar", "Prabin Tandukar", "Aayush Shrestha", "Sandeep Rajbhandari" },
      { [8] = "tiki_taka", [11] = "power_shot" }) },
  { id=4, name="Chitwan Rhinos", short="CHT", tactic="tiki_taka", formation="4-2-3-1", rating={spd=3,sht=5,def=3},
    home=kit("#16a34a","#f2f2f2","#f2f2f2","#16a34a","hoops"),  away=kit("#f2f2f2","#16a34a","#16a34a","#f2f2f2","plain"),
    squad=squad(4, {spd=3,sht=5,def=3},
      { "Bikash Chaudhary", "Mahesh Mahato", "Raju Kunwar", "Sunil Sapkota", "Bimal Ghimire",
        "Arjun Paudel", "Sujan Dhakal", "Keshav Neupane", "Nirmal Regmi", "Pradip Koirala", "Ritesh Bhattarai" },
      { [7] = "tiki_taka", [10] = "power_shot" }) },
  { id=5, name="Everest Yeti FC", short="EVR", tactic="gegenpress", formation="3-4-3", rating={spd=4,sht=3,def=4},
    home=kit("#7a3fd1","#f5c518","#7a3fd1","#7a3fd1","sleeves"),away=kit("#f2f2f2","#7a3fd1","#7a3fd1","#f2f2f2","stripe"),
    squad=squad(5, {spd=4,sht=3,def=4},
      { "Tenzing Sherpa", "Pasang Lama", "Dorje Tamang", "Pemba Bhote", "Nima Gurung",
        "Sonam Rai", "Lakpa Limbu", "Mingma Lepcha", "Phurba Yolmo", "Dawa Sherpa", "Karma Sunuwar" },
      { [4] = "time_warp", [10] = "power_shot" }) },
  { id=6, name="Lumbini Suns", short="LUM", tactic="tiki_taka", formation="4-1-4-1", rating={spd=3,sht=4,def=4},
    home=kit("#ff7f11","#111827","#111827","#ff7f11","stripe"), away=kit("#111827","#ff7f11","#111827","#ff7f11","plain"),
    squad=squad(6, {spd=3,sht=4,def=4},
      { "Rakesh Yadav", "Dinesh Tharu", "Sanjay Kurmi", "Mohan Gupta", "Ajay Sah",
        "Bijay Verma", "Gaurav Pandey", "Saurav Mishra", "Vikram Tiwari", "Rohan Tripathi", "Amit Chaudhary" },
      { [8] = "tiki_taka", [11] = "time_warp" }) },
  { id=7, name="Mustang Peaks", short="MST", tactic="long_ball", formation="3-5-2", rating={spd=2,sht=5,def=4},
    home=kit("#1f2937","#f5c518","#1f2937","#1f2937","stripe"), away=kit("#f2f2f2","#1f2937","#1f2937","#f2f2f2","plain"),
    squad=squad(7, {spd=2,sht=5,def=4},
      { "Bhuwan Thakali", "Prem Bhattachan", "Tek Gauchan", "Chandra Tulachan", "Surya Hirachan",
        "Gopal Sherchan", "Lokendra Pun", "Tilak Magar", "Dhan Bahadur", "Ramesh Chhantyal", "Bhimsen Rana" },
      { [10] = "power_shot", [3] = "time_warp" }) },
  { id=8, name="Biratnagar Royals", short="BRT", tactic="counter", formation="4-4-2 D", rating={spd=5,sht=2,def=3},
    home=kit("#5ec8f2","#f2f2f2","#f2f2f2","#5ec8f2","hoops"),  away=kit("#1d3557","#5ec8f2","#1d3557","#5ec8f2","plain"),
    squad=squad(8, {spd=5,sht=2,def=3},
      { "Nikhil Mandal", "Prashant Jha", "Subash Karki", "Hemant Dahal", "Bipin Khadka",
        "Ranjan Basnet", "Saroj Pokhrel", "Ashok Niraula", "Yubaraj Bhattarai", "Saurabh Acharya", "Pankaj Rijal" },
      { [7] = "tiki_taka", [10] = "power_shot" }) },
}

-- Distinct home/away keeper palettes; match selection may choose any of the
-- contrast checked alternatives from game.kits when either palette clashes.
local keeperPalettes = {
  { jersey="#a8ff24", jersey2="#111827", shorts="#111827", socks="#a8ff24", jerseyStyle="plain" },
  { jersey="#ff62b4", jersey2="#ffffff", shorts="#171923", socks="#ff62b4", jerseyStyle="stripe" },
  { jersey="#08d5ef", jersey2="#102a43", shorts="#102a43", socks="#08d5ef", jerseyStyle="plain" },
  { jersey="#ff8a18", jersey2="#21150b", shorts="#21150b", socks="#ff8a18", jerseyStyle="stripe" },
  { jersey="#fbfbfb", jersey2="#35445b", shorts="#35445b", socks="#fbfbfb", jerseyStyle="plain" },
  { jersey="#782bda", jersey2="#f5c518", shorts="#171923", socks="#782bda", jerseyStyle="hoops" },
  { jersey="#f5d400", jersey2="#152238", shorts="#152238", socks="#f5d400", jerseyStyle="plain" },
  { jersey="#111827", jersey2="#f5f5f5", shorts="#f5f5f5", socks="#111827", jerseyStyle="stripe" },
}
for i, team in ipairs(teams) do
  local homeGK = ((i - 1) % #keeperPalettes) + 1
  local awayGK = (homeGK % #keeperPalettes) + 1
  team.homeGKIndex, team.awayGKIndex = homeGK, awayGK
  team.homeGK, team.awayGK = keeperPalettes[homeGK], keeperPalettes[awayGK]
end
return teams
