-- gameplay/abilities/powers/progression.lua — Account level, per-power XP and levels, unlocks, loadouts.
-- Works on a plain profile table (saved by src/data/power_profile.lua). Pure Lua, no love.*, no I/O.
-- All numbers come from catalog.lua.
local C = require("src.gameplay.abilities.powers.catalog")

local P = {}

function P.newProfile()
  local t = { version = 1, account = { level = 1, xp = 0 }, powers = {}, stats = {}, loadout = { "power_shot" }, counted = {} }
  for _, def in ipairs(C.POWERS) do t.powers[def.id] = { level = 1, xp = 0, unlocked = def.unlock.kind == "starter" } end
  return t
end

local function int(v, lo, hi, default)
  if type(v) ~= "number" or v ~= v then return default end
  return math.max(lo, math.min(hi, math.floor(v)))
end

-- Repair anything missing, out of range or of the wrong type (old, partial or hand-edited saves).
function P.normalize(t)
  local n = P.newProfile()
  if type(t) ~= "table" then return n end
  local a = type(t.account) == "table" and t.account or {}
  n.account.level = int(a.level, 1, C.ACCOUNT.MAX_LEVEL, 1)
  n.account.xp = int(a.xp, 0, 1e9, 0)
  local pw = type(t.powers) == "table" and t.powers or {}
  for id, slot in pairs(n.powers) do
    local s = type(pw[id]) == "table" and pw[id] or {}
    slot.level = int(s.level, 1, C.MAX_LEVEL, 1)
    slot.xp = int(s.xp, 0, 1e9, 0)
    if s.unlocked == true then slot.unlocked = true end
  end
  for k, v in pairs(type(t.stats) == "table" and t.stats or {}) do
    if type(k) == "string" and type(v) == "number" then n.stats[k] = int(v, 0, 1e9, 0) end
  end
  for k, v in pairs(type(t.counted) == "table" and t.counted or {}) do
    if type(k) == "string" and v == true then n.counted[k] = true end
  end
  if type(t.loadout) == "table" and P.validateLoadout(n, t.loadout) then
    n.loadout = {}
    for i, id in ipairs(t.loadout) do n.loadout[i] = id end
  end
  return n
end

-- XP needed to leave `level` (nil at max level).
function P.powerXpToNext(level) return C.LEVEL_XP[level] end
function P.accountXpToNext(level)
  if level >= C.ACCOUNT.MAX_LEVEL then return nil end
  return C.ACCOUNT.BASE + C.ACCOUNT.STEP * (level - 1)
end

-- Add XP to a {level, xp} record; returns the list of levels reached.
local function grow(rec, xp, toNext)
  local gained = {}
  rec.xp = rec.xp + math.max(0, math.floor(xp))
  while true do
    local need = toNext(rec.level)
    if not need or rec.xp < need then break end
    rec.xp, rec.level = rec.xp - need, rec.level + 1
    gained[#gained + 1] = rec.level
  end
  if not toNext(rec.level) then rec.xp = 0 end
  return gained
end

function P.addPowerXP(profile, id, xp)
  local rec = profile.powers[id]
  if not rec or not rec.unlocked then return {} end
  return grow(rec, xp, P.powerXpToNext)
end

function P.addAccountXP(profile, xp) return grow(profile.account, xp, P.accountXpToNext) end

-- Progress toward a power's unlock: current, target.
function P.unlockProgress(profile, def)
  local u = def.unlock
  if u.kind == "starter" then return 1, 1 end
  if u.kind == "powerLevel" then return profile.powers[u.power].level, u.level end
  if u.kind == "accountLevel" then return profile.account.level, u.level end
  return profile.stats[u.stat] or 0, u.count
end

-- Unlock every power whose requirement is met; returns newly unlocked ids (each id only once, ever).
function P.checkUnlocks(profile)
  local new, changed = {}, true
  while changed do
    changed = false
    for _, def in ipairs(C.POWERS) do
      local rec = profile.powers[def.id]
      if not rec.unlocked then
        local cur, need = P.unlockProgress(profile, def)
        if cur >= need then rec.unlocked, changed = true, true; new[#new + 1] = def.id end
      end
    end
  end
  return new
end

-- A loadout is 1..3 distinct, unlocked, implemented power ids.
function P.validateLoadout(profile, ids)
  if type(ids) ~= "table" or #ids < 1 then return false, "EQUIP AT LEAST ONE POWER" end
  if #ids > C.LOADOUT_SLOTS then return false, "MAX 3 POWERS" end
  local seen = {}
  for _, id in ipairs(ids) do
    local def = C.BY_ID[id]
    if not def then return false, "UNKNOWN POWER" end
    if seen[id] then return false, "NO DUPLICATE POWERS" end
    if not def.implemented then return false, def.name .. " IS NOT AVAILABLE YET" end
    if not (profile.powers[id] and profile.powers[id].unlocked) then return false, def.name .. " IS LOCKED" end
    seen[id] = true
  end
  return true
end

function P.setLoadout(profile, ids)
  local ok, why = P.validateLoadout(profile, ids)
  if not ok then return false, why end
  profile.loadout = {}
  for i, id in ipairs(ids) do profile.loadout[i] = id end
  return true
end

-- Match slots {id, level} for the human. normalised -> every power at C.NORMALISED_LEVEL (save untouched).
function P.matchLoadout(profile, normalised)
  local ids = P.validateLoadout(profile, profile.loadout) and profile.loadout or { "power_shot" }
  local out = {}
  for i, id in ipairs(ids) do out[i] = { id = id, level = normalised and C.NORMALISED_LEVEL or profile.powers[id].level } end
  return out
end

-- AI loadout: personality from the nation's tactic, levels from difficulty, picks weighted by personality.
-- Deterministic per seed so the pre-match screen and the match agree.
function P.aiLoadout(tactic, diffKey, seed, normalised)
  local persona = C.TACTIC_PERSONALITY[tactic] or "champions"
  local w, range = C.PERSONALITIES[persona], C.AI_LEVELS[diffKey] or C.AI_LEVELS.normal
  local pool = {}
  for _, def in ipairs(C.POWERS) do
    if def.implemented then pool[#pool + 1] = { def = def, w = w[def.category] or 1 } end
  end
  table.sort(pool, function(a, b) if a.w ~= b.w then return a.w > b.w end return a.def.index < b.def.index end)
  local r = (seed or 1) * 7919
  local out = {}
  for i = 1, math.min(C.LOADOUT_SLOTS, #pool) do
    r = (r * 1103515245 + 12345) % 2147483648
    local level = normalised and C.NORMALISED_LEVEL or (range[1] + r % (range[2] - range[1] + 1))
    out[i] = { id = pool[i].def.id, level = level }
  end
  return out, persona
end

-- Fold one finished World Cup match into the profile. `summary`:
--   key (unique per fixture, so a match is never counted twice), goalsFor, goalsAgainst, trailed (bool),
--   stats (the user team's match.stats), powerEvents (match.powerLog entries for team 1).
-- Returns a report { counted, accountXp, accountLevels, powerXp = {id = xp}, powerLevels = {id = {levels}}, unlocked }.
function P.recordWorldCupMatch(profile, summary)
  local report = { counted = false, accountXp = 0, accountLevels = {}, powerXp = {}, powerLevels = {}, unlocked = {} }
  if not summary or type(summary.key) ~= "string" or profile.counted[summary.key] then return report end
  profile.counted[summary.key], report.counted = true, true
  local gf, ga, s, st = summary.goalsFor or 0, summary.goalsAgainst or 0, summary.stats or {}, profile.stats
  local function add(k, v) if v and v > 0 then st[k] = (st[k] or 0) + v end end
  local win = gf > ga
  add("matches", 1); add("wins", win and 1 or 0); add("goals", gf)
  add("passesCompleted", s.passesCompleted); add("saves", s.saves); add("tackles", s.tackles)
  add("matches3Goals", gf >= 3 and 1 or 0); add("comebackWins", (win and summary.trailed) and 1 or 0)

  local ax = C.ACCOUNT.xp
  report.accountXp = ax.played + (win and ax.win or 0) + ((gf == ga) and ax.draw or 0) + gf * ax.goal + ((ga == 0) and ax.cleanSheet or 0)
  report.accountLevels = P.addAccountXP(profile, report.accountXp)

  for _, ev in ipairs(summary.powerEvents or {}) do
    local def = C.BY_ID[ev.id]
    local xp = def and def.xp and def.xp[ev.result] or 0
    if xp > 0 then report.powerXp[ev.id] = math.min(C.POWER_XP_MATCH_CAP, (report.powerXp[ev.id] or 0) + xp) end
  end
  for id, xp in pairs(report.powerXp) do report.powerLevels[id] = P.addPowerXP(profile, id, xp) end
  report.unlocked = P.checkUnlocks(profile)
  return report
end

return P
