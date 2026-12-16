-- gameplay/abilities/powers/catalog.lua — The 20 arcade powers as data: names, categories, unlock rules,
-- cooldowns, uses, level curves and XP rules. Every tunable power number lives here, nowhere else.
-- Pure data, no love.*. Only powers with `implemented = true` have a real effect module
-- (src/gameplay/abilities/powers/effects/<id>.lua) and can be equipped; the rest are listed in the
-- collection as "in development" and are never offered in a loadout.
local C = {}

C.MAX_LEVEL, C.LOADOUT_SLOTS = 10, 3

-- Power XP needed to go from level i to i+1 (early levels fast, late levels need sustained play).
C.LEVEL_XP = { 40, 70, 110, 160, 220, 300, 400, 520, 660 }
-- Most power XP one power can earn in one match (stops farming one easy situation).
C.POWER_XP_MATCH_CAP = 150

-- Account progression: XP to go from account level i to i+1 = BASE + STEP * (i - 1).
C.ACCOUNT = {
  BASE = 120, STEP = 40, MAX_LEVEL = 50,
  -- Account XP per World Cup match (only World Cup matches count: powers are World Cup only).
  xp = { played = 40, win = 30, draw = 10, goal = 10, cleanSheet = 15 },
}

-- Competitive normalisation: when on, every equipped power plays at this level (saves are untouched).
C.NORMALISED_LEVEL = 5

-- AI power levels per difficulty key (Match.DIFF_KEYS) — visible before kickoff, fixed for the match.
C.AI_LEVELS = { easy = { 1, 3 }, normal = { 3, 5 }, pro = { 5, 7 }, world_class = { 7, 10 } }

-- AI decision quality per difficulty: how often it re-thinks, how good a chance must be, how often it
-- misjudges. Difficulty never changes power strength.
C.AI_SKILL = {
  easy        = { think = 1.20, threshold = 0.62, mistake = 0.30, saveLastUse = false },
  normal      = { think = 0.70, threshold = 0.50, mistake = 0.15, saveLastUse = true },
  pro         = { think = 0.45, threshold = 0.42, mistake = 0.06, saveLastUse = true },
  world_class = { think = 0.30, threshold = 0.36, mistake = 0.02, saveLastUse = true },
}

-- Team personalities change preferences only (weights per category), never power strength.
C.PERSONALITIES = {
  strikers   = { name = "STRIKERS",   attack = 1.25, movement = 1.0,  defence = 0.75, special = 0.9 },
  guardians  = { name = "GUARDIANS",  attack = 0.80, movement = 0.9,  defence = 1.30, special = 1.0 },
  tricksters = { name = "TRICKSTERS", attack = 1.00, movement = 1.25, defence = 0.85, special = 1.15 },
  champions  = { name = "CHAMPIONS",  attack = 1.05, movement = 1.05, defence = 1.05, special = 1.05 },
}
-- Nation tactic -> personality (data in src/data/nations.lua; no new nation fields needed).
C.TACTIC_PERSONALITY = {
  long_ball = "strikers", gegenpress = "strikers", park_bus = "guardians",
  tiki_taka = "tricksters", counter = "champions",
}

C.CATEGORIES = { "attack", "movement", "defence", "special" }

-- Specialist system: each team names one player per role; that player alone carries the role's power.
-- Progress comes only from real match events (counted once each) and is shared by the whole team in
-- that role's category. `pos` = the player's database position (GK is never eligible).
C.SPECIALISTS = {
  { role = "attack",   label = "ATTACK",   pos = "FWD", input = "f", need = 2, unit = "SHOTS ON TARGET", short = "SHOTS" },
  { role = "midfield", label = "MIDFIELD", pos = "MID", input = "g", need = 5, unit = "PASSES IN A ROW", short = "PASSES" },
  { role = "defence",  label = "DEFENCE",  pos = "DEF", input = "h", need = 2, unit = "CLEAN TACKLES",   short = "TACKLES" },
}
C.SPECIALIST_BY_ROLE = {}
for _, s in ipairs(C.SPECIALISTS) do C.SPECIALIST_BY_ROLE[s.role] = s end
-- A tackle only counts once the tackler's team actually owns the ball within this window, in play.
C.TACKLE_WIN_WINDOW = 1.5

C.POWERS = {
  ---------------------------------------------------------------- ATTACK
  { id = "power_shot", name = "POWER SHOT", category = "attack", implemented = true, roles = { "attack" },
    desc = "A charged, rising strike. Faster and more accurate with every level.",
    counter = "Only the attack specialist, on the ball, in range. Defenders can block it; keepers can still save it.",
    unlock = { kind = "starter" },
    cooldown = 45, maxUses = 2, range = 420,
    -- Effectiveness target per level (design target, NOT a scoring probability).
    effectiveness = { 0.40, 0.45, 0.50, 0.56, 0.62, 0.68, 0.75, 0.83, 0.92, 1.00 },
    -- Pace is what beats the keeper's reaction window, so level mostly scales pace (tuned with
    -- tests/powers.lua: level 10 still gets saved, more often from range).
    speed = { 420, 640 },          -- px/s at effectiveness 0 .. 1
    aimError = { 0.07, 0.04 },     -- radians of aim spread at effectiveness 0 .. 1
    lift = { 10, 24 },             -- target height under the bar (z, px) at effectiveness 0 .. 1
    xp = { onTarget = 12, goal = 30, blocked = 4, missed = 0 },
    earnXp = "On-target power shots and goals. Missed or blocked shots earn little; activating alone earns nothing.",
    visual = { trail = "power", levelTiers = { 1, 4, 7, 10 } }, audio = { activate = "power" },
  },
  { id = "meteor_strike", name = "METEOR STRIKE", category = "attack", roles = { "attack" },
    desc = "A blazing strike with a meteor trail and heavier impact.",
    counter = "Long cooldown; keepers can still parry it.",
    unlock = { kind = "powerLevel", power = "power_shot", level = 5 } },
  { id = "phantom_curve", name = "PHANTOM CURVE", category = "attack", implemented = true, roles = { "attack" },
    desc = "A shot that swings wide of the defenders and bends back into the far corner.",
    counter = "Slower than a normal shot; a well-placed keeper reads it.",
    unlock = { kind = "powerLevel", power = "power_shot", level = 3 },   -- curved goals are not tracked yet
    cooldown = 45, maxUses = 2, range = 380,
    flight = { 1.55, 1.05 },       -- seconds to goal at effectiveness 0 .. 1 (scaled by distance)
    bow = { 0.30, 0.44 },          -- how far it swings out, as a share of the distance to goal
    aimError = { 14, 5 },          -- px of spread at the post at effectiveness 0 .. 1
    xp = { onTarget = 12, goal = 30, blocked = 4, missed = 0 },
    earnXp = "On-target curve shots and goals.",
    audio = { activate = "spinner" } },
  { id = "thunder_pass", name = "THUNDER PASS", category = "attack", implemented = true, roles = { "midfield" },
    desc = "A fierce driven pass into the best-placed forward team-mate ahead.",
    counter = "Still interceptable on its line; needs a team-mate ahead.",
    unlock = { kind = "starter" },
    cooldown = 40, maxUses = 3, reach = 520,
    speed = { 470, 640 },          -- px/s at effectiveness 0 .. 1
    lead = { 0.20, 0.34 },         -- seconds of the receiver's run it leads by
    xp = { completed = 14, intercepted = 3 },
    earnXp = "Completed thunder passes.",
    audio = { activate = "power" } },
  { id = "clone_ball", name = "CLONE BALL", category = "attack", roles = { "attack" },
    desc = "Visual ball decoys confuse the keeper. Only one ball is real.",
    counter = "Decoys never collide or score; the real ball keeps normal physics.",
    unlock = { kind = "stat", stat = "matches3Goals", count = 5 } },
  ---------------------------------------------------------------- MOVEMENT
  { id = "lightning_sprint", name = "LIGHTNING SPRINT", category = "movement", roles = { "attack", "midfield" },
    desc = "Short burst of acceleration and top speed.",
    counter = "Short duration; heavy touches at top speed.",
    unlock = { kind = "stat", stat = "matches", count = 10 } },
  { id = "phantom_dribble", name = "PHANTOM DRIBBLE", category = "movement", roles = { "attack" },
    desc = "Rapid feints and afterimages to slip past defenders.",
    counter = "Tackles from behind still land.",
    unlock = { kind = "stat", stat = "skillMoves", count = 20 } },
  { id = "magnetic_touch", name = "MAGNETIC TOUCH", category = "movement", roles = { "midfield" },
    desc = "Tighter close control; harder to dispossess.",
    counter = "No effect on loose balls or long touches.",
    unlock = { kind = "stat", stat = "dribbles", count = 30 } },
  { id = "super_jump", name = "SUPER JUMP", category = "movement", roles = { "attack", "defence" },
    desc = "Huge aerial reach for headers and duels.",
    counter = "Mistimed jumps leave the player grounded longer.",
    unlock = { kind = "stat", stat = "aerialDuels", count = 10 } },
  ---------------------------------------------------------------- DEFENCE
  { id = "ice_wall", name = "ICE WALL", category = "defence", roles = { "defence" },
    desc = "A short-lived ice barrier that blocks or deflects the ball.",
    counter = "Fixed size and position; melts after a few seconds; never traps the ball.",
    unlock = { kind = "stat", stat = "interceptions", count = 20 } },
  { id = "freeze_field", name = "FREEZE FIELD", category = "defence", implemented = true, roles = { "defence" },
    desc = "An icy pulse around the defence specialist slows nearby opponents.",
    counter = "Small radius, slows (never stops) players, short duration. Needs an opponent close by.",
    unlock = { kind = "starter" },
    cooldown = 40, maxUses = 3,
    radius = { 110, 165 },         -- px around the specialist at effectiveness 0 .. 1
    slow = { 0.62, 0.42 },         -- opponents' speed multiplier (lower = slower)
    duration = { 2.2, 3.6 },       -- seconds
    xp = { regain = 18, slowed = 6, nothing = 0 },
    earnXp = "Winning the ball back while opponents are slowed.",
    audio = { activate = "freezer" } },
  { id = "guardian_keeper", name = "GUARDIAN KEEPER", category = "defence", roles = {},
    desc = "Sharper keeper reactions and reach for a short time.",
    counter = "Improves the keeper; never guarantees a save.",
    unlock = { kind = "stat", stat = "saves", count = 25 } },
  { id = "shockwave", name = "SHOCKWAVE", category = "defence", roles = { "defence" },
    desc = "A ground shockwave briefly knocks nearby opponents off balance.",
    counter = "Small radius; players recover quickly.",
    unlock = { kind = "stat", stat = "tackles", count = 15 } },
  ---------------------------------------------------------------- SPECIAL
  { id = "time_warp", name = "TIME WARP", category = "special", roles = { "midfield" },
    desc = "Slows the action around the user.",
    counter = "Local effect only; the match clock is not changed.",
    unlock = { kind = "accountLevel", level = 8 } },
  { id = "gravity_shift", name = "GRAVITY SHIFT", category = "special", roles = { "attack" },
    desc = "Changes how the ball flies for a short time.",
    counter = "Affects both teams equally.",
    unlock = { kind = "stat", stat = "outsideBoxGoals", count = 10 } },
  { id = "swap", name = "SWAP", category = "special", roles = { "midfield" },
    desc = "Two team-mates swap places.",
    counter = "Only valid, free, in-bounds spots.",
    unlock = { kind = "accountLevel", level = 12 } },
  { id = "iron_body", name = "IRON BODY", category = "special", roles = { "defence" },
    desc = "Shrugs off tackles and knockback for a moment.",
    counter = "Reduces, never removes, tackle impact.",
    unlock = { kind = "stat", stat = "physicalDuels", count = 20 } },
  { id = "shadow_clone", name = "SHADOW CLONE", category = "special", roles = { "attack", "midfield" },
    desc = "A decoy player that draws defenders.",
    counter = "The decoy never touches the ball or counts in stats.",
    unlock = { kind = "accountLevel", level = 15 } },
  { id = "team_surge", name = "TEAM SURGE", category = "special", roles = { "midfield" },
    desc = "Nearby team-mates move and pass better for a moment.",
    counter = "Small radius, short duration.",
    unlock = { kind = "stat", stat = "teamPlayChallenges", count = 10 } },
  { id = "last_stand", name = "LAST STAND", category = "special", roles = { "attack", "midfield", "defence" },
    desc = "A comeback boost, only when losing late in the match.",
    counter = "Only while trailing late; once per match.",
    unlock = { kind = "stat", stat = "comebackWins", count = 5 } },
}

C.BY_ID = {}
for i, p in ipairs(C.POWERS) do p.index = i; C.BY_ID[p.id] = p end

-- Explicit role compatibility (a power with no `roles` fits no specialist).
function C.fits(def, role)
  for _, r in ipairs((def and def.roles) or {}) do if r == role then return true end end
  return false
end

-- Human-readable unlock requirement.
local STAT_LABEL = {
  curvedGoals = "curved goals", passesCompleted = "completed passes", matches3Goals = "matches with 3+ goals",
  matches = "matches played", skillMoves = "successful skill moves", dribbles = "successful dribbles",
  aerialDuels = "aerial duels won", interceptions = "interceptions", wins = "wins", saves = "saves",
  tackles = "successful tackles", outsideBoxGoals = "goals from outside the box",
  physicalDuels = "physical duels won", teamPlayChallenges = "team-play challenges", comebackWins = "comeback wins",
}
C.STAT_LABEL = STAT_LABEL
function C.unlockText(def)
  local u = def.unlock
  if u.kind == "starter" then return "Starter power" end
  if u.kind == "powerLevel" then return ("%s level %d"):format(C.BY_ID[u.power].name, u.level) end
  if u.kind == "accountLevel" then return ("Account level %d"):format(u.level) end
  return ("%d %s"):format(u.count, STAT_LABEL[u.stat] or u.stat)
end

-- Effectiveness (0..1) of a power at a level; falls back to a linear 0.4..1 curve.
function C.effectiveness(def, level)
  level = math.max(1, math.min(C.MAX_LEVEL, level or 1))
  if def.effectiveness then return def.effectiveness[level] end
  return 0.4 + 0.6 * (level - 1) / (C.MAX_LEVEL - 1)
end

-- Linear interpolation of a {at0, at1} range by effectiveness.
function C.scale(range, e) return range[1] + (range[2] - range[1]) * e end

return C
