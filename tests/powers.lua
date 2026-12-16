-- Arcade powers: catalog, progression, unlocks, loadouts, safe saves, the shared activation path,
-- Power Shot level scaling vs real keeper saves, and AI decisions.
return function(check)
  local C = require("src.gameplay.abilities.powers.catalog")
  local P = require("src.gameplay.abilities.powers.progression")
  local Runtime = require("src.gameplay.abilities.powers.power_runtime")
  local Save = require("src.data.save_file")
  local AI = require("src.ai.core.player_ai")
  local Match = require("src.gameplay.match.match")
  local Teams = require("src.data.nations").all()

  -- 1. Catalog: 20 unique powers in 4 categories; effect modules match `implemented`; unlocks resolve.
  local ids, cats, okUnlock, okImpl = {}, {}, true, true
  for _, d in ipairs(C.POWERS) do
    ids[d.id] = (ids[d.id] or 0) + 1
    cats[d.category] = (cats[d.category] or 0) + 1
    local u = d.unlock
    if u.kind == "powerLevel" and not C.BY_ID[u.power] then okUnlock = false end
    if u.kind == "stat" and not C.STAT_LABEL[u.stat] then okUnlock = false end
    if (d.implemented or false) ~= (Runtime.EFFECTS[d.id] ~= nil) then okImpl = false end
  end
  local unique = true
  for _, n in pairs(ids) do if n ~= 1 then unique = false end end
  check("powers/catalog: 20 unique powers, 5/4/4/7 by category, unlocks resolve, effects == implemented",
    #C.POWERS == 20 and unique and cats.attack == 5 and cats.movement == 4 and cats.defence == 4
    and cats.special == 7 and okUnlock and okImpl)

  -- 2. Levels: early XP fast, cap at 10; account XP separate.
  local pr = P.newProfile()
  local starterOnly = pr.powers.power_shot.unlocked and not pr.powers.meteor_strike.unlocked
  local up = P.addPowerXP(pr, "power_shot", 40)
  local lv2 = pr.powers.power_shot.level == 2 and #up == 1 and pr.powers.power_shot.xp == 0
  P.addPowerXP(pr, "power_shot", 1e6)
  local capped = pr.powers.power_shot.level == 10 and pr.powers.power_shot.xp == 0
  local lockedNoXp = #P.addPowerXP(pr, "swap", 500) == 0 and pr.powers.swap.level == 1
  local acc = P.addAccountXP(pr, P.accountXpToNext(1))
  check("powers/levels: XP levels up, caps at 10, locked powers earn nothing, account XP separate",
    starterOnly and lv2 and capped and lockedNoXp and #acc == 1 and pr.account.level == 2)

  -- 3. Unlocks: Power Shot level 5 unlocks Meteor Strike exactly once; stat milestones count.
  local u = P.newProfile()
  u.powers.power_shot.level = 3
  local curves = P.checkUnlocks(u)
  u.powers.power_shot.level = 5
  local first, again = P.checkUnlocks(u), P.checkUnlocks(u)
  local starters = u.powers.thunder_pass.unlocked and u.powers.freeze_field.unlocked
  check("powers/unlocks: milestones unlock once (phantom curve at PS lv3, meteor at lv5), one starter per role",
    #curves == 1 and curves[1] == "phantom_curve" and #first == 1 and first[1] == "meteor_strike" and #again == 0 and starters)

  -- 4. Loadouts: 1..3 distinct, unlocked, implemented.
  local L = P.newProfile()
  local okOne = P.validateLoadout(L, { "power_shot" })
  local dup = not P.validateLoadout(L, { "power_shot", "power_shot" })
  local four = not P.validateLoadout(L, { "power_shot", "a", "b", "c" })
  local locked = not P.validateLoadout(L, { "ice_wall" })
  L.powers.ice_wall.unlocked = true
  local notReady = not P.validateLoadout(L, { "ice_wall" })   -- unlocked but not implemented yet
  local empty = not P.validateLoadout(L, {})
  check("powers/loadout: rejects duplicates, >3, locked, unimplemented and empty loadouts",
    okOne and dup and four and locked and notReady and empty)

  -- 5. Match record: counted once per fixture key; activations alone earn no power XP; per-match cap.
  local R = P.newProfile()
  local sum = { key = "wc-1-7", goalsFor = 3, goalsAgainst = 1, trailed = true,
    stats = { passesCompleted = 30, saves = 2, tackles = 4 },
    powerEvents = { { id = "power_shot", result = "activated" }, { id = "power_shot", result = "goal" } } }
  local rep1 = P.recordMatch(R, sum)
  local rep2 = P.recordMatch(R, sum)
  local spam = { key = "wc-2", goalsFor = 0, goalsAgainst = 0, powerEvents = {} }
  for i = 1, 40 do spam.powerEvents[i] = { id = "power_shot", result = i % 2 == 0 and "goal" or "activated" } end
  local rep3 = P.recordMatch(R, spam)
  check("powers/record: once per fixture, stats + comeback counted, XP only from outcomes, capped per match",
    rep1.counted and not rep2.counted and R.stats.matches == 2 and R.stats.comebackWins == 1
    and R.stats.matches3Goals == 1 and rep1.powerXp.power_shot == C.BY_ID.power_shot.xp.goal
    and rep3.powerXp.power_shot == C.POWER_XP_MATCH_CAP and rep1.accountXp > 0)

  -- 6. Saves: round trip, garbage repaired, unreadable file falls back to .bak, saves cannot call os.
  local files = {}
  local fs = { read = function(n) return files[n] end, write = function(n, t) files[n] = t; return true end }
  local PP = require("src.data.power_profile")
  PP.reset()
  local prof = PP.load(fs)
  P.addPowerXP(prof, "power_shot", 120)
  PP.save(prof, fs); PP.save(prof, fs)
  PP.reset()
  local back = PP.load(fs)
  local roundTrip = back.powers.power_shot.level == prof.powers.power_shot.level and back.powers.power_shot.xp == prof.powers.power_shot.xp
  files[PP.FILE] = "return { broken"
  PP.reset()
  local fromBak = PP.load(fs).powers.power_shot.level == prof.powers.power_shot.level
  local sandboxed = Save.decode("return { t = os.time() }") == nil
  local fixed = P.normalize({ account = { level = -3, xp = "x" }, powers = { power_shot = { level = 99, xp = -5 } }, loadout = { "nope" } })
  local repaired = fixed.account.level == 1 and fixed.powers.power_shot.level == 10 and fixed.powers.power_shot.xp == 0
    and fixed.loadout[1] == "power_shot" and fixed.powers.power_shot.unlocked
  PP.reset()
  check("powers/save: round trip, .bak fallback, sandboxed load, invalid data repaired",
    roundTrip and fromBak and sandboxed and repaired)

  -- Isolated chance: carrier 230 px from goal, only the keeper defending.
  local function chance(level, team, dist)
    team = team or 1
    local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 600,
      powers = { { { role = "attack", id = "power_shot", level = level } }, { { role = "attack", id = "power_shot", level = level } } } })
    m.phase = "play"
    local gx = m:oppGoalX(team)
    local dir = (gx > Match.W / 2) and 1 or -1
    for _, q in ipairs(m.players) do
      if q.role == "GK" then q.x, q.y = (q.team == team) and (Match.W - gx) or (gx - dir * 14), Match.H / 2
      else q.x, q.y = Match.W / 2 - dir * 300, 40 + q.slot * 50 end
      q.vx, q.vy = 0, 0
    end
    local p = m:get(team, 10)
    p.x, p.y = gx - dir * (dist or 300), Match.H / 2 + 40
    m.ball.owner, m.ball.x, m.ball.y, m.ball.z = p, p.x, p.y, 0
    if team == 1 then m.ctrl = p end
    local s = m:powerSlot(team, "attack")
    s.player, s.ready, s.progress = p.pid, true, 2   -- the carrier IS the attack specialist, charge earned
    return m, p
  end

  -- 7. One activation path: same checks for both teams; uses, cooldown, build-up enforced.
  local m = chance(5)
  m:powerSlot(1, "attack").ready = false
  local needBuild = m:powerBlocked(1, "power_shot"):find("SHOTS") ~= nil
  m:powerSlot(1, "attack").ready = true
  local ok1 = m:usePower(1, "power_shot")
  local slot = m:powerSlot(1, "power_shot")
  local usedOnce, cooling = slot.uses == 1, slot.cooldown > 0
  local consumed = not slot.ready and slot.progress == 0
  slot.ready = true    -- even with a fresh charge, the cooldown / live effect still blocks
  local onCooldown = consumed and ((m:powerBlocked(1, "power_shot") or ""):find("ACTIVE") or (m:powerBlocked(1, "power_shot") or ""):find("COOLDOWN"))
  local logged = m.powerLog[1] and m.powerLog[1].result == "activated"
  local m2 = chance(5, 2)
  local aiSame = m2:usePower(2, "power_shot") and m2:powerSlot(2, "power_shot").uses == 1
  local notEquipped = chance(5):powerBlocked(1, "ice_wall") == "NOT EQUIPPED"
  slot.uses, slot.cooldown, m.powerLive, slot.ready = 2, 0, nil, true
  local noUses = m:powerBlocked(1, "power_shot") == "NO USES LEFT"
  check("powers/runtime: readiness, cooldown, uses and equip checks shared by human and AI teams",
    needBuild and ok1 and usedOnce and cooling and onCooldown and logged and aiSame and notEquipped and noUses,
    ("build %s use %s cd %s log %s ai %s eq %s uses %s"):format(tostring(needBuild), tostring(ok1), tostring(onCooldown),
      tostring(logged), tostring(aiSame), tostring(notEquipped), tostring(noUses)))

  -- 8. Level matters but never guarantees a goal: real keeper saves, outcomes logged.
  local function rate(level, n)
    local goals, outcomes = 0, {}
    for i = 1, n do
      math.randomseed(500 + i)
      local mm = chance(level, 1, 320)
      mm:usePower(1, "power_shot")
      for _ = 1, 360 do
        mm:update(1 / 60, {})
        if not mm.powerLive[1] then break end
      end
      local last = mm.powerLog[#mm.powerLog]
      outcomes[last.result] = (outcomes[last.result] or 0) + 1
      if last.result == "goal" then goals = goals + 1 end
    end
    return goals / n, outcomes
  end
  local r1, o1 = rate(1, 60)
  local r10, o10 = rate(10, 60)
  local function fmt(o) local s = "" for k, v in pairs(o) do s = s .. k .. "=" .. v .. " " end return s end
  check("powers/power_shot: level 10 scores more than level 1, keeper still saves some",
    r10 > r1 and r10 < 1, ("lv1 %.2f (%s) lv10 %.2f (%s)"):format(r1, fmt(o1), r10, fmt(o10)))

  -- 9. AI: uses a clear chance, keeps it on a hopeless one; levels by difficulty; personality by tactic.
  local am = chance(6, 2, 200)
  local noMistake = function() return 0.99 end
  local pick = AI.choosePower(am, 2, "world_class", "strikers", noMistake)
  local far = chance(6, 2)
  local q = far:get(2, 10)
  q.x = far:oppGoalX(2) == 0 and 520 or (Match.W - 520)
  far.ball.x = q.x
  local hold = AI.choosePower(far, 2, "world_class", "strikers", noMistake)
  local blocked = chance(6, 2); blocked:powerSlot(2, "attack").ready = false
  local holdBlocked = AI.choosePower(blocked, 2, "world_class", "strikers", noMistake)
  local lvOk = true
  for key, range in pairs(C.AI_LEVELS) do
    for seed = 1, 20 do
      local lo, persona = P.aiLoadout({ tactic = "park_bus", squad = Teams[5].squad }, key, seed)
      if lo[1].level < range[1] or lo[1].level > range[2] or persona ~= "guardians" then lvOk = false end
    end
  end
  local ct = { tactic = "counter", squad = Teams[5].squad }
  local same = P.aiLoadout(ct, "pro", 9)[1].level == P.aiLoadout(ct, "pro", 9)[1].level
  local norm = P.aiLoadout(ct, "world_class", 3, true)[1].level == C.NORMALISED_LEVEL
  check("powers/ai: shoots clear chances, holds far/blocked ones, levels per difficulty, deterministic, normalised",
    pick == "power_shot" and hold == nil and holdBlocked == nil and lvOk and same and norm)

  -- 10. World Cup HUB record: counts the user's played games from both sides of the fixture.
  local WCm = require("src.competitions.worldcup")
  local Nations = require("src.data.nations").all()
  local wc = WCm.new(Nations, Nations[3], { size = 32, halfSecs = 120, difficulty = "normal" })
  local played = 0
  for _, f in ipairs(wc.groups[wc:userGroupIdx()].matches) do
    if f.homeId == wc.userId or f.awayId == wc.userId then
      played = played + 1
      f.played, f.hg, f.ag = true, (f.homeId == wc.userId) and 2 or 1, (f.homeId == wc.userId) and 1 or 2
    end
  end
  local rec = wc:userRecord()
  check("worldcup/hub: user record W-D-L and goals from home and away fixtures",
    rec.p == played and rec.w == played and rec.gf == 2 * played and rec.ga == played)
end
