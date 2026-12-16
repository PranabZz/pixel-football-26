-- career/config.lua — Every Club Career number and data list: divisions, club strength bands,
-- fictional AI clubs, colours, badges, identities. Pure data; change balance here, not in code.
local C = {}

C.VERSION = 1
C.DIVISION_SIZE = 8            -- double round-robin: 14 matches per club, 56 fixtures per division
C.PROMOTED, C.RELEGATED = 2, 2 -- top 2 of Division 2 up, bottom 2 of Division 1 down
C.DIVISION_NAMES = { "DIVISION 1", "DIVISION 2" }
C.HALF_SECS, C.DIFFICULTY = 120, "normal"
C.FIRST_CLUB_ID = 2001         -- clubs live at 2001+, far from nation ids (101..164); player id = club*100+slot
C.USER_CLUB_ID = 2001

-- Squad strength as the seed's {spd, sht, def} tier (1..5): sets each line's average level.
-- Division 2 clubs are weaker than Division 1; the user's new club starts at the bottom of Division 2.
C.USER_TIER = 1.6
C.TIER_BANDS = { { 2.7, 3.5 }, { 1.6, 2.4 } }  -- [division] = { min, max }

-- Fictional AI clubs (original names). Each: name, short, primary, secondary, kit style, badge shape, style.
C.AI_CLUBS = {
  { "Harbour Vale",      "HRV", "#1d4ed8", "#ffffff", "stripe",  "shield",  "possession" },
  { "Redmoor Athletic",  "RDM", "#b91c1c", "#facc15", "plain",   "round",   "attacking" },
  { "Ashford Rangers",   "ASH", "#15803d", "#ffffff", "hoops",   "diamond", "counter" },
  { "Corvan City",       "CRV", "#7c3aed", "#f8fafc", "plain",   "shield",  "high_press" },
  { "Port Lumen",        "PLM", "#0ea5e9", "#0f172a", "halves",  "round",   "balanced" },
  { "Stonebridge FC",    "STB", "#374151", "#f59e0b", "stripe",  "split",   "defensive" },
  { "Northgate Wanderers","NGW","#f97316", "#111827", "sash",    "diamond", "attacking" },
  { "Elmfield United",   "ELM", "#065f46", "#fde68a", "plain",   "shield",  "possession" },
  { "Kestrel Town",      "KST", "#dc2626", "#1f2937", "sleeves", "round",   "counter" },
  { "Silverlake",        "SLV", "#94a3b8", "#1e3a8a", "plain",   "split",   "balanced" },
  { "Brackwater Albion", "BRK", "#0f766e", "#f1f5f9", "hoops",   "shield",  "defensive" },
  { "Halden Rovers",     "HLD", "#be185d", "#fdf2f8", "stripe",  "diamond", "high_press" },
  { "Tarnside",          "TRN", "#ca8a04", "#1c1917", "halves",  "round",   "attacking" },
  { "Quarry Park",       "QRY", "#4338ca", "#fbbf24", "plain",   "split",   "possession" },
  { "Westmere Dynamo",   "WMD", "#16a34a", "#052e16", "sash",    "shield",  "counter" },
}

-- Football identity -> existing tactic key (src/gameplay/match/match.lua TACTICS). No hidden bonuses:
-- the identity only picks the starting tactic and suggestions; the player can change tactics freely.
C.IDENTITIES = {
  { id = "attacking",  name = "ATTACKING",  tactic = "long_ball" },
  { id = "counter",    name = "COUNTER",    tactic = "counter" },
  { id = "possession", name = "POSSESSION", tactic = "tiki_taka" },
  { id = "defensive",  name = "DEFENSIVE",  tactic = "park_bus" },
  { id = "high_press", name = "HIGH PRESS", tactic = "gegenpress" },
  { id = "balanced",   name = "BALANCED",   tactic = "counter" },
}
C.IDENTITY = {}
for _, d in ipairs(C.IDENTITIES) do C.IDENTITY[d.id] = d end

C.COLOURS = {
  "#dc2626", "#b91c1c", "#f97316", "#f59e0b", "#facc15", "#84cc16", "#16a34a", "#065f46", "#0f766e",
  "#06b6d4", "#0ea5e9", "#1d4ed8", "#1e3a8a", "#4338ca", "#7c3aed", "#be185d", "#ec4899",
  "#ffffff", "#e5e7eb", "#94a3b8", "#374151", "#111827",
}
C.KIT_STYLES = { "plain", "stripe", "hoops", "halves", "sash", "sleeves", "fade" }
C.BADGES = { "shield", "round", "diamond", "split" }
C.FORMATIONS = { "4-4-2", "4-3-3", "4-2-3-1", "3-5-2", "4-1-4-1", "5-3-2", "3-4-3" }

-- Random club name parts (original, generic football words).
C.NAME_A = { "Ash", "Brook", "Cedar", "Dun", "East", "Fern", "Glen", "High", "Iron", "King", "Lark", "Mill",
  "North", "Oak", "Pine", "Red", "Salt", "Thorn", "Wolf", "Yew" }
C.NAME_B = { "field", "ford", "gate", "haven", "mere", "moor", "port", "stead", "vale", "wick" }
C.NAME_C = { "FC", "Athletic", "United", "Rovers", "Town", "City", "Albion", "Wanderers", "Rangers" }

return C
