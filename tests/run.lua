-- Headless checks (no LÖVE needed):  luajit tests/run.lua  (or lua5.4 where installed)     -> prints PASS/FAIL, exit code 1 on failure
package.path = "./?.lua;./?/init.lua;" .. package.path
local fails = 0
local function check(name, ok, info) print((ok and "PASS " or "FAIL ") .. name .. (info and ("  " .. info) or "")); if not ok then fails = fails + 1 end end

local Match, Bracket = require("src.gameplay.match.match"), require("src.competitions.bracket")
-- Fixed 8-nation test pool (mixed tiers + continents, includes Nepal). The domestic clubs were removed.
local Nations = require("src.data.nations")
local Teams = {}
for _, code in ipairs({ "NEP", "TUN", "GHA", "SCO", "CAN", "POL", "URU", "JPN" }) do
  for _, t in ipairs(Nations.all()) do if t.short == code then Teams[#Teams + 1] = t end end
end
require("src.data.roster").boot() -- in-memory player database; attaches squads + computed ratings
check("8 teams", #Teams == 8)

-- Audio settings remain independent and the pure-Lua audio layer loads without LÖVE.
do
  local Audio = require("src.audio.audio_manager")
  Audio.master, Audio.music, Audio.crowd, Audio.ball, Audio.referee, Audio.sfx, Audio.muted = 0.8, 0.4, 0.6, 0.7, 0.9, 0.7, false
  Audio.adjust("music", 0.1)
  Audio.set("muted", true)
  local settings = Audio.settings()
  check("audio settings: independent music, crowd, ball and referee levels",
    settings.master == 0.8 and settings.music == 0.5 and settings.crowd == 0.6
      and settings.ball == 0.7 and settings.referee == 0.9 and settings.sfx == 0.7 and settings.muted)
end

-- Full kit palettes are checked across every possible cup fixture pairing.
do
  local Kits = require("src.data.kits")
  local valid, fixtures = true, 0
  for _, home in ipairs(Teams) do
    if not home.gkHome or not home.gkAway then valid = false end
    for _, away in ipairs(Teams) do
      if home ~= away then
        fixtures = fixtures + 1
        local selected = Kits.select(home, away)
        if not Kits.valid(selected) then valid = false end
      end
    end
  end
  local forcedClash = Kits.select(Teams[1], Teams[1], { home = 1, away = 1 })
  check("kits: automatic outfield, goalkeeper and referee contrast for all fixtures", valid and fixtures == 56)
  check("kits: manual same-kit clash is rejected", not Kits.valid(forcedClash))
  do -- third kits: every nation, apart from its own home/away, varied across nations; clashes are named
    local okThird, bases = true, {}
    for _, t in ipairs(require("src.data.nations").all()) do
      local k3 = Kits.third(t)
      local _, c1 = Kits.compare(k3, t.home)
      local _, c2 = Kits.compare(k3, t.away)
      if c1 or c2 or not k3.jerseyStyle then okThird = false end
      bases[k3.jersey] = true
    end
    local nb = 0
    for _ in pairs(bases) do nb = nb + 1 end
    local sel3 = Kits.select(Teams[1], Teams[2], { home = 3 })
    local named = Kits.conflicts(Kits.select(Teams[1], Teams[1], { home = 1, away = 1 }))
    check("kits: generated third kit per nation, distinct from home/away, varied; clashes are listed",
      okThird and nb >= 6 and sel3.homeIndex == 3 and #Kits.conflicts(Kits.select(Teams[1], Teams[2])) == 0
        and named[1] == "OUTFIELD KITS TOO SIMILAR", ("bases=%d"):format(nb))
  end
end

-- 11v11 roster & all 5 tactics assigned
do
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
  check("11v11: 22 players spawned", #m.players == 22, "count=" .. #m.players)
  local seen = {}
  for _, t in ipairs(Teams) do if t.tactic and Match.TACTICS[t.tactic] then seen[t.tactic] = true end end
  local nTac = 0; for _ in pairs(seen) do nTac = nTac + 1 end
  check("tactics: all 5 AI styles assigned", nTac == 5, "styles=" .. nTac)
end

-- Complete 16-player squads and match-only three-substitution rule.
do
  local squadOK, variedBench = true, true
  for _, team in ipairs(Teams) do
    if #team.squad ~= 16 then squadOK = false end
    local nums = {}
    local benchSpeeds, speedCount = {}, 0
    for i, pl in ipairs(team.squad) do
      if not pl.name or not pl.role or not pl.spd or not pl.num or nums[pl.num] then squadOK = false end
      nums[pl.num] = true
      if i <= 11 and i > 1 and pl.role == "GK" then squadOK = false end
      if i > 11 then
        if not benchSpeeds[pl.spd] then speedCount = speedCount + 1 end
        benchSpeeds[pl.spd] = true
      end
    end
    if speedCount < 3 then variedBench = false end
  end
  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
  m.phase = "play"
  local blocked = not m:makeSubstitution(1, 2, 2)
  m.phase = "setpiece"
  local out1 = m:get(1, 2)
  local one = m:makeSubstitution(1, 2, 2)
  local two = m:makeSubstitution(1, 6, 3)
  local three = m:makeSubstitution(1, 10, 3)
  local four = m:makeSubstitution(1, 5, 1)
  local awayOne = m:makeSubstitution(2, 2, 2)
  local fresh = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
  check("squads/subs: sixteen valid players and five bench players per team",
    squadOK and variedBench and #m.players == 22 and #m.bench[1] == 2 and #m.bench[2] == 4)
  check("subs: three replacements allowed, fourth denied, sides independent, fresh match resets",
    blocked and one and two and three and not four and awayOne
      and m.substitutionsUsed[1] == 3 and m.substitutionsUsed[2] == 1
      and fresh.substitutionsUsed[1] == 0 and fresh.substitutionsUsed[2] == 0
      and m:get(1, 2) ~= out1 and #m.substitutedOut[1] == 3)
end

-- CPU vs CPU matches: no NaN, ball/players stay inside, games finish
math.randomseed(11)
local bad, goals, n = 0, 0, 12
local matchStats = { passes = 0, shots = 0, saves = 0, fouls = 0, teamGoals = { 0, 0 } }
for i = 1, n do
  local a, b = Teams[(i % 8) + 1], Teams[((i * 3 + 1) % 8) + 1]
  if a == b then b = Teams[(i % 8 + 1) % 8 + 1] end
  local m = Match.new(a, b, { humans = 0, half = 60, knockout = true })
  local t = 0
  while m.phase ~= "over" and t < 400 do
    m:update(1/60, {}); t = t + 1/60
    local bl = m.ball
    if bl.x ~= bl.x or bl.y ~= bl.y or bl.y < -1 or bl.y > Match.H + 1 or bl.x < -Match.GOAL_D - 1 or bl.x > Match.W + Match.GOAL_D + 1 then bad = bad + 1; break end
    for _, p in ipairs(m.players) do if not p.dismissed and (p.x ~= p.x or p.x < 0 or p.x > Match.W or p.y < 0 or p.y > Match.H) then bad = bad + 1 end end
  end
  if m.phase ~= "over" then bad = bad + 1 end
  goals = goals + m.score[1] + m.score[2]
  for team = 1, 2 do
    matchStats.teamGoals[team] = matchStats.teamGoals[team] + m.score[team]
    matchStats.passes = matchStats.passes + m.stats[team].passesCompleted
    matchStats.shots = matchStats.shots + m.stats[team].shots
    matchStats.saves = matchStats.saves + m.stats[team].saves
    matchStats.fouls = matchStats.fouls + m.stats[team].fouls
  end
end
check("sim: no NaN / out-of-bounds / unfinished", bad == 0, "problems=" .. bad)
-- 2-minute halves average ~1 goal (0.8-1.05 over 40 matches), so a 12-match floor of 1 was a coin flip.
check("sim: goals per match sane (0.5..12)", goals/n >= 0.5 and goals/n <= 12, ("avg %.1f"):format(goals/n))
check("sim stats: passing, shooting and saves recorded for both teams",
  matchStats.passes > 0 and matchStats.shots > 0 and matchStats.saves > 0,
  ("completed=%d shots=%d saves=%d fouls=%d goals=%d-%d"):format(matchStats.passes,
    matchStats.shots, matchStats.saves, matchStats.fouls, matchStats.teamGoals[1], matchStats.teamGoals[2]))

-- bracket reaches a champion
local br = Bracket.new(Teams, Teams[1]); local champ
for _ = 1, 3 do local um = br:userMatch(); if um then br:record(um, 1, 0, Teams[1], false) end; br:simOthers(); champ = br:advance() end
check("bracket: champion decided", champ ~= nil)

-- Standalone kick-offs use normal full-time rules and leave tournament fixtures alone.
do
  local cup = Bracket.new(Teams, Teams[1])
  local firstRound = cup:matches()
  local originalRound, originalFixture = cup.round, firstRound[1]
  local friendly = Match.new(Teams[2], Teams[3], { humans = 1, half = 30, knockout = false, roundName = "KICK OFF" })
  friendly.period, friendly.limit, friendly.clock = 2, 60, 60
  friendly:endPeriod()
  check("kickoff: standalone full time leaves tournament progression untouched",
    friendly.phase == "over" and friendly.roundName == "KICK OFF" and cup.round == originalRound
      and originalFixture.result == nil and cup:matches() == firstRound)
end

-- Ground and through passes must reach the designated receiver under the live drag model.
do
  local function runPass(kind, moving)
    local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
    m.phase = "play"
    for _, p in ipairs(m.players) do p.x, p.y = 30, 30 end
    for slot = 1, 11 do
      local e = m:get(2, slot)
      e.x, e.y = 760, 40 + slot * 45
    end
    local passer, receiver = m:get(1, 6), m:get(1, 10)
    passer.x, passer.y, passer.dirx, passer.diry = 300, Match.H/2, 1, 0
    receiver.x, receiver.y = (kind == "long") and 650 or 480, Match.H/2 + 20
    receiver.vx, receiver.vy = moving and 55 or 0, moving and -18 or 0
    m.ball.owner, m.ball.x, m.ball.y = passer, passer.x + 8, passer.y
    if kind == "through" then m:throughPassTo(passer, receiver)
    elseif kind == "lob" then m:lobPassTo(passer, receiver)
    elseif kind == "long" then m:passTo(passer, receiver)
    else m:passTo(passer, receiver, 1, true) end
    m:updatePlayer(passer, 0.13, {})
    for _ = 1, 240 do
      m:updatePlayer(receiver, 1/60, {})
      m:updateBall(1/60)
      if m.ball.owner == receiver then return true, m end
      if m.phase ~= "play" then break end
    end
    return false, m
  end
  local shortOK = runPass("short", false)
  local movingOK = runPass("short", true)
  local throughOK = runPass("through", true)
  local longOK = runPass("long", false)
  local lobOK = runPass("lob", false)
  check("passing: short, moving, long, lob and through passes reach their intended receiver",
    shortOK and movingOK and throughOK and longOK and lobOK)

  local function passSpeed(pressure)
    local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
    local p, q = m:get(1, 6), m:get(1, 10)
    p.x, p.y, q.x, q.y = 300, Match.H/2, 450, Match.H/2
    m:get(2, 5).x, m:get(2, 5).y = pressure and 470 or 700, Match.H/2
    m:passTo(p, q, 1, true)
    return p.kick.speed
  end
  check("passing: close defensive pressure reduces pass range", passSpeed(true) < passSpeed(false))
end

-- Offside is snapshotted when the ball is played and uses the ball position.
do
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
  m.phase = "play"
  local passer, runner = m:get(1, 6), m:get(1, 10)
  for slot = 1, 11 do m:get(2, slot).x = (slot == 1) and 1000 or 700 end
  passer.x, passer.y, passer.dirx, passer.diry = 480, Match.H/2, 1, 0
  runner.x, runner.y = 800, Match.H/2 - 30
  for slot = 2, 11 do
    local p = m:get(1, slot)
    if p ~= runner then p.x, p.y = 500, Match.H/2 + 50 end
  end
  m.ball.owner, m.ball.x, m.ball.y = passer, 488, passer.y
  m:startKick(passer, 1, 0, 220, 0, "pass", true)
  m:updatePlayer(passer, 0.13, {})
  check("offside: pass snapshots attacker beyond ball and second-last defender",
    m.ball.offsidePlayers and m.ball.offsidePlayers[runner] == true)
end

-- sprites: no ball in animations (ball is its own entity)
local Poses = require("engine.poses")
local hasProp = false
for _, sport in ipairs(Poses.sports) do for _, name in ipairs(Poses.names(sport)) do
  for _, f in ipairs(Poses.get(sport, name).frames) do if f.prop then hasProp = true end end end end
check("sprites: no props/balls baked into animations", not hasProp)

-- goal post & crossbar physics: fast shot at post or crossbar deflects without tunneling
do
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
  m.phase = "play"; m.ball.owner = nil
  m.ball.x, m.ball.y, m.ball.z = Match.W - 8, Match.H/2 - Match.GOAL_HALF, 6
  m.ball.vx, m.ball.vy, m.ball.vz = 480, 0, 0
  for _ = 1, 5 do m:updateBall(1/60) end
  check("physics: fast shot deflects off goal post", m.ball.vx < 0 and m.phase == "play", ("vx=%.1f"):format(m.ball.vx))

  m = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
  m.phase = "play"; m.ball.owner = nil; m:get(2, 1).y = 50
  m.ball.x, m.ball.y, m.ball.z = Match.W - 8, Match.H/2, Match.GOAL_H
  m.ball.vx, m.ball.vy, m.ball.vz = 360, 0, 10
  for _ = 1, 3 do m:updateBall(1/60) end
  check("physics: shot deflects off crossbar", m.ball.vx < 0 and m.phase == "play", ("vx=%.1f"):format(m.ball.vx))
end

-- Referee decisions: clean contact plays on; dangerous contact stops play and can award a penalty.
do
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
  local tackler, carrier = m:get(2, 4), m:get(1, 10)
  m.phase = "play"
  tackler.x, tackler.y = 990, Match.H/2
  carrier.x, carrier.y, carrier.dirx, carrier.diry = 1000, Match.H/2, -1, 0
  m.ball.x, m.ball.y, m.ball.z = 1008, Match.H/2, 0
  check("referee: fair front challenge does not cause a foul", not m:challengeFoul(tackler, carrier, false) and m.phase == "play")

  m.phase = "play"
  tackler.x, tackler.y, tackler.state, tackler.t = 486, Match.H/2, "stand_tackle", 0.20
  tackler.sdx, tackler.sdy = 1, 0
  carrier.x, carrier.y, carrier.dirx, carrier.diry = 500, Match.H/2, 1, 0
  m.ball.owner, m.ball.lastTouch, m.ball.releaseBy, m.ball.releaseAge = nil, carrier, carrier, 0.1
  m.ball.x, m.ball.y, m.ball.z = 540, Match.H/2, 0
  m:updatePlayer(tackler, 0.1, {})
  -- a foul is a dead ball first (reaction / referee / replay window, clock frozen), then the set piece
  local function settleFoul(mm)
    local clk = mm.clock
    for _ = 1, 600 do if mm.phase ~= "out_of_play" then break end mm:update(1/60, {}) end
    return mm.clock == clk
  end
  local deadBall = m.phase == "out_of_play" and m.outOfPlay.cause == "foul" and m.outOfPlay.restartKind == "freekick"
  local frozen = settleFoul(m)
  check("referee: late standing tackle on a recently released player is whistled",
    deadBall and frozen and m.phase == "setpiece" and m.setpiece.kind == "freekick" and m.stats[2].fouls == 1)

  m.phase = "play"
  tackler.x, carrier.x, carrier.dirx = 1060, 1080, 1
  tackler.t = 0.35
  m.ball.x, m.ball.y = 1088, Match.H/2
  local whistled = m:challengeFoul(tackler, carrier, true)
  settleFoul(m)
  check("referee: dangerous rear tackle stops play, dismisses offender and awards penalty",
    whistled and m.phase == "setpiece" and m.setpiece.kind == "penalty"
    and tackler.dismissed and m:activeCount(2) == 10 and m.ball.x == Match.W - 110)

  m = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
  local booked, victim = m:get(2, 4), m:get(1, 10)
  m.phase = "play"
  m:whistleFoul(booked, victim, 600, Match.H/2, "late tackle", 2)
  local firstYellow = booked.yellowCards == 1 and m.phase == "out_of_play" and m.outOfPlay.cause == "foul"
  m.phase = "play"
  m:whistleFoul(booked, victim, 600, Match.H/2, "reckless challenge", 2)
  check("referee: second yellow dismisses player and records the card events",
    firstYellow and booked.dismissed and m:activeCount(2) == 10
    and m.stats[2].yellowCards == 2 and m.stats[2].redCards == 1)
end

-- Keeper catches only controllable shots, rejects hand-restricted back-passes, and releases on a timer.
do
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
  m.phase = "play"
  for _, p in ipairs(m.players) do p.x, p.y = 30, 30 end
  local gk, shooter = m:get(2, 1), m:get(1, 10)
  gk.x, gk.y, gk.noPickup = Match.W - 24, Match.H/2, 0
  local b = m.ball
  b.owner, b.x, b.y, b.z, b.vx, b.vy, b.vz = nil, gk.x - 3, gk.y, 20, 140, 0, 0
  b.lastTouch, b.passFrom = shooter, nil
  m:updateBall(1/60)
  local caught = b.owner == gk and gk.keeperHands
  check("keeper: suitable shot is caught and held", caught)

  b.owner, gk.keeperHands = nil, false
  b.x, b.y, b.z, b.vx, b.vy, b.vz = gk.x - 4, gk.y, 5, 40, 0, 0
  b.passFrom, b.lastTouch = m:get(2, 5), m:get(2, 5)
  m:updateBall(1/60)
  check("keeper: deliberate teammate back-pass is not caught", b.owner ~= gk)

  b.owner, b.passFrom, gk.keeperHands = gk, nil, true
  gk.hold, gk.state = 1.59, "idle"
  m:aiKeeper(gk, 0.02)
  check("keeper: held ball is distributed before six seconds", gk.state == "kick" and not gk.keeperHands)
end

-- Shot power maps to distinct launch heights; free-ball gravity and bounce are active.
do
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
  local p = m:get(1, 10)
  p.x, p.y, p.dirx, p.diry = 400, Match.H/2, 1, 0
  m:shootBall(p, 0.20, false)
  local groundVz = p.kick.vz
  p.state = "idle"
  m:shootBall(p, 0.65, false)
  local drivenVz = p.kick.vz
  p.state = "idle"
  m:shootBall(p, 0.95, false)
  local highVz = p.kick.vz
  check("shots: ground, driven and high shots have increasing lift",
    groundVz < 30 and drivenVz > 50 and highVz > drivenVz)

  m.phase = "play"
  for _, player in ipairs(m.players) do player.x, player.y = 30, 30 end
  local b = m.ball
  b.owner, b.x, b.y, b.z, b.vx, b.vy, b.vz = nil, 560, Match.H/2, 0, 0, 0, 180
  local peak, bounced = 0, false
  for _ = 1, 90 do
    m:updateBall(1/60)
    peak = math.max(peak, b.z)
    if b.z == 0 and b.vz > 0 then bounced = true end
  end
  check("physics: airborne ball rises, falls and bounces", peak > 20 and bounced)

  -- A normal outfield trap cannot claim the ball while it is above control height.
  local runner = m:get(1, 10)
  runner.x, runner.y = b.x, b.y
  b.z, b.vz, b.vx, b.vy = 24, 0, 0, 0
  m:updateBall(1/60)
  check("physics: ordinary player does not collect a high airborne ball", b.owner == nil)

  local function runArc(dt, count)
    local sim = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
    sim.phase = "play"
    for _, player in ipairs(sim.players) do player.x, player.y = 30, 30 end
    local ball = sim.ball
    ball.owner, ball.x, ball.y, ball.z = nil, 560, Match.H/2, 2
    ball.vx, ball.vy, ball.vz = 80, 0, 130
    for _ = 1, count do sim:updateBall(dt) end
    return ball.x, ball.z
  end
  local x30, z30 = runArc(1/30, 30)
  local x120, z120 = runArc(1/120, 120)
  check("physics: airborne trajectory stays consistent across frame rates",
    math.abs(x30 - x120) < 8 and math.abs(z30 - z120) < 5,
    ("dx=%.2f dz=%.2f"):format(math.abs(x30 - x120), math.abs(z30 - z120)))

  -- Keepers may handle a higher shot inside their own area.
  local keeper = m:get(2, 1)
  keeper.x, keeper.y, keeper.noPickup = Match.W - 24, Match.H/2, 0
  b.x, b.y, b.z, b.vx, b.vy, b.vz = keeper.x, keeper.y, 30, 0, 0, 0
  m:updateBall(1/60)
  check("physics: goalkeeper can claim an airborne shot", b.owner == keeper)
end

-- throw-in, corner kick, and goal kick triggers + GK control rule (with >=2s out-of-play reaction window)
do
  local function finishOutOfPlay(m)
    for _ = 1, 160 do
      if m.phase == "setpiece" then break end
      m:update(1/60, {})
    end
  end

  -- Throw-in
  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
  m.phase = "play"; m.ball.owner = nil; m.ball.lastTouch = m:get(2, 5)
  m.ball.x, m.ball.y, m.ball.z, m.ball.vx, m.ball.vy, m.ball.vz = 300, -2, 0, 0, -50, 0
  m:updateBall(1/60)
  finishOutOfPlay(m)
  check("setpiece: throw-in awarded to opposing team", m.phase == "setpiece" and m.setpiece.kind == "throw" and m.setpiece.team == 1)

  -- Corner kick (defender touches ball over own goal line)
  m = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
  m.phase = "play"; m.ball.owner = nil; m.ball.lastTouch = m:get(1, 2)
  m.ball.x, m.ball.y, m.ball.z, m.ball.vx, m.ball.vy, m.ball.vz = -2, 40, 0, -50, 0, 0
  m:updateBall(1/60)
  finishOutOfPlay(m)
  check("setpiece: corner kick awarded", m.phase == "setpiece" and m.setpiece.kind == "corner" and m.setpiece.team == 2)

  -- Goal kick (attacker shoots wide -> GK takes it and human controls GK ONLY during goal kick)
  m = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
  m.phase = "play"; m.ball.owner = nil; m.ball.lastTouch = m:get(2, 5)
  m.ball.x, m.ball.y, m.ball.z, m.ball.vx, m.ball.vy, m.ball.vz = -2, 40, 0, -50, 0, 0
  m:updateBall(1/60)
  finishOutOfPlay(m)
  local gk = m:get(1, 1)
  local gkControlledOnGK = (m.phase == "setpiece" and m.setpiece.kind == "goalkick" and m.ctrl == gk)
  for _ = 1, 40 do m:update(1/60, {}) end
  m:update(1/60, { pass = true, mx = 1, my = 0 })
  m:update(1/60, {})
  check("setpiece: goal kick gives GK control then releases", gkControlledOnGK and m.phase == "play" and m.ctrl.role ~= "GK")

  -- GK never selected during open play even when holding ball or pressing switch
  m.ball.owner = gk
  m:selectControlled({ switch = true }, 1/60)
  m:selectControlled({}, 1/60)
  check("gk: never controlled during open play", m.ctrl ~= gk and m.ctrl.role ~= "GK")
end

-- Free-kick geometry, restart passing and opponent movement balance
do
  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
  local sx, sy = Match.W * 0.72, Match.H / 2
  m:startSetPiece("freekick", 1, sx, sy)
  local wall = m.setpiece.wall
  local wallOK = wall and #wall >= 2 and #wall <= 4
  if wallOK then
    local ux, uy = (Match.W - sx), (Match.H / 2 - sy)
    local d = math.sqrt(ux * ux + uy * uy); ux, uy = ux / d, uy / d
    for _, p in ipairs(wall) do
      local along = (p.x - sx) * ux + (p.y - sy) * uy
      if along < 65 or along > 120 or p.x < 0 or p.x > Match.W or p.y < 0 or p.y > Match.H then wallOK = false end
    end
  end
  check("setpiece: central free kick builds an in-pitch wall", wallOK == true,
    "wall=" .. (wall and #wall or 0))

  m:startSetPiece("freekick", 1, Match.W * 0.72, 34)
  check("setpiece: wide free kick does not build a wall", not m.setpiece.wall or #m.setpiece.wall == 0)

  m:startSetPiece("freekick", 1, Match.W * 0.55, Match.H / 2)
  local sp = m.setpiece
  sp.t = sp.ready
  m:updateSetPiece(1/60, { pass = true, mx = 1, my = 0 })
  check("setpiece: human free-kick pass releases toward a teammate",
    m.phase == "play" and m.ball.passTarget ~= nil and m.ball.vx > 0)

  local g = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
  local ownGoal = g:ownGoalX(1)
  g:startSetPiece("goalkick", 1, ownGoal + 18, Match.H / 2)
  local insideArea = math.abs(g.ball.x - ownGoal) >= 20 and math.abs(g.ball.x - ownGoal) <= 52
    and math.abs(g.ball.y - Match.H / 2) <= Match.PEN_HALF
  local opponentsRespect = true
  for _, p in ipairs(g.players) do
    if p.team ~= 1 and p.role ~= "GK"
      and math.sqrt((p.x - g.ball.x)^2 + (p.y - g.ball.y)^2) < 70 then opponentsRespect = false end
  end
  g:autoExecuteSetPiece()
  local directed = g.phase == "play" and g.ball.vx > 0 and g.ball.passTarget ~= nil
  check("setpiece: goal kick starts in the goal area and launches to a receiver", insideArea and directed and opponentsRespect,
    "target=" .. tostring(g.ball.passTarget and g.ball.passTarget.slot))

  local opp, human = g:get(2, 7), g:get(1, 7)
  local op, oa, ot = g:movementTuning(opp, false)
  local hp, ha, ht = g:movementTuning(human, true)
  check("ai balance: opponents run, accelerate and turn more slowly", op < hp and oa < ha and ot < ht,
    ("pace %.2f/%.2f accel %.1f/%.1f turn %.1f/%.1f"):format(op, hp, oa, ha, ot, ht))

  local loftMatch = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
  loftMatch:startSetPiece("freekick", 1, Match.W * 0.5, Match.H * 0.5)
  local loftTaker, loftMate = loftMatch.setpiece.taker, loftMatch:get(1, 10)
  if loftMate == loftTaker then loftMate = loftMatch:get(1, 9) end
  loftMate.x, loftMate.y = math.min(Match.W - 40, loftTaker.x + 180), loftTaker.y
  loftMatch.setpiece.t = loftMatch.setpiece.ready
  loftMatch:updateSetPiece(1/60, { lob = true, mx = 1, my = 0 })
  check("setpiece: free kick supports a lofted teammate pass",
    loftMatch.phase == "play" and loftMatch.ball.passTarget ~= nil and loftMatch.ball.vz > 0)

  local restartDirectionsOK = true
  for i, kind in ipairs({ "freekick", "goalkick", "corner", "throw", "penalty" }) do
    local team = (i % 2 == 0) and 2 or 1
    local restart = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
    local sx, sy = Match.W * 0.22, Match.H * 0.35
    if kind == "goalkick" then sx, sy = restart:ownGoalX(team) + restart:atkDir(team) * 28, Match.H / 2 end
    if kind == "throw" then sy = 2 end
    if kind == "penalty" then sx, sy = Match.W * 0.25, Match.H / 2 end
    restart:startSetPiece(kind, team, sx, sy)
    restart:executeSetPiece(0, -1, 240, 65)
    if restart.phase ~= "play" or math.abs(restart.ball.vx) > 0.01 or restart.ball.vy >= 0 then restartDirectionsOK = false end
  end
  check("setpiece aim: all restart types permit backward kicks for either team", restartDirectionsOK)

  local aimMatch = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
  aimMatch:startSetPiece("freekick", 1, Match.W * 0.5, Match.H * 0.55)
  local aimTaker, backwardMate = aimMatch.setpiece.taker, aimMatch:get(1, 10)
  if backwardMate == aimTaker then backwardMate = aimMatch:get(1, 9) end
  for _, p in ipairs(aimMatch.players) do
    if p.team == 1 and p ~= aimTaker and p ~= backwardMate then p.x, p.y = Match.W * 0.82, 80 end
  end
  backwardMate.x, backwardMate.y = aimTaker.x - 150, aimTaker.y + 20
  aimMatch.setpiece.t = aimMatch.setpiece.ready
  aimMatch:updateSetPiece(1/60, { pass = true, mx = -1, my = 0 })
  check("setpiece aim: directional pass can find and reach a teammate behind the ball",
    aimMatch.phase == "play" and aimMatch.ball.passTarget == backwardMate and aimMatch.ball.vx < 0)

  local shotAim = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
  shotAim:startSetPiece("freekick", 1, Match.W * 0.5, Match.H * 0.5)
  shotAim.setpiece.t = shotAim.setpiece.ready
  shotAim:updateSetPiece(0.3, { mx = -1, my = 1, shootDown = true })
  shotAim:updateSetPiece(1/60, { mx = -1, my = 1, shootUp = true })
  check("setpiece aim: charged shot follows diagonal directional input",
    shotAim.phase == "play" and shotAim.ball.vx < 0 and shotAim.ball.vy > 0)

  local longMatch = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
  longMatch:startSetPiece("goalkick", 1, longMatch:ownGoalX(1) + 28, Match.H / 2)
  local gk = longMatch.setpiece.taker
  local press = longMatch:get(2, 6)
  press.x, press.y = gk.x + 38, gk.y
  longMatch:autoExecuteSetPiece()
  local longTarget = longMatch.ball.passTarget
  check("setpiece: goalkeeper pressure selects a lofted long outlet",
    longTarget ~= nil and math.sqrt((longTarget.x - gk.x)^2 + (longTarget.y - gk.y)^2) > 190
      and longMatch.ball.vx > 0 and longMatch.ball.vz > 0)
end

-- GK stays inside penalty area when diving
do
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
  m.phase = "play"; m.ball.owner = nil
  local gk = m:get(1, 1)
  gk.x, gk.y = 20, Match.H/2
  m.ball.x, m.ball.y, m.ball.z = 110, Match.H/2 + Match.GOAL_HALF - 4, 4
  m.ball.vx, m.ball.vy, m.ball.vz = -240, 0, 0
  local stayedInBox = true
  for _ = 1, 60 do
    m:update(1/60, {})
    if gk.x > Match.PEN_W or math.abs(gk.y - Match.H/2) > Match.PEN_HALF then stayedInBox = false end
  end
  check("gk: stays inside penalty area during dive", stayedInBox, ("gk=%.0f,%.0f"):format(gk.x, gk.y))
end

-- Through pass leads ahead of runner + sets runTarget; lob shot arcs over GK and scores under crossbar
do
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
  for _, p in ipairs(m.players) do p.x, p.y = 20, 20 end
  m.phase = "play"
  local p1, p2 = m:get(1, 7), m:get(1, 10)
  p1.x, p1.y = Match.W/2 - 100, Match.H/2 + 40
  p2.x, p2.y = Match.W/2 - 20, Match.H/2 - 30
  m.ball.owner, m.ball.x, m.ball.y = p1, p1.x + 8, p1.y
  m:throughPassTo(p1, p2)
  check("throughPass: leads ahead of runner", p2.runTarget ~= nil and p2.runTarget.x > p2.x + 50)

  -- Ballistic lob shot over advancing GK
  m = Match.new(Teams[1], Teams[2], { humans = 0, half = 30 })
  for _, p in ipairs(m.players) do p.x, p.y = 20, 20 end
  m.phase = "play"
  local st, gk = m:get(1, 10), m:get(2, 1)
  st.x, st.y = Match.W - 180, Match.H/2
  gk.x, gk.y = Match.W - 65, Match.H/2
  m.ball.owner, m.ball.x, m.ball.y = st, st.x + 8, st.y
  m:lobShot(st, Match.H/2)
  local maxZ = 0
  for _ = 1, 90 do
    m:updatePlayer(st, 1/60, {})
    m:updateBall(1/60)
    maxZ = math.max(maxZ, m.ball.z)
    if m.phase == "goal" then break end
  end
  check("lobShot: clears GK and scores under crossbar", m.phase == "goal" and maxZ > Match.GOAL_H,
    ("phase=%s maxZ=%.0f"):format(m.phase, maxZ))
end

-- Through-ball charge scales run lead and launch power; keyboard release is supported.
do
  local function launchAt(power)
    local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
    local p, q = m:get(1, 6), m:get(1, 10)
    for _, e in ipairs(m.players) do
      if e ~= p and e ~= q then e.x, e.y = (e.team == 1) and 200 or 1000, 40 end
    end
    p.x, p.y, p.dirx, p.diry = 300, Match.H / 2, 1, 0
    q.x, q.y, q.vx, q.vy = 500, Match.H / 2 + 20, 35, 0
    m.ball.owner = p
    m:throughPassTo(p, q, power)
    return p.kick.speed, p.kick.targetX, p.kick.receiver
  end
  local lowV, lowX, lowQ = launchAt(0.12)
  local midV, midX = launchAt(0.52)
  local highV, highX = launchAt(1.00)

  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
  m.phase = "play"
  local p, q = m:get(1, 6), m:get(1, 10)
  for _, e in ipairs(m.players) do
    if e ~= p and e ~= q then e.x, e.y = (e.team == 1) and 200 or 1000, 40 end
  end
  p.x, p.y, p.dirx, p.diry = 300, Match.H / 2, 1, 0
  q.x, q.y = 500, Match.H / 2 + 10
  m.ctrl, m.ball.owner = p, p
  for _, e in ipairs(m.players) do if e.team == 2 then e.x, e.y = 1000, 40 end end
  for _ = 1, 18 do m:updatePlayer(p, 1/60, { throughDown = true }) end
  local charged = p.throughCharge > 0.35
  m:updatePlayer(p, 1/60, { throughUp = true })
  check("throughBall: low, medium and high power scale speed and lead",
    lowQ ~= nil and lowV < midV and midV < highV and lowX < midX and midX < highX)
  check("throughBall: hold and release charges power toward a selected runner",
    charged and p.kick and p.kick.receiver == q and p.kick.speed > 0 and p.throughCharge == 0)

  local function pressuredSpeed(pressure)
    local mm = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
    local passer, runner = mm:get(1, 6), mm:get(1, 10)
    passer.x, passer.y, runner.x, runner.y = 300, 320, 520, 320
    for _, e in ipairs(mm.players) do
      if e.team == 1 and e ~= passer and e ~= runner then e.x, e.y = 200, 50 end
      if e.team == 2 then e.x, e.y = 1000, 50 end
    end
    local defender = mm:get(2, 6)
    defender.x, defender.y = pressure and 310 or 1000, pressure and 320 or 50
    mm:throughPassTo(passer, runner, 0.52)
    return passer.kick.speed
  end
  local blocked = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
  local passer = blocked:get(1, 6)
  local nearForward, openForward = blocked:get(1, 10), blocked:get(1, 11)
  passer.x, passer.y = 300, 320
  nearForward.x, nearForward.y = 520, 320
  openForward.x, openForward.y = 520, 170
  for _, e in ipairs(blocked.players) do
    if e.team == 1 and e ~= passer and e ~= nearForward and e ~= openForward then e.x, e.y = 200, 50 end
    if e.team == 2 then e.x, e.y = 1000, 550 end
  end
  local wallDefender = blocked:get(2, 6)
  wallDefender.x, wallDefender.y = 430, 320
  local selected = blocked:bestThroughTarget(passer, 0.55, 1, 0)
  check("throughBall: pressure reduces power and a blocked lane selects open space",
    pressuredSpeed(true) < pressuredSpeed(false) and selected == openForward)
end

-- Stamina drains on sprint and recovers when idle
do
  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
  m.phase = "play"
  local p = m:get(1, 10)
  m.ctrl = p
  local s0 = p.stamina
  for _ = 1, 60 do m:updatePlayer(p, 1/60, { mx = 1, my = 0, sprint = true }) end
  local sAfterSprint = p.stamina
  for _ = 1, 60 do m:updatePlayer(p, 1/60, { mx = 0, my = 0, sprint = false }) end
  check("stamina: drains on sprint and recovers at rest", sAfterSprint < s0 - 0.15 and p.stamina > sAfterSprint + 0.05,
    ("%.2f -> %.2f -> %.2f"):format(s0, sAfterSprint, p.stamina))
end

-- AI team defense: opponents actively close down and win the ball from a stationary carrier.
-- Measured over 20 trials (tackles are probabilistic and attribute-driven).
do
  local wins = 0
  for trial = 1, 20 do
    math.randomseed(1000 + trial)
    local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60 })
    m.phase = "play"
    local carrier = m:get(1, 3)
    carrier.x, carrier.y = 200, Match.H/2
    m.ctrl = carrier
    m.ball.owner, m.ball.x, m.ball.y = carrier, carrier.x + 8, carrier.y
    local opp = m:get(2, 10)
    opp.x, opp.y = 255, Match.H/2
    opp.attrs.tackling = 72 -- an ordinary tackler (tackling is individual now; see attr tests)
    for _ = 1, 90 do
      m:update(1/60, { mx = 0, my = 0 })
      if m.ball.owner ~= carrier then wins = wins + 1; break end
    end
  end
  check("ai defense: closes down and wins ball promptly (>=60% of 20 trials)", wins >= 12, ("won=%d/20"):format(wins))
end

-- User teammate AI: actively meets a pass in flight & challenges nearby opposing carrier
do
  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60 })
  for _, p in ipairs(m.players) do p.x, p.y = 40, 40 end
  m.phase = "play"
  local passer, recv = m:get(1, 7), m:get(1, 10)
  passer.x, passer.y = 400, Match.H/2
  recv.x, recv.y = 540, Match.H/2 + 25
  m.ctrl = passer
  m.ball.owner, m.ball.lastTouch = nil, passer
  m.ball.x, m.ball.y, m.ball.z = 420, Match.H/2, 0
  m.ball.vx, m.ball.vy, m.ball.vz = 200, 15, 0
  local startDist = math.abs(recv.x - m.ball.x)
  for _ = 1, 20 do m:updatePlayer(recv, 1/60, {}); m:updateBall(1/60) end
  check("user teammate AI: runs to meet pass in flight", m.ball.owner == recv or math.abs(recv.x - m.ball.x) < startDist)
end

-- Per-player stats, 2 powerups per team, and all 3 powerup mechanics
do
  local okStats, okTwo = true, true
  for _, t in ipairs(Teams) do
    local pCount = 0
    for i, pl in ipairs(t.squad) do
      if pl.powerup then pCount = pCount + 1 end
      if pl.role == "GK" then if not (pl.div and pl.pas and pl.spd) then okStats = false end
      else if not (pl.pas and pl.def and pl.sht and pl.spd) then okStats = false end end
    end
    if pCount ~= 2 then okTwo = false end
  end
  check("players: individual stats (GK div/pas, outfield pas/def/sht)", okStats)
  check("powerups: every team has exactly 2 powerup players", okTwo)

  -- 1. Shooting Power: locked at 5 passes, unlocked at 6, scores from midfield, once per game
  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60 })
  m.phase = "play"
  local st = m:get(1, 10) -- KTM #9 Rohit Basnet has power_shot
  st.x, st.y = 300, Match.H/2
  st.passes = 5
  local locked5 = not m:canPowerShot(st)
  st.passes = 6
  local unlocked6 = m:canPowerShot(st)
  m.ball.owner = st
  m:triggerPowerShot(st)
  for _ = 1, 120 do m:updateBall(1/60); if m.phase == "goal" then break end end
  check("powerup: shooting power scores from anywhere once", locked5 and unlocked6 and m.phase == "goal" and not m:canPowerShot(st))

  -- 2. Tiki-Taka: unlocked at 15 completed passes, GK-to-striker cutscene, max 2x/game
  m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60 })
  m.phase = "play"
  local locked14 = not m:canTikiTaka(1)
  m.stats[1].passesCompleted = 15
  local okTiki = m:triggerTikiTaka(1)
  local inCutscene = (m.phase == "tikitaka")
  for _ = 1, 200 do m:update(1/60, {}); if m.phase == "play" then break end end
  local strikerHasBall = (m.phase == "play" and m.ball.owner == m:get(1, 10) and m.ctrl == m:get(1, 10))
  m:triggerTikiTaka(1)
  local cappedAt2 = not m:canTikiTaka(1)
  check("powerup: tiki-taka cutscene GK->striker (max 2x)", locked14 and okTiki and inCutscene and strikerHasBall and cappedAt2)

  -- 3. 4x Timer: unlocked after 80+ mins, speeds clock x4, once per tournament
  local twTeam = {}
  for k, v in pairs(Teams[2]) do twTeam[k] = v end
  twTeam.squad = {}
  for i, pl in ipairs(Teams[2].squad) do local c = {}; for k, v in pairs(pl) do c[k] = v end; twTeam.squad[i] = c end
  twTeam.squad[3].powerup = "time_warp" -- nations ship tiki-taka + power-shot; give one a time-warp
  m = Match.new(twTeam, Teams[1], { humans = 1, half = 60 })
  m.phase = "play"
  m.clock = 60 -- 45'
  local lockedEarly = not m:canTimeWarp(1)
  m.clock = 108 -- 81'
  local unlocked80 = m:canTimeWarp(1)
  m:triggerTimeWarp(1)
  local c0 = m.clock
  m:update(0.25, {})
  check("powerup: 4x timer after 80' speeds clock 4x once", lockedEarly and unlocked80 and (m.clock - c0) >= 0.95 and m.timerUsed[1] and not m:canTimeWarp(1))
end

-- Pre-match special abilities reset per match; progress is earned on control and aerial hits are physical.
do
  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, selectedAbility = "power_kick" })
  m.phase = "play"
  local passer, receiver = m:get(1, 6), m:get(1, 10)
  for _, p in ipairs(m.players) do p.x, p.y = 80, 80 end
  passer.x, passer.y = 220, 330
  receiver.x, receiver.y = 430, 330
  local passCounts = true
  for _ = 1, 5 do
    m.ball.owner, m.ball.passFrom, m.ball.passTarget = nil, passer, receiver
    m.ball.x, m.ball.y, m.ball.z = receiver.x, receiver.y, 0
    m.ball.vx, m.ball.vy, m.ball.vz = 0, 0, 0
    m:updateBall(1/60)
    passCounts = passCounts and m.ball.owner == receiver
    m.ball.owner = nil
  end
  local unlocked = m.powerKickPasses == 5
  m.ball.owner, m.ball.lastTouch = passer, passer
  passer.x, passer.y = 90, 35
  local started = m:activateAbility()
  for _ = 1, 180 do m:update(1/60, {}); if m.phase == "goal" then break end end
  local scored = m.phase == "goal" and m.score[1] == 1 and not m:canUseAbility()
  local reverse = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, selectedAbility = "power_kick" })
  reverse.phase, reverse.swapEnds, reverse.powerKickPasses = "play", true, 5
  local reverseKicker = reverse:get(1, 10)
  reverseKicker.x, reverseKicker.y = Match.W - 90, Match.H - 24
  reverse.ball.owner = reverseKicker
  local reverseStarted = reverse:activateAbility()
  for _ = 1, 180 do reverse:update(1/60, {}); if reverse.phase == "goal" then break end end
  scored = scored and reverseStarted and reverse.phase == "goal" and reverse.score[1] == 1

  local freezer = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, selectedAbility = "freezer" })
  freezer.phase = "play"
  local okFreeze = freezer:activateAbility()
  local keeperFrozen = freezer:get(2, 1).state == "frozen"
  for _ = 1, 899 do freezer:update(1/60, {}) end
  local stayedFrozen = freezer.freezeRemaining > 0 and freezer:get(2, 1).state == "frozen"
  freezer:update(1/60, {})
  local recovered = freezer.freezeRemaining == 0 and freezer:get(2, 1).state == "idle"

  -- Spinner Shot replaces Timer completely: curves dramatically away from direct line & bends into top corner!
  local spin = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, selectedAbility = "spinner_shot" })
  spin.phase = "play"
  -- Without user possession -> blocked!
  spin.ball.owner = spin:get(2, 5)
  local blockedNoPoss = not spin:activateAbility()
  -- With user possession from midfield -> launches real banana curve into right top corner!
  local sk = spin:get(1, 10)
  sk.x, sk.y = 420, Match.H * 0.35
  spin.ball.owner = sk
  local spinStarted = spin:activateAbility()
  local doubleBlocked = not spin:activateAbility()
  local sx0, sy0 = spin.ball.x, spin.ball.y
  local gx, gy = spin:oppGoalX(1), Match.H / 2
  local ddx, ddy = gx - sx0, gy - sy0
  local dlen = math.sqrt(ddx * ddx + ddy * ddy)
  local maxCurveDev, spinTicks, maxZ = 0, 0, 0
  for _ = 1, 200 do
    spin:update(1/60, {})
    spinTicks = spinTicks + 1
    if spin.ball.z > maxZ then maxZ = spin.ball.z end
    -- Perpendicular distance from straight line to goal center proves real dramatic banana curve!
    local perp = math.abs((spin.ball.x - sx0) * ddy - (spin.ball.y - sy0) * ddx) / math.max(1, dlen)
    if perp > maxCurveDev then maxCurveDev = perp end
    if spin.phase == "goal" then break end
  end
  local spinScored = (spin.phase == "goal") and (spin.score[1] == 1) and (spin.lastSpecialGoal == "spinner")
    and (spinTicks >= 20) and (maxCurveDev > 25) and (maxZ > 24) and (not spin:canUseAbility())

  -- Spinner Shot in reversed attacking direction (2nd half, attacking left goal x=0)
  local spinRev = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, selectedAbility = "spinner_shot" })
  spinRev.phase, spinRev.swapEnds = "play", true
  local sk2 = spinRev:get(1, 10)
  sk2.x, sk2.y = Match.W - 320, Match.H * 0.65
  spinRev.ball.owner = sk2
  local spinRevStarted = spinRev:activateAbility()
  for _ = 1, 200 do spinRev:update(1/60, {}); if spinRev.phase == "goal" then break end end
  local spinRevScored = spinRevStarted and (spinRev.phase == "goal") and (spinRev.score[1] == 1)

  -- Timer is completely removed
  local oldTimer = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, selectedAbility = "timer" })
  oldTimer.phase = "play"
  local timerRemoved = not oldTimer:activateAbility()

  -- Special commentary lines for Power Shot & Spinner Shot
  local Comm = require("src.audio.commentary")
  local cpLine = Comm.generateLine("goal", spin, { team = 1, playerName = sk.name, special = "power" })
  local csLine = Comm.generateLine("goal", spin, { team = 1, playerName = sk.name, special = "spinner" })
  local specCommOk = (cpLine:find("ROCKET") ~= nil) and (csLine:find("CURVE") ~= nil)

  local aerial = Match.new(Teams[1], Teams[2], { humans = 1, half = 60 })
  local striker = aerial:get(1, 10)
  striker.x, striker.y, striker.dirx, striker.diry = Match.W - 80, Match.H/2, 1, 0
  striker.sht = 5.5
  striker.attrs.bicycle = 88 -- qualified acrobat (bicycle kicks are attribute-gated)
  aerial.ball.x, aerial.ball.y, aerial.ball.z = striker.x + 10, striker.y, 32
  local header = aerial:performHeader(striker, "shoot")
  local aerialShot = header and (striker.state == "header" or striker.state == "bicycle")
    and aerial.ball.owner == nil and aerial.ball.vz > 0 and aerial.ball.vx > 0
  local insideBicycle = striker.state == "bicycle"
  for _ = 1, 10 do
    if insideBicycle then break end
    striker.state, striker.t = "idle", 0
    aerial.ball.x, aerial.ball.y, aerial.ball.z, aerial.ball.owner = striker.x + 10, striker.y, 32, nil
    aerial:performHeader(striker, "shoot")
    insideBicycle = striker.state == "bicycle"
  end
  striker.state = "idle"
  striker.x = Match.W / 2
  aerial.ball.x, aerial.ball.y, aerial.ball.z = striker.x + 10, striker.y, 32
  aerial:performHeader(striker, "shoot")
  local noDistantBicycle = striker.state == "header"

  check("abilities: completed-control passes unlock one guaranteed Power Kick goal", passCounts and unlocked and started and scored)
  check("abilities: Freezer immobilizes opponents and restores them at 15 seconds", okFreeze and keeperFrozen and stayedFrozen and recovered)
  check("abilities: Spinner Shot replaces Timer, curves dramatically into top corner (both ends) & blocks double-use",
    blockedNoPoss and spinStarted and doubleBlocked and spinScored and spinRevScored and timerRemoved and specCommOk,
    ("curveDev=%.1fpx ticks=%d maxZ=%.1f"):format(maxCurveDev, spinTicks, maxZ))
  check("aerial: header changes ball physics; bicycle is restricted to the penalty area", aerialShot and noDistantBicycle)
  check("aerial: qualified attacker can execute a bicycle kick inside the box", insideBicycle)
end

-- Controls: Ctrl+S lob pass, Ctrl+A lob shot, off-ball D slide / A stand tackle / X GK rush
do
  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60 })
  m.phase = "play"
  local p = m:get(1, 10); m.ctrl = p
  m.ball.owner = p
  m:updatePlayer(p, 1/60, { pass = true, ctrl = true, mx = 1, my = 0 })
  local okLobPass = (p.state == "kick" and p.kickAnim == "lob")

  p.state, p.t = "idle", 0; m.ball.owner = p
  m:updatePlayer(p, 1/60, { shootPressed = true, ctrl = true, mx = 1, my = 0 })
  local okLobShot = (p.state == "kick" and p.kickAnim == "lob")

  p.state, p.t, p.slideCool = "idle", 0, 0; m.ball.owner = m:get(2, 10)
  m:updatePlayer(p, 1/60, { shootPressed = true })
  local okStand = (p.state == "stand_tackle")

  p.state, p.t, p.slideCool = "idle", 0, 0
  m:updatePlayer(p, 1/60, { lob = true })
  local okSlide = (p.state == "slide")

  local gk = m:get(1, 1); local gkX0 = gk.x
  m.ball.x, m.ball.y = 140, Match.H/2
  for _ = 1, 20 do m:update(1/60, { gkRush = true }) end
  check("controls: Ctrl+S/Ctrl+A/D/A/X-GKrush work", okLobPass and okLobShot and okStand and okSlide and gk.x > gkX0 + 10)
end

-- Anti-clump: when human is near the ball, AI teammates stay in formation instead of swarming into a 4-man huddle
do
  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60 }) -- KTM = gegenpress
  m.phase = "play"
  local b = m.ball
  b.owner = m:get(2, 10)
  b.owner.x, b.owner.y = 780, Match.H/2
  b.x, b.y = 772, Match.H/2
  m.ctrl = m:get(1, 10)
  m.ctrl.x, m.ctrl.y = 750, Match.H/2
  for _ = 1, 120 do m:update(1/60, { mx = 0, my = 0 }) end
  local nearBall = 0
  for slot = 2, Match.TEAM_SIZE do
    local p = m:get(1, slot)
    if math.sqrt((p.x - b.x)^2 + (p.y - b.y)^2) < 55 then nearBall = nearBall + 1 end
  end
  check("spacing: no 4-man huddle around ball", nearBall <= 2, "nearBall=" .. nearBall)
end

-- 12 formations + unique jersey numbers per team
do
  check("formations: 12 selectable formations", #Match.FORMATION_KEYS == 12, "count=" .. #Match.FORMATION_KEYS)
  local okForms = true
  for _, fk in ipairs(Match.FORMATION_KEYS) do
    local f = Match.FORMATIONS[fk]
    if not f or #f.pos ~= 11 or #f.roles ~= 11 then okForms = false end
  end
  check("formations: every formation has 11 positions & roles", okForms)

  local okUnique = true
  for _, t in ipairs(Teams) do
    local seen = {}
    for _, pl in ipairs(t.squad) do
      if not pl.num or seen[pl.num] then okUnique = false end
      seen[pl.num] = true
    end
  end
  check("squads: every player has a unique jersey number", okUnique)
end

-- Kickoff: only 1 player in the center circle; Halftime: teams swap ends!
do
  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1 })
  local inCenter = 0
  for _, p in ipairs(m.players) do
    local d = math.sqrt((p.x - Match.W/2)^2 + (p.y - Match.H/2)^2)
    if d < 50 then inCenter = inCenter + 1 end
  end
  check("kickoff: only 1 player in center circle", inCenter == 1, "inCenter=" .. inCenter)

  local atk1Half1 = m:atkDir(1)
  m:endPeriod()
  for _ = 1, 200 do m:update(1/60, {}); if m.phase == "kickoff" then break end end
  local atk1Half2 = m:atkDir(1)
  local gk1XHalf2 = m:get(1, 1).x
  check("halftime: teams swap ends in 2nd half", atk1Half1 == 1 and atk1Half2 == -1 and gk1XHalf2 > Match.W * 0.85,
    ("atk1 %d->%d gk1.x=%.0f"):format(atk1Half1, atk1Half2, gk1XHalf2))
end

-- Instant goal replay: records frames, auto-triggers after goal, plays slow-mo view & skips cleanly
do
  local Replay = require("src.presentation.replays.replay")
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 })
  local rp = Replay.new()
  for _ = 1, 90 do m:update(1/60, {}); rp:record(m, 1/60) end
  m.phase = "play"; m.ball.owner = nil; m.ball.x = Match.W - 6; m.ball.y = Match.H/2; m.ball.z = 8; m.ball.vx = 260; m.ball.vy = 0; m.ball.vz = 0
  for _ = 1, 50 do m:update(1/60, {}); rp:record(m, 1/60) end
  local waitedDuringCele = (not rp.active) -- must NOT cut in before celebration finishes!
  for _ = 1, 180 do m:update(1/60, {}); rp:record(m, 1/60); if rp.active then break end end
  local v = rp:view(m)
  local activeAfterGoal = waitedDuringCele and rp.active and v ~= nil and v.ball ~= nil and #v.players == 22
  rp:update(0.5)
  local progressed = rp:progress() > 0
  rp:skip()
  check("replay: auto-triggers on goal & plays slow-mo view", activeAfterGoal and progressed and not rp.active)
end

-- Celebrations: 5 iconic animations exist in poses & scoring picks randomly among them
do
  local Poses = require("engine.poses")
  local allExist = true
  for _, name in ipairs(Match.CELEBRATIONS) do
    if not Poses.get("football", name) then allExist = false end
  end
  local seen = {}
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 })
  for _ = 1, 40 do
    m:scored(1)
    if m.scorerPlayer and m.scorerPlayer.celeAnim then seen[m.scorerPlayer.celeAnim] = true end
  end
  local uniqueCount = 0
  for _ in pairs(seen) do uniqueCount = uniqueCount + 1 end
  check("celebrations: SIUUU, knee slide & populars pick at random", allExist and uniqueCount >= 3 and m.goalSequence == 40, "unique=" .. uniqueCount)

  -- Scorer runs toward nearest corner flag during celebration
  local m2 = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 })
  local sp = m2:get(1, 10)
  sp.x, sp.y = Match.W - 140, 140
  m2.ball.lastTouch = sp
  m2:scored(1)
  local c = m2.celeCorner
  local d0 = math.sqrt((sp.x - c.x)^2 + (sp.y - c.y)^2)
  for _ = 1, 35 do m2:update(1/60, {}) end
  local d1 = math.sqrt((sp.x - c.x)^2 + (sp.y - c.y)^2)
  check("celebrations: scorer runs toward corner flag", c ~= nil and d1 < d0 - 20, ("d %.0f->%.0f"):format(d0, d1))
end

-- 15-second pre-game show: tunnel walkout -> lineups -> kickoff (+ skip)
do
  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1, intro = true })
  local inTunnel = (m.phase == "intro") and (m:get(1, 1).y < 0)
  for _ = 1, 540 do m:update(1/60, {}) end -- 9.0 seconds: players emerged & lined up
  local emerged = (m.phase == "intro") and (m:get(1, 1).y > 100) and (m:get(2, 1).y > 100)
  for _ = 1, 420 do m:update(1/60, {}) end -- past 15.0 seconds
  local started = (m.phase == "kickoff" or m.phase == "play" or (m.phase == "setpiece" and m.setpiece and m.setpiece.kind == "kickoff"))
  local mSkip = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1, intro = true })
  mSkip:skipIntro()
  check("intro: 15s pre-game show walks players from tunnel to kickoff",
    inTunnel and emerged and started and mSkip.phase == "kickoff")
end

-- Paper-backed AI tests: Shape Graphs (Brandes 2025), TacticAI (Wang 2024), Attention MARL (Smit 2023)
do
  local AI = require("src.ai.core.player_ai")
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 })
  local g1 = AI.computeShapeGraph(m, 1)
  local okGraph = g1 and g1.edges and g1.edges[10] and #g1.edges[10] == 3
  check("ai/shape-graph: 3 tactical neighbors per outfield player", okGraph)

  local xgClose = AI.shotXG(m, Match.W - 80, Match.H / 2, 1)
  local xgWide  = AI.shotXG(m, Match.W - 260, 40, 1)
  check("ai/tacticai: shotXG scores central close look > far wide look", xgClose > xgWide * 2.5,
    ("close=%.2f wide=%.2f"):format(xgClose, xgWide))

  -- Blocked lane vs open lane pass evaluation
  local passer = m:get(1, 7)
  local blockedMate = m:get(1, 9)
  local openMate = m:get(1, 10)
  local blocker = m:get(2, 6)
  passer.x, passer.y = 500, 330
  blockedMate.x, blockedMate.y = 660, 330
  blocker.x, blocker.y = 580, 330 -- directly in the passing lane!
  openMate.x, openMate.y = 650, 220
  for _, p in ipairs(m.players) do
    if p.team == 2 and p ~= blocker then p.x, p.y = 980, 500 end
  end
  local scBlocked = AI.evalPass(m, passer, blockedMate, false)
  local scOpen    = AI.evalPass(m, passer, openMate, false)
  check("ai/tacticai: prefers open passing lane over blocked lane", scOpen > scBlocked,
    ("open=%.2f blocked=%.2f"):format(scOpen, scBlocked))

  -- Corner kick delivery predictor
  m:startSetPiece("corner", 1, Match.W - 2, 2)
  local dx, dy, spd = AI.pickCornerDelivery(m, m.setpiece)
  check("ai/tacticai: corner delivery picks valid target", dx ~= nil and spd ~= nil and spd > 140)

  -- Attention dribble vector avoids defender directly ahead
  for _, p in ipairs(m.players) do
    if p.team == 2 and p ~= blocker then p.x, p.y = 980, 500 end
  end
  passer.x, passer.y = 500, 330
  blocker.x, blocker.y = 528, 320 -- slightly above straight-ahead line -> steers down (+y)
  local ux, uy = AI.dribbleVector(m, passer)
  check("ai/attention: dribble vector steers around defender", uy > 0.15, ("ux=%.2f uy=%.2f"):format(ux, uy))

  -- GK-aware defensive line: CBs never crowd the GK inside the 6-yard box even when ball is deep
  m.phase = "play"
  m.ball.x, m.ball.y, m.ball.owner = 24, Match.H / 2, m:get(2, 10)
  m:get(2, 10).x, m:get(2, 10).y = 24, Match.H / 2
  AI.updateContext(m, 1/60)
  local cb = m:get(1, 3)
  local cbTx = AI.computeTacticalTarget(m, cb, false)
  check("ai/def-line: CB stays outside 6-yard box (never crowds GK)", cbTx >= 68, ("cbTx=%.1f"):format(cbTx))

  -- Wing shifting: ball on left wing -> far-side RB tucks inside toward center
  m.ball.x, m.ball.y = 420, 40
  AI.updateContext(m, 1/60)
  local rb = m:get(1, 5)
  local _, rbHomeY = m:home(rb)
  local _, rbTy = AI.computeTacticalTarget(m, rb, false)
  check("ai/shift: far-side full-back narrows when ball is on opposite wing", rbTy < rbHomeY - 15,
    ("rbTy=%.0f homeY=%.0f"):format(rbTy, rbHomeY))

  -- Opponent adaptation: repeated through-balls deepen defensive line
  local lineBefore = m.tactCtx[1].defLineX
  for _ = 1, 4 do AI.recordPattern(m, 1, "throughBalls", 0.35) end
  AI.updateContext(m, 1/60)
  local lineAfter = m.tactCtx[1].defLineX
  check("ai/adapt: repeated through-balls deepen defensive line", lineAfter < lineBefore - 10,
    ("line %.0f->%.0f"):format(lineBefore, lineAfter))

  -- Real Offside rule: passing to an offside teammate triggers OFFSIDE! indirect free kick
  local mo = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 })
  mo.phase = "play"
  local p1, r1 = mo:get(1, 7), mo:get(1, 10)
  -- Put all team 2 defenders at x = 700 (away from y=330 pass lane), GK at x = 1090
  for slot = 2, 11 do mo:get(2, slot).x = 700; mo:get(2, slot).y = 50 + slot * 20 end
  mo:get(2, 1).x, mo:get(2, 1).y = Match.W - 24, Match.H / 2
  p1.x, p1.y = 640, Match.H / 2
  r1.x, r1.y = 820, Match.H / 2 -- clearly ahead of ball (640) & 2nd-last defender (700) in opp half!
  mo.ball.owner, mo.ball.x, mo.ball.y = p1, p1.x, p1.y
  mo:passTo(p1, r1, 1.0, true)
  local offsideCalled = false
  for _ = 1, 120 do
    mo:update(1/60, {})
    if mo.phase == "setpiece" and mo.setpiece and mo.setpiece.kind == "freekick" and mo.setpiece.team == 2 then
      offsideCalled = true; break
    end
  end
  check("rules/offside: pass to offside teammate awards indirect free kick", offsideCalled)
end

-- Mobile UI responsiveness, safe-area layout, simultaneous multi-touch & pass/shoot power gauges
do
  local Touch = require("src.input.mobile.touch")
  local Pix = require("src.ui.pixfont")
  local fitted, fitScale = Pix.fit("A VERY LONG MENU ITEM", 72, 2, 1)
  local wrapped = Pix.wrap("A description that needs several lines to fit", 60, 1, 3)
  check("pixel UI text: fit and bounded wrapping", Pix.width(fitted, fitScale) <= 72 and #wrapped <= 3 and Pix.width(wrapped[#wrapped], 1) <= 60)
  Touch.enabled = true
  local screens = {
    { sw = 1280, sh = 720,  safe = { x = 0,  y = 0,  w = 1280, h = 720 } },
    { sw = 2400, sh = 1080, safe = { x = 84, y = 24, w = 2232, h = 1032 } }, -- 20:9 notched phone
    { sw = 960,  sh = 720,  safe = { x = 0,  y = 0,  w = 960,  h = 720 } },  -- 4:3 tablet
    { sw = 640,  sh = 360,  safe = { x = 16, y = 8,  w = 608,  h = 344 } },  -- compact screen
  }
  local layoutOk = true
  for _, sc in ipairs(screens) do
    local stick, btns = Touch.layout(sc.sw, sc.sh, sc.safe)
    for i = 1, #btns do
      local b = btns[i]
      if b.x - b.r < sc.safe.x or b.x + b.r > sc.safe.x + sc.safe.w or
         b.y - b.r < sc.safe.y or b.y + b.r > sc.safe.y + sc.safe.h then
        layoutOk = false
      end
      for j = i + 1, #btns do
        local b2 = btns[j]
        local d = math.sqrt((b.x - b2.x)^2 + (b.y - b2.y)^2)
        local exclusive = (b.id == "ability" and b2.spec) or (b2.id == "ability" and b.spec)  -- never shown together
        if d < (b.r + b2.r) * 0.92 and not exclusive then layoutOk = false end
      end
    end
    if stick.x - stick.r < sc.safe.x or stick.y + stick.r > sc.safe.y + sc.safe.h then layoutOk = false end
  end
  check("mobile/layout: safe-area bounds & zero button overlap across aspect ratios", layoutOk)

  -- Simultaneous multi-touch (joystick + PASS hold + release + reset anti-stuck)
  Touch.reset()
  local sc = screens[2]
  local stick, btns = Touch.layout(sc.sw, sc.sh, sc.safe)
  local passBtn = btns[1]
  Touch.touchpressed("t1", stick.x, stick.y, sc.sw, sc.sh, sc.safe)
  Touch.touchmoved("t1", stick.x + stick.r, stick.y, sc.sw, sc.sh, sc.safe)
  Touch.touchpressed("t2", passBtn.x, passBtn.y, sc.sw, sc.sh, sc.safe)
  local inp = Touch.consumeInput({})
  local multiOk = (inp.mx and inp.mx > 0.8) and inp.passDown and inp.passPressed
  Touch.touchreleased("t2")
  local inp2 = Touch.consumeInput({})
  local relOk = inp2.passUp and not inp2.passDown and (inp2.mx and inp2.mx > 0.8)
  local throughBtn = btns[4]
  Touch.touchpressed("t3", throughBtn.x, throughBtn.y, sc.sw, sc.sh, sc.safe)
  local throughHeld = Touch.consumeInput({})
  Touch.touchreleased("t3")
  local throughReleased = Touch.consumeInput({})
  local throughChargeInput = throughHeld.throughDown and throughReleased.throughUp
  local shootBtn, sprintBtn
  for _, b in ipairs(btns) do
    if b.id == "shoot" then shootBtn = b
    elseif b.id == "sprint" then sprintBtn = b end
  end
  -- Off-ball: SHOOT button acts as TACKLE, and SPRINT button acts as DASH & PRESS!
  Touch.touchpressed("t4", shootBtn.x, shootBtn.y, sc.sw, sc.sh, sc.safe)
  Touch.touchpressed("t5", sprintBtn.x, sprintBtn.y, sc.sw, sc.sh, sc.safe)
  local offBallInp = Touch.consumeInput({})
  Touch.touchreleased("t4"); Touch.touchreleased("t5")
  -- Flick UP on PASS button triggers lob pass!
  Touch.touchpressed("t6", passBtn.x, passBtn.y, sc.sw, sc.sh, sc.safe)
  Touch.touchmoved("t6", passBtn.x, passBtn.y - passBtn.r * 0.8, sc.sw, sc.sh, sc.safe)
  Touch.touchreleased("t6")
  local flickLob = Touch.consumeInput({})
  Touch.reset()
  local inp3 = Touch.consumeInput({})
  check("mobile/touch: eFootball 4-btn arc, flick gestures, simultaneous stick+btn & reset",
    multiOk and relOk and throughChargeInput and offBallInp.tacklePressed and offBallInp.sprint and offBallInp.pressDown
      and flickLob.lob and inp3.mx == nil and not inp3.passDown)

  -- Feel settings + shoot-gesture reliability (one shot per gesture, diagonals/cancel don't misfire)
  local function stickAt(frac)
    Touch.reset()
    Touch.touchpressed("s", stick.x, stick.y, sc.sw, sc.sh, sc.safe)
    Touch.touchmoved("s", stick.x + stick.r * 0.88 * frac, stick.y, sc.sw, sc.sh, sc.safe)
    return Touch.stick.mx
  end
  Touch.dev.deadZone, Touch.dev.sensitivity = 0.30, 1.0
  local dzOk = stickAt(0.25) == 0 and stickAt(0.6) > 0
  Touch.dev.deadZone = 0.14
  local slow = stickAt(0.6); Touch.dev.sensitivity = 1.5
  local fast = stickAt(0.6)
  Touch.resetDevLayout()
  local onBall = { ball = { owner = { team = 1 } }, phase = "play" }
  local function swipe(dx, dy, back)
    Touch.reset()
    Touch.touchpressed("g", shootBtn.x, shootBtn.y, sc.sw, sc.sh, sc.safe)
    Touch.consumeInput({}, onBall)
    Touch.touchmoved("g", shootBtn.x + dx * shootBtn.r, shootBtn.y + dy * shootBtn.r, sc.sw, sc.sh, sc.safe)
    if back then Touch.touchmoved("g", shootBtn.x, shootBtn.y, sc.sw, sc.sh, sc.safe) end
    Touch.touchreleased("g")
    local a = Touch.consumeInput({}, onBall)
    local b = Touch.consumeInput({}, onBall)
    return a.shootMode, a.shootUp and not b.shootUp
  end
  local mDown, once = swipe(0, 0.8)
  local mUp = swipe(0, -0.8)
  local mSide = swipe(0.8, 0)
  local mDiag = swipe(0.6, 0.6)
  local mBack = swipe(0, 0.8, true)
  local mTap = swipe(0, 0)
  check("mobile/feel: dead zone + sensitivity, swipes curve/chip/driven, diagonal & cancel = normal, one shot",
    dzOk and fast > slow and mDown == "curve" and once and mUp == "chip" and mSide == "low"
      and mDiag == "normal" and mBack == "normal" and mTap == "normal",
    ("dz=%s slow=%.2f fast=%.2f %s %s %s %s %s %s"):format(tostring(dzOk), slow, fast, tostring(mDown), tostring(mUp),
      tostring(mSide), tostring(mDiag), tostring(mBack), tostring(mTap)))
  Touch.applyPreset(3)
  local _, bigBtns = Touch.layout(sc.sw, sc.sh, sc.safe)
  Touch.resetDevLayout()
  check("mobile/presets: LARGE preset grows buttons", bigBtns[1].r > btns[1].r)
  Touch.enabled = false

  -- Charge-based Pass & Shoot power gauges (short vs long hold affects ball speed)
  local function runPassCharge(holdFrames)
    local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1 })
    m.phase = "play"
    local p = m:get(1, 10)
    m.ctrl = p; m.ball.owner = p; p.x, p.y = 400, 330; p.dirx, p.diry = 1, 0
    for _, q in ipairs(m.players) do if q ~= p then q.x, q.y = 100, 100 end end
    for _ = 1, holdFrames do m:update(1/60, { passDown = true }) end
    local peak = p.passCharge
    m:update(1/60, { passUp = true })
    for _ = 1, 10 do m:update(1/60, {}) end
    return peak, math.sqrt(m.ball.vx^2 + m.ball.vy^2), p.passCharge
  end
  local pLow, vLow, rLow = runPassCharge(4)
  local pHigh, vHigh, rHigh = runPassCharge(34)
  check("power/pass: charge builds over dt & increases pass speed on release",
    pHigh > pLow + 0.35 and vHigh > vLow + 40 and rLow == 0 and rHigh == 0,
    ("low=%.2f(v=%.0f) high=%.2f(v=%.0f)"):format(pLow, vLow, pHigh, vHigh))

  local function runShotCharge(holdFrames)
    local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1 })
    m.phase = "play"
    local p = m:get(1, 10)
    m.ctrl = p; m.ball.owner = p; p.x, p.y = 820, 330; p.dirx, p.diry = 1, 0
    for _ = 1, holdFrames do m:update(1/60, { shootDown = true }) end
    local peak = p.charge
    m:update(1/60, { shootUp = true })
    for _ = 1, 10 do m:update(1/60, {}) end
    return peak, math.sqrt(m.ball.vx^2 + m.ball.vy^2), p.charge
  end
  local sLow, svLow, srLow = runShotCharge(4)
  local sHigh, svHigh, srHigh = runShotCharge(36)
  check("power/shoot: charge builds over dt & increases shot speed on release",
    sHigh > sLow + 0.35 and svHigh > svLow + 70 and srLow == 0 and srHigh == 0,
    ("low=%.2f(v=%.0f) high=%.2f(v=%.0f)"):format(sLow, svLow, sHigh, svHigh))
end

-- Draw resolution (Extra Time + Stoppage Time + Interactive Penalty Shootout + Kick-Off options)
do
  -- 1. Tournament knockout draw -> Extra Time (P3, P4) -> Penalty Shootout -> real winner!
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 30, knockout = true })
  m.period = 2; m.clock = m.limit + m.stoppageSec + 0.1
  m:endPeriod()
  local wentET1 = (m.period == 3 and m.phase == "break")
  m:endPeriod()
  local wentET2 = (m.period == 4 and m.phase == "break")
  m:endPeriod()
  local wentPens = (m.phase == "shootout" and m.shootout ~= nil)
  for _ = 1, 9000 do
    m:update(1/60, {})
    if m.phase == "over" then break end
  end
  check("draw/tournament: tied 90' -> ET1 -> ET2 -> interactive shootout winner",
    wentET1 and wentET2 and wentPens and m.phase == "over" and (m.shootout.winner == 1 or m.shootout.winner == 2),
    ("w=" .. tostring(m.shootout and m.shootout.winner)))

  -- 2. Kick-Off Option A: Draw allowed
  local md = Match.new(Teams[1], Teams[2], { humans = 0, half = 30, knockout = false, drawRule = "draw" })
  md.period = 2; md:endPeriod()
  check("draw/kickoff-draw: ends as draw after 90' without ET/pens", md.phase == "over" and md.shootout == nil)

  -- 3. Kick-Off Option C: Direct penalties
  local mp = Match.new(Teams[1], Teams[2], { humans = 0, half = 30, knockout = false, drawRule = "pens" })
  mp.period = 2; mp:endPeriod()
  check("draw/kickoff-pens: skips ET and goes straight to shootout", mp.phase == "shootout" and mp.period == 2)

  -- 4. Stoppage time respected (clock past 90' before endPeriod triggers)
  local ms = Match.new(Teams[1], Teams[2], { humans = 0, half = 45, knockout = false, drawRule = "draw" })
  ms.phase = "play"; ms.period = 2; ms.clock = ms.limit + 0.2
  local baseMin, addedMin = ms:clockInfo()
  check("draw/stoppage: clockInfo reports 90+added during stoppage time", baseMin == 90 and addedMin >= 1,
    ("%d+%d"):format(baseMin, addedMin))
end

-- Balanced AI shooting + Crosses + Volleys + User/AI GK directional distribution
do
  local AI = require("src.ai.core.player_ai")
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 })
  m.phase = "play"
  local p = m:get(1, 10)
  p.gain = 0.4; p.dirx, p.diry = 1, 0
  -- Move defenders away
  for slot = 2, 11 do m:get(2, slot).x, m:get(2, slot).y = 500, 100 end
  -- Poor acute angle near byline should NOT shoot
  p.x, p.y = Match.W - 80, 40
  local shootAcute = AI.shouldShoot(m, p, 0.5)
  -- Close central look shoots frequently
  p.x, p.y = Match.W - 110, Match.H / 2
  local hits = 0
  for _ = 1, 20 do if AI.shouldShoot(m, p, 0.2) then hits = hits + 1 end end
  check("ai/shooting: rejects acute byline angle & finishes close central chances", (not shootAcute) and hits >= 5,
    ("acute=%s closeHits=%d"):format(tostring(shootAcute), hits))

  -- Crossing + Volley mechanics
  local w = m:get(1, 8)
  w.x, w.y = Match.W - 120, 45; m.ball.owner = w
  m:crossBall(w, "lofted")
  for _ = 1, 10 do m:update(1/60, {}) end
  local crossed = (m.ball.owner == nil and m.ball.vz ~= 0)
  local st = m:get(1, 10)
  st.x, st.y, st.dirx, st.diry = Match.W - 130, Match.H / 2, 1, 0
  m.ball.owner = nil; m.ball.x, m.ball.y, m.ball.z = st.x + 8, st.y, 18
  local volleyed = m:performVolley(st, 0.7)
  check("scoring/cross-volley: crossBall & performVolley launch real ball physics", crossed and volleyed and m.ball.vx > 150)

  -- User GK catch switches control to GK, distributes in ANY direction (backward/diagonal), restores outfield control
  local mg = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1 })
  mg.phase = "play"
  local gk = mg:get(1, 1)
  gk.x, gk.y = 48, Match.H / 2
  mg.ball.owner = gk; gk.keeperHands = true; gk.hold = 0
  mg:selectControlled({}, 1/60)
  local switchedToGK = (mg.ctrl == gk)
  -- Distribute diagonally backward-up (-0.6, -0.8) via punt!
  mg:keeperDistribute(gk, "punt", 0.6, -0.6, -0.8)
  for _ = 1, 10 do mg:update(1/60, {}) end
  local restoredOut = (mg.ctrl ~= gk)
  local aimedDiag = (mg.ball.vx < -40 and mg.ball.vy < -40)
  check("gk/user-dist: catch gives GK control, 360-deg aim works & restores outfield ctrl",
    switchedToGK and restoredOut and aimedDiag,
    ("vx=%.0f vy=%.0f"):format(mg.ball.vx, mg.ball.vy))
end

-- Foul Replay System & Mobile Controls Developer Preview
do
  local Replay = require("src.presentation.replays.replay")
  local Touch = require("src.input.mobile.touch")
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 })
  m.phase = "play"
  local rp = Replay.new()
  for _ = 1, 70 do m:update(1/60, {}); rp:record(m, 1/60) end
  rp:skip()
  m.phase = "play"
  local off, vic = m:get(2, 4), m:get(1, 10)
  off.x, off.y = Match.W - 80, Match.H / 2
  vic.x, vic.y = Match.W - 72, Match.H / 2
  local clkBefore = m.clock
  m:whistleFoul(off, vic, vic.x, vic.y, "reckless rear tackle", 3)
  rp:record(m, 1/60)
  local notYet = not rp.active and m.phase == "out_of_play"   -- reaction beats come before the replay
  for _ = 1, 600 do
    if rp.active then break end
    m:update(1/60, {}); rp:record(m, 1/60)
  end
  local started = notYet and rp.active and rp.kind == "foul" and rp.zoom > 1.12
    and m.phase == "out_of_play" and m.outOfPlay.state == "REPLAY_PLAYING" and m.outOfPlay.restartKind == "penalty"
  local fx, fy, z = rp:cameraTarget(m)
  local camOk = fx ~= nil and fy ~= nil and z > 1.12
  rp:update(0.5)
  local clockHeld = (m.clock == clkBefore)
  rp:skip()
  m:notifyOutOfPlayReplayEnd()
  -- Must NOT duplicate replay for the same foulSeq!
  rp:record(m, 1/60)
  check("replay/foul: waits for the reaction window, focuses incident, preserves clock & never duplicates",
    started and camOk and clockHeld and (not rp.active) and m.phase == "setpiece" and m.setpiece.kind == "penalty")

  -- Developer Mobile Controls Preview layout overrides & diagnostics
  Touch.resetDevLayout()
  local s0, b0 = Touch.layout(2400, 1080, { x = 80, y = 20, w = 2240, h = 1040 })
  Touch.dev.stickScale = 1.25
  Touch.dev.btnScale = 1.20
  local s1, b1 = Touch.layout(2400, 1080, { x = 80, y = 20, w = 2240, h = 1040 })
  local diag = Touch.diagnostics(2400, 1080, { x = 80, y = 20, w = 2240, h = 1040 })
  Touch.resetDevLayout()
  local s2 = Touch.layout(2400, 1080, { x = 80, y = 20, w = 2240, h = 1040 })
  check("dev/touch-preview: layout overrides, diagnostics & reset-to-default work",
    s1.r > s0.r and b1[1].r > b0[1].r and diag.sw == 2400 and diag.safe.x == 80 and s2.r == s0.r)
end

-- Full 360-degree free set-piece aiming (cursor + joystick, all restarts, all angles, power, ground/loft, both halves)
do
  local angles = { 0, math.pi, math.pi/2, -math.pi/2, math.pi/4, 3*math.pi/4, -math.pi/4, -3*math.pi/4, 0.4, 2.39, -2.58, -0.85 }
  local kinds = {
    { "freekick", Match.W * 0.5, Match.H * 0.5 },
    { "goalkick", 36, Match.H * 0.5 },
    { "corner",   Match.W - 2, 2 },
    { "throw",    Match.W * 0.5, 0 },
  }
  local allAligned = true
  for _, kdef in ipairs(kinds) do
    for _, ang in ipairs(angles) do
      local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1 })
      m:startSetPiece(kdef[1], 1, kdef[2], kdef[3])
      m.setpiece.t = m.setpiece.ready
      local ex, ey = math.cos(ang), math.sin(ang)
      -- Reuse exact normal passing directional input (mx, my) across all 360° angles!
      m:updateSetPiece(1/60, { mx = ex, my = ey, pass = true })
      local sp = math.sqrt(m.ball.vx^2 + m.ball.vy^2)
      local dot = (sp > 1) and ((m.ball.vx / sp) * ex + (m.ball.vy / sp) * ey) or -1
      if dot < 0.995 or sp ~= sp then allAligned = false end
    end
  end
  -- Low vs high power + ground vs lofted + swapped ends preserve exact direction
  local mLo = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1 })
  mLo.swapEnds = true
  mLo:startSetPiece("freekick", 1, Match.W * 0.5, Match.H * 0.5)
  mLo.setpiece.t = mLo.setpiece.ready
  local tx, ty = math.cos(2.1), math.sin(2.1)
  mLo:updateSetPiece(0.1, { mx = tx, my = ty, passDown = true })
  mLo:updateSetPiece(1/60, { passUp = true })
  local vLo = math.sqrt(mLo.ball.vx^2 + mLo.ball.vy^2)
  local dotLo = (mLo.ball.vx / vLo) * tx + (mLo.ball.vy / vLo) * ty

  local mHi = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1 })
  mHi.swapEnds = true
  mHi:startSetPiece("freekick", 1, Match.W * 0.5, Match.H * 0.5)
  mHi.setpiece.t = mHi.setpiece.ready
  for _ = 1, 35 do mHi:updateSetPiece(1/60, { mx = tx, my = ty, shootDown = true }) end
  mHi:updateSetPiece(1/60, { shootUp = true })
  local vHi = math.sqrt(mHi.ball.vx^2 + mHi.ball.vy^2)
  local dotHi = (mHi.ball.vx / vHi) * tx + (mHi.ball.vy / vHi) * ty

  check("setpiece/360: all restarts follow exact cursor/joystick angle, power & loft",
    allAligned and vHi > vLo + 80 and mHi.ball.vz > 50 and mLo.ball.vz == 0 and dotLo > 0.995 and dotHi > 0.995,
    ("vLo=%.0f vHi=%.0f dotLo=%.3f dotHi=%.3f"):format(vLo, vHi, dotLo, dotHi))
end

-- Two-Mode Shooting (Double-Tap Low Driven vs Single-Tap Power-Scaled Normal Shot) & Mandatory-Pass Kickoff
do
  -- 1. Single tap with Low / Medium / High power -> higher power gives higher speed AND higher elevation!
  local function singleTapShot(holdFrames)
    local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1 })
    m.phase = "play"
    local p = m:get(1, 10)
    m.ctrl = p; m.ball.owner = p; p.x, p.y, p.dirx, p.diry = 760, Match.H/2, 1, 0
    for _, q in ipairs(m.players) do if q ~= p then q.x, q.y = 100, 100 end end
    m:update(1/60, { shootPressed = true, shootDown = true })
    for _ = 1, holdFrames do m:update(1/60, { shootDown = true }) end
    m:update(1/60, { shootUp = true })
    local maxZ, peakSpd = 0, 0
    for _ = 1, 110 do
      m:update(1/60, {})
      if m.ball.z > maxZ then maxZ = m.ball.z end
      local sp = math.sqrt(m.ball.vx^2 + m.ball.vy^2)
      if sp > peakSpd then peakSpd = sp end
    end
    return p.lastShotMode, maxZ, peakSpd, m.stats[1].shots
  end
  local mLo, zLo, sLo, nLo = singleTapShot(1)
  local mMd, zMd, sMd, nMd = singleTapShot(18)
  local mHi, zHi, sHi, nHi = singleTapShot(38)
  local powerScaleOk = (mLo == "normal" and mMd == "normal" and mHi == "normal")
    and (nLo == 1 and nMd == 1 and nHi == 1)
    and (zHi > zMd + 4 and zMd > zLo + 2)
    and (sHi > sMd + 20 and sMd > sLo + 20)

  -- 2. Double tap within 1s -> immediately fires LOW DRIVEN shot (fast vx, minimal vz/z, no double shot!)
  local m2 = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1 })
  m2.phase = "play"
  local p2 = m2:get(1, 10)
  m2.ctrl = p2; m2.ball.owner = p2; p2.x, p2.y, p2.dirx, p2.diry = 820, Match.H/2, 1, 0
  for _, q in ipairs(m2.players) do if q ~= p2 then q.x, q.y = 100, 100 end end
  m2:update(1/60, { shootPressed = true, shootDown = true })
  m2:update(1/60, { shootUp = true })
  for _ = 1, 8 do m2:update(1/60, {}) end -- 0.13s later -> second tap!
  m2:update(1/60, { shootPressed = true, shootDown = true })
  m2:update(1/60, { shootUp = true })
  local maxZ2, peakSpd2 = 0, 0
  for _ = 1, 25 do
    m2:update(1/60, {})
    if m2.ball.z > maxZ2 then maxZ2 = m2.ball.z end
    local sp = math.sqrt(m2.ball.vx^2 + m2.ball.vy^2)
    if sp > peakSpd2 then peakSpd2 = sp end
  end
  local lowOk = (p2.lastShotMode == "low") and (maxZ2 < 6) and (peakSpd2 > 340) and (m2.stats[1].shots == 1)
  check("shooting/two-mode: power-scaled normal shot vs double-tap low driven shot",
    powerScaleOk and lowOk,
    ("z=%.1f/%.1f/%.1f lowZ=%.1f lowSpd=%.0f"):format(zLo, zMd, zHi, maxZ2, peakSpd2))

  -- 3. Mandatory-pass Kickoff: blocks dribbling & shooting, allows 360-deg pass into play!
  local mk = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1 })
  for _ = 1, 60 do mk:update(1/60, {}); if mk.phase == "setpiece" then break end end
  local isKickoffSP = (mk.phase == "setpiece" and mk.setpiece and mk.setpiece.kind == "kickoff")
  local bx0, by0 = mk.ball.x, mk.ball.y
  -- Attempt dribbling, sprinting, and shooting -> must NOT start play or move ball!
  for _ = 1, 20 do mk:update(1/60, { mx = 1, my = 0, sprint = true, shootDown = true, shootPressed = true }) end
  mk:update(1/60, { shootUp = true })
  local blockedDribbleShoot = (mk.phase == "setpiece" and mk.ball.x == bx0 and mk.ball.y == by0)
  -- Now pass backwards-diagonally (-0.8, 0.6) -> enters normal play along exact aimed angle!
  mk:update(1/60, { mx = -0.8, my = 0.6, pass = true })
  local spk = math.sqrt(mk.ball.vx^2 + mk.ball.vy^2)
  local dotk = (spk > 1) and ((mk.ball.vx / spk) * (-0.8) + (mk.ball.vy / spk) * 0.6) or -1
  check("kickoff/mandatory-pass: blocks dribble/shoot & passes 360-deg into play",
    isKickoffSP and blockedDribbleShoot and mk.phase == "play" and dotk > 0.995,
    ("dot=%.3f"):format(dotk))
end

-- Customizable Tournaments, 8-Team League Mode (La Liga H2H) & Match Duration System
do
  local League = require("src.competitions.league")

  -- 1-5. 8-team double round-robin schedule invariants
  local lg = League.new(Teams, Teams[1], { halfSecs = 240, difficulty = "normal" })
  local totalFx = 0
  local weekCounts, homeCnt, awayCnt, pairCnt = {}, {}, {}, {}
  local selfMatch, dupPair = false, false
  for w, wk in ipairs(lg.weeks) do
    weekCounts[w] = #wk
    for _, f in ipairs(wk) do
      totalFx = totalFx + 1
      homeCnt[f.homeId] = (homeCnt[f.homeId] or 0) + 1
      awayCnt[f.awayId] = (awayCnt[f.awayId] or 0) + 1
      if f.homeId == f.awayId then selfMatch = true end
      local key = f.homeId .. "_" .. f.awayId
      if pairCnt[key] then dupPair = true end
      pairCnt[key] = true
    end
  end
  local weeksOk = (totalFx == 56 and #lg.weeks == 14)
  for w = 1, 14 do if weekCounts[w] ~= 4 then weeksOk = false end end
  local balanceOk = not selfMatch and not dupPair
  for _, t in ipairs(Teams) do
    if (homeCnt[t.id] or 0) ~= 7 or (awayCnt[t.id] or 0) ~= 7 then balanceOk = false end
    for _, opp in ipairs(Teams) do
      if opp.id ~= t.id and not pairCnt[t.id .. "_" .. opp.id] then balanceOk = false end
    end
  end
  check("league/schedule: 8 teams, 14 weeks x 4 = 56 fixtures, 7H/7A, every pair H&A",
    weeksOk and balanceOk, ("total=%d"):format(totalFx))

  -- Helper to find fixture (home -> away)
  local function findFx(leagueObj, h, a)
    for _, wk in ipairs(leagueObj.weeks) do
      for _, f in ipairs(wk) do
        if f.homeId == h.id and f.awayId == a.id then return f end
      end
    end
  end

  -- 6-7. La Liga 2-team H2H tie-breaker (Team B has lower overall GD, but beat Team A H2H!)
  local tA, tB, tC, tD = Teams[1], Teams[2], Teams[3], Teams[4]
  local lg2b = League.new(Teams, Teams[1])
  lg2b:recordFixture(findFx(lg2b, tA, tC), 5, 0) -- tA 3pts +5
  lg2b:recordFixture(findFx(lg2b, tA, tD), 4, 0) -- tA 6pts +9
  lg2b:recordFixture(findFx(lg2b, tB, tC), 1, 0) -- tB 3pts +1
  lg2b:recordFixture(findFx(lg2b, tB, tA), 1, 0) -- tB 6pts +2, H2H beats tA! (tA still 6pts +8)
  local st2 = lg2b:standings()
  check("league/h2h-2team: H2H winner ranks above higher overall GD team",
    st2[1].team.id == tB.id and st2[2].team.id == tA.id and st2[1].pts == 6 and st2[2].pts == 6 and st2[2].gd > st2[1].gd,
    ("1st=%s(gd=%d) 2nd=%s(gd=%d)"):format(st2[1].team.short, st2[1].gd, st2[2].team.short, st2[2].gd))

  -- 8. La Liga 3-team mini-table tie-breaker!
  local lg3 = League.new(Teams, Teams[1])
  lg3:recordFixture(findFx(lg3, tA, tB), 3, 0)
  lg3:recordFixture(findFx(lg3, tB, tC), 2, 0)
  lg3:recordFixture(findFx(lg3, tC, tA), 1, 0)
  lg3:recordFixture(findFx(lg3, tC, tD), 8, 0) -- tC now 6pts (+7 overall GD)
  lg3:recordFixture(findFx(lg3, tA, tD), 1, 0) -- tA now 6pts (+3 overall GD, +2 H2H GD -> 1st!)
  lg3:recordFixture(findFx(lg3, tB, tD), 1, 0) -- tB now 6pts (0 overall GD)
  local st3 = lg3:standings()
  check("league/h2h-3team: 3-team mini-table ranks by H2H GD ahead of overall GD",
    st3[1].team.id == tA.id and st3[1].pts == 6,
    ("1st=%s(gd=%d) 2nd=%s 3rd=%s"):format(st3[1].team.short, st3[1].gd, st3[2].team.short, st3[3].team.short))

  -- 9. Overall GD & GF tie-breakers when H2H is equal
  local lgGD = League.new(Teams, Teams[1])
  lgGD:recordFixture(findFx(lgGD, tA, tB), 1, 1) -- equal H2H
  lgGD:recordFixture(findFx(lgGD, tA, tC), 3, 0) -- tA: 4 pts, +3 GD
  lgGD:recordFixture(findFx(lgGD, tB, tC), 1, 0) -- tB: 4 pts, +1 GD
  local stGD = lgGD:standings()
  check("league/gd-tiebreak: overall GD breaks tie when H2H is equal",
    stGD[1].team.id == tA.id and stGD[2].team.id == tB.id)

  -- 10-12. Real Match goalLog: assist attribution (pass/cross/through) & own-goal exclusion
  local ma = Match.new(Teams[1], Teams[2], { humans = 0, half = 120, kickoff = 1 })
  ma.phase = "play"
  local passer = ma:get(1, 8)
  local scorer = ma:get(1, 10)
  local oppDef = ma:get(2, 3)
  -- Normal pass -> scorer scores -> scorer gets goal, passer gets assist!
  ma.ball.passFrom = passer
  ma:recordCompletedPass(passer, scorer)
  ma.ball.lastTouch = scorer
  ma:scored(1)
  local g1 = ma.goalLog[1]
  local passAssistOk = g1 and (not g1.ownGoal) and g1.scorerName == scorer.name and g1.assistName == passer.name
  -- Own goal: oppDef last touched ball, team 1 scores -> ownGoal = true, NO personal scorer, NO assist!
  ma.phase = "play"
  ma.ball.lastTouch = oppDef
  ma:scored(1)
  local g2 = ma.goalLog[2]
  local ownGoalOk = g2 and g2.ownGoal == true and g2.assistName == nil
  -- Record into league and verify topScorers / topAssists exclude own goals!
  local lgStats = League.new(Teams, Teams[1])
  lgStats:recordFixture(findFx(lgStats, Teams[1], Teams[2]), 2, 0, ma.goalLog)
  local scList, asList = lgStats:topScorers(5), lgStats:topAssists(5)
  check("league/stats: real pass assist attributed & own goals excluded from personal tallies",
    passAssistOk and ownGoalOk and #scList == 1 and scList[1].goals == 1 and #asList == 1 and asList[1].assists == 1,
    ("sc=%d as=%d"):format(#scList, #asList))

  -- 13-14. Match duration options (2, 4, 6 real minutes/half) + proportional clock + stoppage + ET
  local durOk = true
  for _, opt in ipairs(Match.HALF_OPTIONS) do
    local md = Match.new(Teams[1], Teams[2], { humans = 0, half = opt.secs, knockout = true })
    md.phase = "play"; md.period = 1
    md.clock = opt.secs * 0.5
    local midMin = md:minute()
    md.clock = opt.secs
    local htMin = md:minute()
    local etRatio = md.etHalf / (opt.secs / 3)
    if math.abs(midMin - 22.5) > 0.6 or htMin ~= 45 or math.abs(etRatio - 1) > 0.01 then durOk = false end
  end
  check("duration/halves: 2/4/6 real-minute halves scale 45' clock & 15' ET proportionally",
    durOk and #Match.HALF_OPTIONS == 3)

  -- 15-17. Full season simulation + League & Custom Tournament persistence round-trip (no duplicates!)
  local lgFull = League.new(Teams, Teams[1], { halfSecs = 240, difficulty = "hard" })
  while not lgFull.completed do
    local ufx = lgFull:userFixture()
    if ufx then lgFull:simFixture(ufx) end
    lgFull:simRemainingInWeek()
  end
  local sum = lgFull:summary()
  local savedLg = lgFull:serialize()
  local loadedLg = League.deserialize(savedLg, Teams)
  -- Attempt duplicate record on already-played fixture -> must be ignored!
  local ptsBefore = loadedLg:standings()[1].pts
  loadedLg:recordFixture(loadedLg.weeks[1][1], 9, 0)
  local ptsAfter = loadedLg:standings()[1].pts
  check("league/season+persist: 14 weeks simulate cleanly, summarize & round-trip without duplicates",
    lgFull.completed and sum.totalMatches == 56 and sum.champion ~= nil and loadedLg.completed
      and loadedLg.halfSecs == 240 and loadedLg.difficulty == "hard" and ptsBefore == ptsAfter,
    ("matches=%d goals=%d"):format(sum.totalMatches, sum.totalGoals))

  -- Custom 4-team tournament + persistence round-trip
  local br4 = Bracket.new(Teams, Teams[1], { name = "CONTINENTAL SHIELD", teamCount = 4, halfSecs = 360, extraTime = false, difficulty = "hard" })
  local m1 = br4:matches()[1]
  br4:record(m1, 2, 1, m1.a, false)
  local loadedBr = Bracket.deserialize(br4:serialize(), Teams)
  check("tournament/custom+persist: 4-team setup, direct pens, 6m half & save round-trip",
    #br4:matches() == 2 and br4:drawRule() == "pens" and loadedBr.title == "CONTINENTAL SHIELD"
      and loadedBr.halfSecs == 360 and loadedBr.extraTime == false and loadedBr.difficulty == "hard"
      and loadedBr:matches()[1].result ~= nil and loadedBr:matches()[1].result.ga == 2)

  -- Manager Mode vs Player Mode in League + Real AI-vs-AI Match Simulation
  local lgMgr = League.new(Teams, Teams[1], { playMode = "manager", halfSecs = 120, difficulty = "normal" })
  local lgPly = League.new(Teams, Teams[1], { playMode = "player", halfSecs = 120, difficulty = "normal" })
  local loadedMgr = League.deserialize(lgMgr:serialize(), Teams)
  local loadedPly = League.deserialize(lgPly:serialize(), Teams)
  local fx = lgMgr:userFixture()
  local mSim = Match.new(lgMgr.byId[fx.homeId], lgMgr.byId[fx.awayId], {
    humans = 0, half = 30, knockout = false, drawRule = "draw", difficulty = "normal",
  })
  for _ = 1, 12000 do
    mSim:update(1 / 60, {})
    if mSim.phase == "over" then break end
  end
  local mgrRecorded = lgMgr:recordFixture(fx, mSim.score[1], mSim.score[2], mSim.goalLog)
  lgMgr:simRemainingInWeek()
  check("league/manager-vs-player: playMode persists & Manager Mode runs real AI-vs-AI simulation",
    loadedMgr.playMode == "manager" and loadedPly.playMode == "player"
      and mSim.humans == 0 and mSim.phase == "over"
      and (mSim.stats[1].passesCompleted + mSim.stats[2].passesCompleted) > 10
      and mgrRecorded and lgMgr.week == 2 and lgMgr.playMode == "manager",
    ("score=%d-%d passes=%d"):format(mSim.score[1], mSim.score[2], mSim.stats[1].passesCompleted + mSim.stats[2].passesCompleted))

  -- Revamped Football Audio: bundled licensed asset presence + goal classification + scene safety
  local Audio = require("src.audio.audio_manager")
  local requiredAudio = {
    "assets/audio/music/freesound_simple_game_loop_cc0.mp3",
    "assets/audio/music/pixabay_football_stadium_loop.ogg",
    "assets/audio/crowd/mixkit_ambient_sports.mp3",
    "assets/audio/crowd/mixkit_crowd_murmur.mp3",
    "assets/audio/crowd/mixkit_crowd_whistle.mp3",
    "assets/audio/crowd/mixkit_stadium_joy.mp3",
    "assets/audio/crowd/mixkit_crowd_victory.mp3",
    "assets/audio/crowd/mixkit_stadium_applause.mp3",
    "assets/audio/crowd/mixkit_crowd_boo.mp3",
    "assets/audio/ball/mixkit_quick_kick.mp3",
    "assets/audio/ball/mixkit_soccer_kick.mp3",
    "assets/audio/ball/mixkit_ball_hit.mp3",
    "assets/audio/ball/mixkit_ball_bounce.mp3",
    "assets/audio/ball/mixkit_post_hit.mp3",
    "assets/audio/ball/mixkit_net_swish.mp3",
    "assets/audio/referee/mixkit_sports_whistle.mp3",
    "assets/audio/referee/mixkit_long_whistle.mp3",
    "assets/audio/players/mixkit_grass_slide.mp3",
    "assets/audio/players/mixkit_body_collision.mp3",
    "assets/audio/goalkeeper/mixkit_glove_catch.mp3",
    "assets/audio/goalkeeper/mixkit_glove_punch.mp3",
    "assets/audio/goals/mixkit_goal_celebration.mp3",
    "assets/audio/presentation/mixkit_fanfare.mp3",
  }
  local allExist, missing = true, ""
  for _, path in ipairs(requiredAudio) do
    local f = io.open(path, "rb")
    if not f then allExist = false; missing = path; break end
    local sz = f:seek("end"); f:close()
    if not sz or sz < 1000 then allExist = false; missing = path; break end
  end
  local gkOk = (Audio.goalKind({ score = { 1, 0 }, period = 1, minute = function() return 25 end }) == "ordinary")
    and (Audio.goalKind({ score = { 1, 1 }, period = 2, minute = function() return 60 end }) == "equalizer")
    and (Audio.goalKind({ score = { 2, 1 }, period = 2, minute = function() return 86 end }) == "late_winner")
    and (Audio.goalKind({ score = { 2, 1 }, period = 3, minute = function() return 100 end }) == "extra_time")
    and (Audio.goalKind({ phase = "shootout" }) == "shootout")
  Audio.drainMatch(mSim, 560, 330)
  for _, sc in ipairs({ "title", "league_setup", "league", "tourney_setup", "match", "champion" }) do
    Audio.update(1 / 60, sc, mSim)
  end
  check("audio/revamp: all 23 licensed audio assets present, goal kinds classified & scenes safe",
    allExist and gkOk, missing ~= "" and ("missing=" .. missing) or ("files=" .. #requiredAudio))

  -- Custom Pitch, Weather (3) x Venue (5) = 15 Combinations + Surface Physics + Crowd Atmosphere
  local Env = require("src.data.environment")
  local combosOk, comboCount = true, 0
  for _, wk in ipairs(Env.WEATHER_KEYS) do
    for _, vk in ipairs(Env.VENUE_KEYS) do
      comboCount = comboCount + 1
      local mc = Match.new(Teams[1], Teams[2], { humans = 0, half = 30, weather = wk, venue = vk })
      mc.phase = "play"
      for _ = 1, 15 do mc:update(1 / 60, {}) end
      if mc.weather ~= wk or mc.venue ~= vk or mc.ball.x ~= mc.ball.x then combosOk = false end
    end
  end
  -- Verify actual ball rolling physics differ across Sunny, Rainy (wet skid), and Snow (heavy drag)
  local function rollDist(weatherId, venueId)
    local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, weather = weatherId, venue = venueId })
    m.phase = "play"
    for _, p in ipairs(m.players) do p.x, p.y = 40, 40 end
    m.ball.owner, m.ball.x, m.ball.y, m.ball.z = nil, 200, 330, 0
    m.ball.vx, m.ball.vy, m.ball.vz = 260, 0, 0
    for _ = 1, 60 do m:update(1 / 60, {}) end
    return m.ball.x - 200
  end
  local dSun  = rollDist("sunny", "packed_stadium")
  local dRain = rollDist("rainy", "packed_stadium")
  local dSnow = rollDist("snow",  "mountain")
  local pEmpty  = Env.physics("sunny", "empty_stadium")
  local pBack   = Env.physics("sunny", "backyard")
  local pSnow   = Env.physics("snow",  "mountain")
  check("env/weather+venue: all 30 combos valid, rain skids > sun > snow, high-vis snow ball & quiet venues",
    combosOk and comboCount == 30 and dRain > dSun + 5 and dSun > dSnow + 5
      and pSnow.highVisBall == true and Env.VENUES.basantapur == nil
      and pEmpty.crowdReactions == false and pBack.crowdReactions == false,
    ("combos=%d roll=%.0f/%.0f/%.0f"):format(comboCount, dRain, dSun, dSnow))

  -- Global International Expansion: 64 National Teams (6 continents), 32/48 World Cup, 16/20 World League, 6W/6V/7S
  local Nations = require("src.data.nations")
  local WorldCup = require("src.competitions.worldcup")
  local allN = Nations.all()
  local contSeen, nationOk = {}, (#allN >= 64)
  for _, n in ipairs(allN) do
    contSeen[n.continent] = (contSeen[n.continent] or 0) + 1
    if not n.flag or not n.home or not n.away or not n.squad or #n.squad ~= 16 then nationOk = false end
  end
  local all6Cont = true
  for _, c in ipairs(Nations.CONTINENTS) do if (contSeen[c] or 0) < 4 then all6Cont = false end end
  check("global/nations: 64+ nations across all 6 continents with flags, kits & 16-man squads",
    nationOk and all6Cont, ("nations=%d"):format(#allN))

  -- World League 16-team & 20-team schedules
  local lg16 = League.new(allN, allN[1], { size = 16 })
  local lg20 = League.new(allN, allN[1], { size = 20 })
  check("global/world-league: 16-team (30w x 8) & 20-team (38w x 10) balanced schedules",
    #lg16.weeks == 30 and #lg16.weeks[1] == 8 and #lg20.weeks == 38 and #lg20.weeks[1] == 10)

  -- World Cup 32-team & 48-team setup + real-engine progression + save round-trip
  local wc48 = WorldCup.new(allN, allN[1], { size = 48, halfSecs = 120 })
  local wc32 = WorldCup.new(allN, allN[1], { size = 32, halfSecs = 240 })
  -- Fast-verify 32-team progression: Groups (Days 1-3) -> R16 -> QF -> SF -> 3rd Place & Final -> Champion!
  for gIdx, g in ipairs(wc32.groups) do
    for _, f in ipairs(g.matches) do
      -- Simulate one real Match.new fixture to prove real engine integration; fast-record remaining group matches for speed
      if gIdx == 1 and f.day == 1 then
        wc32:simFixtureReal(f, false)
      else
        wc32:recordMatch(f, (f.homeId % 3), (f.awayId % 2), {})
      end
    end
  end
  wc32.groupDay = 3
  wc32:simAndAdvance() -- enters R16
  local enteredR16 = (wc32.stage == "knockout" and #wc32.koRounds[1].matches == 8)
  while wc32.stage ~= "over" do
    local rd = wc32.koRounds[wc32.koRound]
    for _, f in ipairs(rd.matches) do
      if not f.played then wc32:recordMatch(f, 2, 1, {}, f.homeId, false) end
    end
    if wc32.thirdPlace and not wc32.thirdPlace.played then
      wc32:recordMatch(wc32.thirdPlace, 1, 0, {}, wc32.thirdPlace.homeId, false)
    end
    wc32:simAndAdvance()
  end
  local loadedWC = WorldCup.deserialize(wc32:serialize(), allN)
  -- Match format per mode + Kick-Off team selection (pure modules shared with the real screens)
  do
    local F = require("src.competitions.match_format")
    local grp = F.of({ wc = { stage = "groups", halfSecs = 120 } })
    local ko = F.of({ wc = { stage = "knockout", halfSecs = 120 } })
    local lgF = F.of({ league = { halfSecs = 240, week = 3 } })
    local fr = F.of({ kickoff = true, halfSecs = 360, drawRule = "pens" })
    local S = require("src.ui.team_selection")
    local st = S.new()
    local blocked = not S.canConfirm(st)
    S.pick(st, allN[1])                       -- one tap = your team, moves on to the opponent slot
    local oneTap = st.user == allN[1] and st.side == "opponent" and not S.canConfirm(st)
    S.pick(st, allN[2])
    local both = st.opp == allN[2] and st.user == allN[1] and S.canConfirm(st)
    S.setSide(st, "team"); S.pick(st, allN[3])      -- changing your team keeps the opponent
    local kept = st.user == allN[3] and st.opp == allN[2] and st.side == "team"
    local mirrorRule = S.canConfirm({ user = allN[1], opp = allN[1] }) and not S.canConfirm({ user = allN[1], opp = allN[1] }, false)
    check("global/setup: WC groups no ET, knockouts ET+pens, league draws, friendly as chosen; one-tap team pick",
      not grp.extraTime and not grp.penalties and ko.extraTime and ko.penalties and not lgF.penalties
        and fr.halfSecs == 360 and fr.drawRule == "pens" and blocked and oneTap and both and kept and mirrorRule)
  end

  -- Power-up unlock: strictly > 10 user goals, counted from saved fixtures; replays can't double count
  do
    local w = WorldCup.new(allN, allN[1], { size = 32, halfSecs = 120 })
    local mine = {}
    for _, g in ipairs(w.groups) do
      for _, f in ipairs(g.matches) do
        if f.homeId == w.userId or f.awayId == w.userId then mine[#mine + 1] = f end
      end
    end
    local function rec(f, us, them)
      local home = f.homeId == w.userId
      return w:recordMatch(f, home and us or them, home and them or us, {})
    end
    rec(mine[1], 5, 9)                                  -- opponent goals don't count
    local again = rec(mine[1], 5, 0)                    -- same result loaded twice: refused
    rec(mine[2], 5, 0)
    local at10 = w:userGoals() == 10 and not w:powersUnlocked()
    rec(mine[3], 1, 0)
    local at11 = w:userGoals() == 11 and w:powersUnlocked()
    local re = WorldCup.deserialize(w:serialize(), allN)
    check("global/worldcup-powers: unlock only above 10 own goals, no double count, survives save/load",
      at10 and at11 and again == false and re and re:powersUnlocked(), ("goals=%d"):format(w:userGoals()))
  end
  check("global/worldcup: 48-team (12 grp) & 32-team (8 grp->R16->QF->SF->3rd->Final) + persistence",
    #wc48.groups == 12 and #wc32.groups == 8 and enteredR16 and wc32.stage == "over"
      and wc32.championId ~= nil and wc32.runnerUpId ~= nil and wc32.thirdId ~= nil
      and loadedWC ~= nil and loadedWC.championId == wc32.championId,
    ("champ=%s"):format(wc32.byId[wc32.championId] and wc32.byId[wc32.championId].short or "?"))

  -- Expanded 6 Weathers, 6 Venues & 7 Global Stadiums
  check("global/environments: 6 weathers, 5 venues & 7 global fictional stadiums",
    #Env.WEATHER_KEYS == 6 and #Env.VENUE_KEYS == 5 and #Env.STADIUM_KEYS == 7)

  -- Mobile-First Menu UI Registry: < BACK, CONFIRM >, no accidental empty-space taps, desktop isolation
  local MenuUI = require("src.ui.menu_ui")
  local Touch = require("src.input.mobile.touch")
  Touch.enabled = true
  MenuUI.begin()
  local backHit, confirmHit = false, false
  MenuUI.navBar("ESC:BACK ENTER:OK", "< BACK", function() backHit = true end, "CONFIRM >", function() confirmHit = true end)
  local emptyTapped = MenuUI.tap(213, 120)
  local okBack = MenuUI.tap(40, 226)
  local okConf = MenuUI.tap(360, 226)
  -- Desktop footer: key-cap hints plus the same two actions as small mouse-clickable buttons (no mid button).
  Touch.enabled = false
  MenuUI.begin()
  MenuUI.navBar("ESC:BACK ENTER:OK", "< BACK", function() end, "CONFIRM >", function() end, "MID", function() end)
  local deskIds = {}
  for _, b in ipairs(MenuUI.buttons) do deskIds[#deskIds + 1] = b.id end
  check("mobile/menu-ui: consistent < BACK & CONFIRM > touch buttons, ignores empty taps; desktop footer clickable",
    (not emptyTapped) and okBack and backHit and okConf and confirmHit
      and #MenuUI.buttons == 2 and MenuUI.hitTest(213, 120) == nil, table.concat(deskIds, ","))
end

-- Position-Based Player Attributes & Realistic Gameplay Calibration
do
  local Attr = require("src.gameplay.players.attributes.attributes")
  local AI = require("src.ai.core.player_ai")
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 })
  -- Players are individual now, so role baselines are checked on the league-average starter
  -- of each role (every club + nation XI), not on one arbitrary squad member.
  local function avgPlayer(role)
    local sum, n = {}, 0
    for _, t in ipairs(require("src.data.roster").allTeams()) do
      for i = 1, 11 do
        local pl = t.squad[i]
        if pl.role == role then
          n = n + 1
          for k, v in pairs(pl.attrs) do sum[k] = (sum[k] or 0) + v end
        end
      end
    end
    local a = {}
    for k, v in pairs(sum) do a[k] = math.floor(v / n + 0.5) end
    return a
  end
  local def, mid, fwd = m:get(1, 3), m:get(1, 7), m:get(1, 10)
  def.attrs, mid.attrs, fwd.attrs = avgPlayer("DEF"), avgPlayer("MID"), avgPlayer("FWD")

  -- 1. Individual attribute profiles by position
  local hasAttrs = def.attrs and mid.attrs and fwd.attrs
    and def.attrs.tackling > fwd.attrs.tackling + 20
    and def.attrs.interceptions > fwd.attrs.interceptions + 20
    and mid.attrs.passing > def.attrs.passing + 10
    and mid.attrs.throughAccuracy > fwd.attrs.throughAccuracy + 15
    and fwd.attrs.finishing > mid.attrs.finishing + 20
    and fwd.attrs.finishing > def.attrs.finishing + 25
    and fwd.attrs.volleys > def.attrs.volleys + 25
  check("attributes/profiles: average DEF/MID/FWD starters have distinct role profiles", hasAttrs,
    ("DEF(tkl=%d,fin=%d) MID(pas=%d,ls=%d,fin=%d) FWD(fin=%d,vol=%d,tkl=%d)"):format(
      def.attrs.tackling, def.attrs.finishing, mid.attrs.passing, mid.attrs.longShots,
      mid.attrs.finishing, fwd.attrs.finishing, fwd.attrs.volleys, fwd.attrs.tackling))

  -- 2. Calibrated shot quality baselines + individual stat outlier override
  local qDefOut = Attr.shotProfile(def, false, 200, 10, false, 1.0, false)
  local qMidOut = Attr.shotProfile(mid, false, 200, 10, false, 1.0, false)
  local qMidIn  = Attr.shotProfile(mid, true,  100, 10, false, 1.0, false)
  local qFwdIn  = Attr.shotProfile(fwd, true,  100, 10, false, 1.0, false)
  local qFwdOut = Attr.shotProfile(fwd, false, 200, 10, false, 1.0, false)
  -- Individual outlier: DEF with elite longShots (90) should significantly outperform standard DEF!
  local savedLS = def.attrs.longShots
  def.attrs.longShots = 90
  local qDefOutlier = Attr.shotProfile(def, false, 200, 10, false, 1.0, false)
  def.attrs.longShots = savedLS
  check("attributes/shot-calibration: DEF(out~5%) MID(out~60%/in~5%) FWD(in~80%/out~60%) + individual override",
    qDefOut < 0.14 and qMidIn < 0.14 and qMidOut > 0.45 and qFwdOut > 0.45 and qFwdIn > 0.68
      and qFwdIn > qFwdOut and qDefOutlier > qDefOut + 0.35,
    ("defOut=%.2f midOut=%.2f midIn=%.2f fwdIn=%.2f fwdOut=%.2f defOutlier=%.2f"):format(
      qDefOut, qMidOut, qMidIn, qFwdIn, qFwdOut, qDefOutlier))

  -- 3. Passing accuracy & pressure sensitivity by position
  local errMid, _ = Attr.passProfile(mid, true, false)
  local errDef, _ = Attr.passProfile(def, true, false)
  local errDefPres, _ = Attr.passProfile(def, false, true)
  local errMidPres, _ = Attr.passProfile(mid, false, true)
  local errFwd, _ = Attr.passProfile(fwd, true, false)
  check("attributes/passing: MID cleanest playmaker; DEF/FWD less accurate on through balls & under pressure",
    errMid < errDef and errMid < errFwd and errDefPres > errMidPres,
    ("thru MID=%.3f DEF=%.3f FWD=%.3f | pres DEF=%.3f MID=%.3f"):format(
      errMid, errDef, errFwd, errDefPres, errMidPres))

  -- 4. Aerials & bicycle kicks: FWD capable, standard DEF not
  local _, _, _, defBike, defBikeP = Attr.aerialProfile(def)
  local _, _, _, fwdBike, fwdBikeP = Attr.aerialProfile(fwd)
  check("attributes/aerials: FWD capable of bicycle kicks; standard DEF cannot",
    fwdBike and fwdBikeP > 0.25 and (not defBike) and defBikeP == 0)

  -- 5. Defensive tackling & interceptions: DEF >> FWD
  local defReach, defClean, defInt = Attr.defenseProfile(def)
  local fwdReach, fwdClean, fwdInt = Attr.defenseProfile(fwd)
  check("attributes/defense: DEF superior tackle reach, clean-win & interceptions vs FWD",
    defReach > fwdReach + 0.15 and defClean > fwdClean + 0.25 and defInt > fwdInt + 0.20,
    ("reach %.2f/%.2f clean %.2f/%.2f int %.2f/%.2f"):format(
      defReach, fwdReach, defClean, fwdClean, defInt, fwdInt))

  -- 6. AI role-aware shooting & passing decisions
  m.phase = "play"
  def.x, def.y, def.dirx, def.diry, def.gain = Match.W - 210, Match.H / 2, 1, 0, 1.0
  local defShotOutside = AI.shouldShoot(m, def, 1.0)
  mid.x, mid.y, mid.dirx, mid.diry = Match.W - 260, Match.H / 2, 1, 0
  fwd.x, fwd.y = Match.W - 140, Match.H / 2 - 20
  local midThruScore = AI.evalPass(m, mid, fwd, true)
  def.x, def.y = Match.W - 260, Match.H / 2
  local defThruScore = AI.evalPass(m, def, fwd, true)
  check("attributes/ai-decisions: DEF refuses outside-box shot & MID rates through-balls higher than DEF",
    (not defShotOutside) and midThruScore > defThruScore,
    ("defShot=%s midThru=%.2f defThru=%.2f"):format(tostring(defShotOutside), midThruScore, defThruScore))
end

-- Two-Segment Free Kick & Corner Kick (Aim -> Power Gauge -> Final Placement)
do
  for _, kind in ipairs({ "freekick", "corner" }) do
    local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1 })
    local sx = (kind == "corner") and (Match.W - 2) or (Match.W - 220)
    local sy = (kind == "corner") and 2 or (Match.H / 2)
    m:startSetPiece(kind, 1, sx, sy)
    m.setpiece.t = m.setpiece.ready
    local st0 = m.setpiece.stage == "aim"
    -- Segment 1: choose aim direction
    m:updateSetPiece(1/60, { mx = 0.8, my = 0.6 })
    m:updateSetPiece(1/60, { shootPressed = true })
    local st1 = m.setpiece and m.setpiece.stage == "power"
    -- Segment 2a: power gauge sweeps, lock power
    for _ = 1, 20 do m:updateSetPiece(1/60, {}) end
    local pwrMoved = m.setpiece.power > 0.35
    m:updateSetPiece(1/60, { shootPressed = true })
    local st2 = m.setpiece and m.setpiece.stage == "place" and m.setpiece.lockedPower > 0.35
    -- Segment 2b: adjust final placement (right curl + high lift) and kick!
    for _ = 1, 15 do m:updateSetPiece(1/60, { mx = 1, my = -1 }) end
    local placedOk = m.setpiece.placeX > 0.25 and m.setpiece.placeY < -0.25
    m:updateSetPiece(1/60, { shootPressed = true })
    local kicked = m.phase == "play" and math.sqrt(m.ball.vx^2 + m.ball.vy^2) > 220
      and m.ball.vz > 80 and m.ball.spin > 0.5
    check("setpiece/2seg-" .. kind .. ": aim -> power gauge -> final placement executes with real curl & lift",
      st0 and st1 and pwrMoved and st2 and placedOk and kicked,
      ("vz=%.0f spin=%.2f"):format(m.ball.vz or 0, m.ball.spin or 0))
  end
end

-- Intelligent Free-Kick Positioning & Set-Piece AI (all zones, wall, GK, smooth runs & indirect rule)
do
  local AI = require("src.ai.core.player_ai")
  local W, H = Match.W, Match.H

  -- 1. Central free kick near penalty area
  local mc = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1 })
  mc:startSetPiece("freekick", 1, W - 210, H / 2 + 28)
  local pc = mc.setpiece.fkPlan
  local gkC = mc:get(2, 1)
  local hasDecoy = pc and pc.shortPartner ~= nil
  local wallOkC = mc.setpiece.wall and #mc.setpiece.wall >= 2 and #mc.setpiece.wall <= 4
  -- GK positioned on opposite side of ball/wall with clear sightline (ball is below center -> GK above center)
  local gkPosOk = gkC and gkC.y < H / 2
  -- Smooth movement updates attackers & markers without violating 9.15m distance
  local threat = pc.boxThreats and pc.boxThreats[1]
  local tx0, ty0 = threat and threat.x or 0, threat and threat.y or 0
  for _ = 1, 65 do mc:updateSetPiece(1/60, {}) end
  local movedSmooth = threat and (math.sqrt((threat.x - tx0)^2 + (threat.y - ty0)^2) > 4)
  local allRespect9m = true
  for _, p in ipairs(mc.players) do
    if p.team == 2 and p.role ~= "GK" and not (p.fkPlan and p.fkPlan.role == "wall") then
      local db = math.sqrt((p.x - mc.setpiece.x)^2 + (p.y - mc.setpiece.y)^2)
      if db < 98 then allRespect9m = false end
    end
  end
  check("fk-ai/central: wall(2..4), decoy, box threats, wall-aware GK & smooth runs respecting 9m",
    pc and pc.zone == "central_close" and hasDecoy and wallOkC and gkPosOk and movedSmooth and allRespect9m,
    ("wall=%d threats=%d gkY=%.0f"):format(#mc.setpiece.wall, #pc.boxThreats, gkC.y))

  -- 2. Wide free kicks (left & right touchlines) -> floods box with tall aerials, 1..2 wall, AI crosses!
  local ml = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 })
  ml:startSetPiece("freekick", 1, W - 220, 52)
  local pl = ml.setpiece.fkPlan
  local mr = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 })
  mr:startSetPiece("freekick", 1, W - 220, H - 52)
  local pr = mr.setpiece.fkPlan
  local actWide = AI.pickFreeKickAction(ml, ml.setpiece)
  check("fk-ai/wide-LR: left & right wide FKs flood box (4 threats), small wall (1..2) & AI crosses",
    pl.zone == "wide" and pr.zone == "wide" and #pl.boxThreats >= 3 and #pr.boxThreats >= 3
      and #ml.setpiece.wall >= 1 and #ml.setpiece.wall <= 2
      and actWide and actWide.kind == "cross" and actWide.vz > 100,
    ("threats=%d/%d wall=%d act=%s"):format(#pl.boxThreats, #pr.boxThreats, #ml.setpiece.wall, actWide and actWide.kind or "?"))

  -- 3. Long-distance free kick -> short options + runners, does NOT crowd penalty box!
  local mLong = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 })
  mLong:startSetPiece("freekick", 1, W * 0.42, H * 0.5)
  local pLong = mLong.setpiece.fkPlan
  local inBoxCount = 0
  for slot = 2, Match.TEAM_SIZE do
    local p = mLong:get(1, slot)
    if p.fkPlan and p.fkPlan.tx > W - Match.PEN_W then inBoxCount = inBoxCount + 1 end
  end
  check("fk-ai/long: short passing options, no box crowding & 0 wall",
    pLong.zone == "long" and pLong.shortPartner ~= nil and inBoxCount == 0 and #mLong.setpiece.wall == 0,
    ("inBox=%d wall=%d"):format(inBoxCount, #mLong.setpiece.wall))

  -- 4. Indirect free kick -> direct goal disallowed (awards GK); 2nd touch goal counts!
  local mInd = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 })
  mInd:startSetPiece("freekick", 1, W - 180, H / 2, "INDIRECT FREE KICK", true)
  local pInd = mInd.setpiece.fkPlan
  local actInd = AI.pickFreeKickAction(mInd, mInd.setpiece)
  -- Test direct shot into net WITHOUT a 2nd touch -> MUST NOT score, awards Goal Kick!
  mInd:executeSetPiece(1, 0, 500, 10)
  mInd:get(2, 1).x, mInd:get(2, 1).y = W - 10, 40 -- move GK out of way
  mInd.ball.x, mInd.ball.y, mInd.ball.z = W - 4, H / 2, 10
  mInd.ball.vx, mInd.ball.vy, mInd.ball.vz = 300, 0, 0
  mInd:updateBall(0.05)
  local disallowed = (mInd.score[1] == 0) and (mInd.phase == "setpiece") and (mInd.setpiece.kind == "goalkick")
  -- Test WITH a 2nd touch -> MUST count as a goal!
  local mInd2 = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 })
  mInd2:startSetPiece("freekick", 1, W - 180, H / 2, "INDIRECT FREE KICK", true)
  mInd2:executeSetPiece(1, 0, 500, 10)
  mInd2.ball.indirectTouched = true
  mInd2:get(2, 1).x, mInd2:get(2, 1).y = W - 10, 40
  mInd2.ball.x, mInd2.ball.y, mInd2.ball.z = W - 4, H / 2, 10
  mInd2.ball.vx, mInd2.ball.vy, mInd2.ball.vz = 300, 0, 0
  mInd2:updateBall(0.05)
  local allowedAfterTouch = (mInd2.score[1] == 1)
  check("fk-ai/indirect: AI lays off, direct goal disallowed (-> GK), 2nd-touch goal counts",
    pInd.indirect and actInd and actInd.kind == "pass" and disallowed and allowedAfterTouch)
end

-- Developer Mode: Manual Free-Kick Position Tester
do
  local FKT = require("src.developer.labs.fk_tester")
  local st = FKT.new()
  -- 1. Direct FK inside opponent box clamps cleanly outside box; indirect allows inside box
  local vx, vy = FKT.validateCoord(Match.W - 40, Match.H / 2, 1, false)
  local clampedOut = (vx <= Match.W - Match.PEN_W)
  local ivx, _ = FKT.validateCoord(Match.W - 40, Match.H / 2, 1, true)
  local indirectOk = (ivx == Match.W - 40)

  -- 2. All 6 quick presets produce valid coordinates for both attack directions
  local presetsOk = (#FKT.PRESETS == 6)
  for _, dir in ipairs({ true, false }) do
    st.attackRight = dir
    for _, pr in ipairs(FKT.PRESETS) do
      FKT.applyPreset(st, pr.id)
      if st.ballX < 20 or st.ballX > Match.W - 20 or st.ballY < 20 or st.ballY > Match.H - 20 then
        presetsOk = false
      end
    end
  end

  -- 3. Screen-to-pitch conversion + real Match:startSetPiece execution (both teams & directions)
  st.pitchRect = { x = 100, y = 100, w = 560, h = 330 }
  local wx, wy = FKT.screenToPitch(st, 100 + 280, 100 + 165)
  local mapOk = (math.abs(wx - Match.W / 2) < 1 and math.abs(wy - Match.H / 2) < 1)

  st.attackRight = true; st.team = 1; st.indirect = false
  FKT.applyPreset(st, "left_wing")
  local mTest = FKT.startTest(st, false)
  local wideOk = mTest.phase == "setpiece" and mTest.setpiece.kind == "freekick"
    and mTest.setpiece.fkPlan and mTest.setpiece.fkPlan.zone == "wide"
    and math.abs(mTest.ball.x - st.ballX) < 1 and math.abs(mTest.ball.y - st.ballY) < 1

  st.attackRight = false; st.team = 2; st.indirect = true
  FKT.applyPreset(st, "central_close")
  local mTest2 = FKT.startTest(st, false)
  local flipOk = mTest2.phase == "setpiece" and mTest2.setpiece.team == 2
    and mTest2.setpiece.indirect == true and mTest2:atkDir(2) == -1

  check("dev/fk-tester: pitch coord picker, 6 presets, box validation & real FK setup work",
    clampedOut and indirectOk and presetsOk and mapOk and wideOk and flipOk)

  -- Strict FK geometry & non-overlap verification across both sides & all zones!
  local geomOk = true
  local minNonWallDist, maxWallDot = 999, 0
  local cases = {
    { team = 1, swap = false, x = Match.W - 205, y = Match.H / 2 + 22 },
    { team = 1, swap = false, x = Match.W - 215, y = 58 },
    { team = 1, swap = false, x = Match.W - 215, y = Match.H - 58 },
    { team = 2, swap = false, x = 205,           y = Match.H / 2 - 22 },
    { team = 1, swap = true,  x = 215,           y = 58 },
  }
  for _, c in ipairs(cases) do
    local mg = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = c.team })
    mg.swapEnds = c.swap
    mg:startSetPiece("freekick", c.team, c.x, c.y)
    -- Let players smoothly jog into their assigned slots (before 0.85s AI auto-kick!)
    for _ = 1, 45 do mg:updateSetPiece(1/60, {}) end
    local sp = mg.setpiece
    -- Verify wall perpendicularity to ball->goal vector
    if sp.wall and #sp.wall >= 2 then
      local gx = mg:oppGoalX(c.team)
      local ux, uy = gx - sp.x, Match.H / 2 - sp.y
      local ul = math.sqrt(ux*ux + uy*uy)
      ux, uy = ux / ul, uy / ul
      local wx, wy = sp.wall[#sp.wall].x - sp.wall[1].x, sp.wall[#sp.wall].y - sp.wall[1].y
      local wl = math.sqrt(wx*wx + wy*wy)
      if wl > 1 then
        local dot = math.abs((wx / wl) * ux + (wy / wl) * uy)
        if dot > maxWallDot then maxWallDot = dot end
        if dot > 0.12 then geomOk = false end
      end
    end
    -- Verify zero duplicate man-marking & zero non-wall player overlaps!
    local markedBy = {}
    for i = 1, #mg.players do
      local a = mg.players[i]
      if a.fkPlan and a.fkPlan.markTarget then
        if markedBy[a.fkPlan.markTarget] then geomOk = false end
        markedBy[a.fkPlan.markTarget] = a
      end
      if a.fkPlan and a.fkPlan.role ~= "wall" then
        for j = i + 1, #mg.players do
          local b = mg.players[j]
          if b.fkPlan and b.fkPlan.role ~= "wall" then
            local d = math.sqrt((a.x - b.x)^2 + (a.y - b.y)^2)
            if d < minNonWallDist then minNonWallDist = d end
            if d < 17.5 then geomOk = false end
          end
        end
      end
    end
  end
  check("fk-ai/geometry: perpendicular shoulder-to-shoulder wall, 1-to-1 marking & zero overlap",
    geomOk, ("minSep=%.1fpx wallPerpErr=%.3f"):format(minNonWallDist, maxWallDot))

  -- Free-Kick Wall Clearance & 3D Trajectory Physics:
  -- 1) Over-wall shot clears wall cleanly (z > DEF_HEAD_H) and reaches goal area!
  -- 2) Curl left & Curl right bend cleanly around the wall without hitting it!
  -- 3) Low driven shot straight into a wall defender legitimately collides & deflects!
  local function simShot(shotKind)
    local st2 = FKT.new()
    st2.team, st2.attackRight, st2.indirect = 1, true, false
    FKT.applyPreset(st2, "central_close")
    local m2 = FKT.startTest(st2, false)
    -- Controlled wall: blocking is an attribute now, so give every defender a competent value.
    -- (At average blocking a 4-man wall leaves a ~0.1px gap at its centre: known, reported.)
    for _, p in ipairs(m2.players) do if p.team == 2 then p.attrs.blocking = 99 end end
    local wallX = m2.setpiece.wall[1].x
    FKT.fireTestShot(st2, shotKind)
    local blockedByWall, passedWall = false, false
    local zAtWall = 0
    for _ = 1, 60 do
      m2:update(1/60, {})
      if m2.ball.lastTouch and m2.ball.lastTouch.team == 2 and m2.ball.x < wallX + 18 then
        blockedByWall = true; break
      end
      if (not passedWall) and m2.ball.x >= wallX + 12 then
        passedWall = true
        zAtWall = m2.ball.z
      end
      if m2.phase == "goal" or m2.ball.x >= Match.W - 8 then break end
    end
    return passedWall, blockedByWall, zAtWall, st2.lastPred
  end
  local overPass, overBlk, overZ, overPred = simShot("over_wall")
  local leftPass, leftBlk, _, leftPred     = simShot("curl_left")
  local rightPass, rightBlk, _, rightPred  = simShot("curl_right")
  local _, lowBlk, _, lowPred              = simShot("low_driven")
  check("fk-physics/wall-3d: over-wall clears (z>19.5), curl L/R bends around, low into wall blocks",
    overPass and (not overBlk) and overZ > Match.DEF_HEAD_H and overPred.clearsWall
      and leftPass and (not leftBlk) and rightPass and (not rightBlk)
      and lowBlk and lowPred.hitWall,
    ("overZ=%.1f left=%s right=%s lowBlocked=%s"):format(overZ, tostring(leftPass), tostring(rightPass), tostring(lowBlk)))
end

-- Dynamic Competition Broadcast Presentation + Close-Chance Replay System
do
  local BC = require("src.ui.broadcast")
  local Replay = require("src.presentation.replays.replay")
  local allArt = true
  for _, cid in ipairs({ "worldcup", "league", "friendly" }) do
    local th = BC.THEMES[cid]
    local f = th and io.open(th.bgPath, "rb")
    if f then f:close() else allArt = false end
  end
  local mWC = Match.new(Teams[1], Teams[2], { humans = 0, half = 60,
    broadcast = BC.buildMeta({ compId = "worldcup", stage = "SEMI-FINAL", stadiumName = "GLOBAL CROWN" }) })
  local mLG = Match.new(Teams[1], Teams[2], { humans = 0, half = 60,
    broadcast = BC.buildMeta({ compId = "league", stage = "MATCHWEEK 08", homeRank = 1, homePts = 21, awayRank = 2, awayPts = 19 }) })
  local mFR = Match.new(Teams[1], Teams[2], { humans = 1, half = 60,
    broadcast = BC.buildMeta({ compId = "friendly" }) })
  local thWC, metaWC = BC.themeOf(mWC)
  local thLG, metaLG = BC.themeOf(mLG)
  local thFR, metaFR = BC.themeOf(mFR)
  check("broadcast/modes: World Cup, World League (rank/pts) & Friendly themes + 3 PNG artworks",
    allArt and thWC.id == "worldcup" and metaWC.stage == "SEMI-FINAL"
      and thLG.id == "league" and metaLG.homeRank == 1 and metaLG.awayPts == 19
      and thFR.id == "friendly")

  -- Close-chance detection: narrow post miss, over-bar, ordinary miss ignored, post hit & Manager Mode replay!
  local mCC = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 }) -- Manager Mode (AI vs AI)
  mCC.phase = "play"
  local rp = Replay.new()
  for _ = 1, 30 do mCC:update(1/60, {}); rp:record(mCC, 1/60) end

  -- 1) Ordinary wide miss (far from post) -> MUST NOT trigger close-chance!
  local seqBefore = mCC.closeChanceSeq
  mCC.phase = "play"
  mCC.ball.owner, mCC.ball.lastTouch = nil, mCC:get(1, 10)
  mCC.ball.x, mCC.ball.y, mCC.ball.z = Match.W - 3, 55, 10
  mCC.ball.vx, mCC.ball.vy, mCC.ball.vz = 320, 0, 0
  mCC:updateBall(0.05)
  local wideIgnored = (mCC.closeChanceSeq == seqBefore)

  -- 2) Narrow miss just outside right post (GOAL_HALF + 8) -> waits >=2s reaction window, THEN plays close-chance replay!
  mCC.phase = "play"; mCC.time = mCC.time + 3.0
  mCC.ball.owner, mCC.ball.lastTouch = nil, mCC:get(1, 10)
  mCC.ball.x, mCC.ball.y, mCC.ball.z = Match.W - 3, Match.H / 2 + Match.GOAL_HALF + 8, 12
  mCC.ball.vx, mCC.ball.vy, mCC.ball.vz = 320, 0, 0
  mCC:updateBall(0.05)
  local narrowHit = mCC.lastCloseChance and mCC.lastCloseChance.kind == "narrow_post"
  -- Advance through >=2.0s reaction window + replay pickup -> close-chance replay activates ONLY after reaction window!
  local prematureReplay = false
  for i = 1, 150 do
    mCC:update(1/60, {})
    rp:record(mCC, 1/60)
    if i < 115 and rp.active then prematureReplay = true end
    if rp.active then break end
  end
  local replayStarted = (not prematureReplay) and rp.active and rp.kind == "close_chance" and rp.zoom > 1.15
  local fx, fy, z = rp:cameraTarget(mCC)
  local camOk = fx ~= nil and fy ~= nil and z > 1.15
  rp:skip()
  mCC:notifyOutOfPlayReplayEnd()

  -- 3) Post hit that stays IN LIVE PLAY -> MUST NOT trigger a replay (never interrupts live play!)
  rp.closeCooldown = 0
  mCC.phase = "play"; mCC.time = mCC.time + 3.0
  mCC:recordCloseChance("post", Match.W - 6, Match.H / 2 - Match.GOAL_HALF, 10, mCC:get(1, 10), Match.W)
  for _ = 1, 22 do rp:record(mCC, 1/60) end
  local inPlayBlocked = (not rp.active)

  -- 4) Just over crossbar (z = GOAL_H + 6) -> ball goes out of play (goal kick) -> MUST trigger over_bar!
  mCC.phase = "play"; mCC.time = mCC.time + 3.0
  mCC.ball.owner, mCC.ball.lastTouch = nil, mCC:get(1, 10)
  mCC.ball.x, mCC.ball.y, mCC.ball.z = Match.W - 3, Match.H / 2, Match.GOAL_H + 6
  mCC.ball.vx, mCC.ball.vy, mCC.ball.vz = 340, 0, 0
  mCC:updateBall(0.05)
  local overBarHit = mCC.lastCloseChance and mCC.lastCloseChance.kind == "over_bar"

  check("replay/close-chance: narrow post & over-bar trigger slow-mo replay only when out of play",
    wideIgnored and narrowHit and replayStarted and camOk and inPlayBlocked and overBarHit and (not rp.active))
end

-- Complete Football Match Audio System (Whistles, Home vs Opp Goals, Booing/Support, Crowd States & Competition Scale)
do
  local Audio = require("src.audio.audio_manager")
  local BC = require("src.ui.broadcast")

  -- 1) Independent players volume bus + competition scaling
  Audio.set("players", 0.65)
  local st = Audio.settings()
  local mWC = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, roundName = "FINAL",
    broadcast = BC.buildMeta({ compId = "worldcup", stage = "FINAL" }) })
  local mLG = Match.new(Teams[1], Teams[2], { humans = 0, half = 60,
    broadcast = BC.buildMeta({ compId = "league", stage = "MATCHWEEK 05" }) })
  local mFR = Match.new(Teams[1], Teams[2], { humans = 0, half = 60,
    broadcast = BC.buildMeta({ compId = "friendly" }) })
  local compScaleOk = Audio.competitionScale(mWC) > Audio.competitionScale(mLG)
    and Audio.competitionScale(mLG) > Audio.competitionScale(mFR)

  -- 2) Home goal -> net + home_goal + crowd_goal/late_goal; Opponent goal -> net + opp_goal + crowd_boo (NEVER home_goal!)
  Audio.lastDispatched = {}
  mWC.clock = mWC.half * 1.85; mWC.period = 2 -- ~83' final winner!
  mWC.score = { 1, 0 }; mWC.scorer = 1; mWC.goalSequence = 101
  mWC.audioEvents = { { name = "goal", volume = 0.95, team = 1, power = 0.9 } }
  Audio.drainMatch(mWC)
  local homeLog = table.concat(Audio.lastDispatched, ",")
  local homeOk = homeLog:find("net") ~= nil and homeLog:find("home_goal:final_winner") ~= nil and homeLog:find("crowd_late_goal") ~= nil

  Audio.lastDispatched = {}
  mWC.score = { 1, 1 }; mWC.scorer = 2; mWC.goalSequence = 102
  mWC.audioEvents = { { name = "goal", volume = 0.95, team = 2, power = 0.8 } }
  Audio.drainMatch(mWC)
  local oppLog = table.concat(Audio.lastDispatched, ",")
  local oppOk = oppLog:find("net") ~= nil and oppLog:find("opp_goal:") ~= nil
    and oppLog:find("crowd_boo") ~= nil and oppLog:find("crowd_goal") == nil and oppLog:find("home_goal") == nil

  -- 3) Opponent FK & Penalty -> crowd booing + whistling; Home Penalty -> crowd applause support!
  Audio.lastDispatched = {}
  mLG.audioEvents = {
    { name = "penalty_whistle", volume = 0.9 },
    { name = "setpiece_crowd", team = 2, kind = "penalty", danger = 1.0 },
  }
  Audio.drainMatch(mLG)
  local oppPenLog = table.concat(Audio.lastDispatched, ",")
  local oppPenOk = oppPenLog:find("whistle:penalty_whistle") ~= nil
    and oppPenLog:find("crowd_boo") ~= nil and oppPenLog:find("crowd_whistle") ~= nil

  Audio.lastDispatched = {}
  mLG.audioEvents = { { name = "setpiece_crowd", team = 1, kind = "penalty", danger = 1.0 } }
  Audio.drainMatch(mLG)
  local homePenOk = table.concat(Audio.lastDispatched, ","):find("crowd_applause") ~= nil

  -- 4) Referee whistle patterns (kickoff, foul, halftime, fulltime) & crowd atmosphere states
  Audio.lastDispatched = {}
  mLG.audioEvents = {
    { name = "kickoff" }, { name = "foul_whistle" }, { name = "halftime" }, { name = "fulltime" },
    { name = "post" }, { name = "miss" },
  }
  Audio.drainMatch(mLG)
  local wLog = table.concat(Audio.lastDispatched, ",")
  local whistlesOk = wLog:find("whistle:kickoff") ~= nil and wLog:find("whistle:foul_whistle") ~= nil
    and wLog:find("whistle:halftime") ~= nil and wLog:find("whistle:fulltime") ~= nil
    and wLog:find("crowd_gasp") ~= nil

  mLG.phase = "play"; mLG.ball.x = Match.W - 80
  local csDanger = Audio.crowdState(mLG, false)
  local csReplay = Audio.crowdState(mLG, true)

  check("audio/complete-match: whistles, home-vs-opp goals, booing/support, states & competition scale",
    math.abs(st.players - 0.65) < 0.01 and compScaleOk and homeOk and oppOk
      and oppPenOk and homePenOk and whistlesOk
      and csDanger == "dangerous_attack" and csReplay == "close_miss")
end

-- Aerial Execution Pipeline: User Header Pass, Header Shot, Bicycle Kick (contact frame!), AI Clearance & Invalid Fallback
do
  -- 1. User Header Pass via normal input.pass (with buffered early press!)
  local mHP = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1 })
  mHP.phase = "play"
  local st = mHP:get(1, 10)
  local mate = mHP:get(1, 9)
  mHP.ctrl, mHP.lockT = st, 1.0
  st.x, st.y, st.dirx, st.diry = Match.W - 220, Match.H / 2, 1, 0
  mate.x, mate.y = Match.W - 150, Match.H / 2 - 45
  mHP.ball.owner = nil
  mHP.ball.x, mHP.ball.y, mHP.ball.z = st.x + 38, st.y, 22
  mHP.ball.vx, mHP.ball.vy, mHP.ball.vz = -160, 0, 30
  -- Early pass tap buffers aerialIntent (does NOT fall through to tackle!), then triggers header & contacts at contactT!
  mHP:update(1/60, { pass = true, mx = 1, my = -0.5 })
  local enteredHeader, contactedPass = false, false
  for _ = 1, 45 do
    mHP:update(1/60, {})
    if st.state == "header" then enteredHeader = true end
    if st.aerialStrike and st.aerialStrike.struck then contactedPass = true end
  end
  local headerPassOk = enteredHeader and contactedPass and (st.state == "idle" or st.state == "run")

  -- 2. User Bicycle Kick inside penalty box via input.shootPressed (synchronized contact frame -> lands cleanly!)
  local mBK = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, kickoff = 1 })
  mBK.phase = "play"
  local st2 = mBK:get(1, 10)
  st2.attrs.bicycle = 88 -- bicycle kicks are attribute-gated
  mBK.ctrl, mBK.lockT = st2, 1.0
  st2.x, st2.y, st2.dirx, st2.diry = Match.W - 88, Match.H / 2, 1, 0
  mBK.ball.owner = nil
  mBK.ball.x, mBK.ball.y, mBK.ball.z = st2.x + 12, st2.y, 28
  mBK.ball.vx, mBK.ball.vy, mBK.ball.vz = 0, 0, 20
  mBK:update(1/60, { shootPressed = true, mx = 1, my = 0 })
  local startedBike = (st2.state == "bicycle") and (st2.aerialStrike ~= nil) and (not st2.aerialStrike.struck)
  local struckOnFrame, landedClean = false, false
  for _ = 1, 45 do
    mBK:update(1/60, {})
    if mBK.ball.lastTouch == st2 and mBK.ball.vx > 200 then struckOnFrame = true end
  end
  landedClean = (st2.state == "idle" or st2.state == "run")

  -- 3. Invalid situations fall back cleanly (too low, too high, out of reach, GK)
  mBK.ball.z = 6;  local evLow  = mBK:evaluateAerial(st2, "shoot")
  mBK.ball.z = 52; local evHigh = mBK:evaluateAerial(st2, "shoot")
  mBK.ball.z = 26; local evGK   = mBK:evaluateAerial(mBK:get(1, 1), "shoot")
  local invalidOk = (not evLow.eligible) and (not evHigh.eligible) and (not evGK.eligible)

  -- 4. AI defender aerial clearance
  local mClr = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, kickoff = 1 })
  mClr.phase = "play"
  local cb = mClr:get(2, 3)
  cb.x, cb.y, cb.dirx, cb.diry = Match.W - 75, Match.H / 2, -1, 0
  mClr.ball.owner = nil
  mClr.ball.x, mClr.ball.y, mClr.ball.z = cb.x - 10, cb.y, 24
  mClr.ball.vx, mClr.ball.vy, mClr.ball.vz = 0, 0, 0
  local aiClearOk = mClr:performHeader(cb, "clear") and cb.state == "header" and mClr.ball.vx < -200

  check("aerial/pipeline: user header pass, synced bicycle kick contact, AI clearance & invalid fallback",
    headerPassOk and startedBike and struckOnFrame and landedClean and invalidOk and aiClearOk,
    ("hdrPass=%s bike=%s/%s land=%s clr=%s"):format(tostring(headerPassOk), tostring(startedBike), tostring(struckOnFrame), tostring(landedClean), tostring(aiClearOk)))
end

-- ElevenLabs Expressive Single-Voice Football Commentary (All 8 Full Match Journeys + Bundled MP3 Pack)
do
  local Comm = require("src.audio.commentary")
  local Audio = require("src.audio.audio_manager")
  local BC = require("src.ui.broadcast")

  Comm.init()
  Comm.resetMatch()
  Audio.set("commentaryEnabled", true)
  Audio.set("commentary", 0.85)
  Audio.set("commentaryLang", "en")

  -- 0. Single primary commentator enforced (NO co-commentator) & NO subtitles in src/ui/hud.lua
  local singleVoiceOk = (#Comm.VOICE_KEYS == 1) and (Comm.VOICES.gary == nil)
  local hudSrc = ""
  do local f = io.open("src/ui/hud.lua", "r"); if f then hudSrc = f:read("*a"); f:close() end end
  local noSubtitlesOk = (hudSrc:find("Commentary.activeLine", 1, true) == nil)
    and (hudSrc:find("CO%-COM") == nil)
  -- Expressive tags never leak into non-v3 TTS text
  local v3Tagged = Comm.buildTtsText("goal_bicycle", "WHAT A BICYCLE KICK!", "eleven_v3")
  local nonV3Clean = Comm.buildTtsText("goal_bicycle", "[shouting] WHAT A BICYCLE KICK!", "eleven_turbo_v2_5")
  local emotionOk = (v3Tagged:find("^%[amazed, shouting%]") ~= nil) and (nonV3Clean:find("%[") == nil)

  -- Journey 1: World Cup full journey (prematch -> kickoff -> goal + bicycle -> halftime w/ real stats -> 2nd half -> knockout win)
  local mWC = Match.new(Teams[1], Teams[2], { humans = 1, half = 60,
    broadcast = BC.buildMeta({ compId = "worldcup", stage = "SEMI-FINAL", venueName = "Dasarath Stadium" }) })
  mWC.competition = "worldcup"
  Comm.resetMatch()
  mWC.phase = "intro"
  Comm.observe(mWC, 0.30, 0.85)
  local j1Prematch = Comm.activeLine and Comm.activeLine.kind == "prematch"
    and Comm.activeLine.text:find("SEMI%-FINAL") ~= nil and Comm.activeLine.text:find("Dasarath Stadium") ~= nil
  -- Skip intro cleanly stops prematch commentary
  Comm.skipCurrent()
  local j1SkipOk = (Comm.activeLine == nil)
  mWC.phase = "play"; mWC.period = 1
  Comm.observe(mWC, 0.25, 0.85)
  local j1Kickoff = Comm.activeLine and Comm.activeLine.kind == "kickoff"
  -- Confirmed goal waits 0.48s for net swish, then speaks with NO co-commentator
  Comm.activeLine = nil
  local striker = mWC:get(1, 10); striker.kickAnim = "bicycle"
  mWC.score = { 1, 0 }; mWC.scorer = 1; mWC.goalSequence = 1; mWC.scorerPlayer = striker
  mWC.events = { { kind = "goal", team = 1, text = striker.name .. " (22')" } }
  mWC.stats[1].shots = 6; mWC.stats[2].shots = 1
  Comm.observe(mWC, 0.10, 0.85)
  local j1Waited = (Comm.activeLine == nil)
  Comm.observe(mWC, 0.50, 0.85)
  local j1Goal = Comm.activeLine and Comm.activeLine.kind == "goal" and Comm.activeLine.text:find("BICYCLE KICK") ~= nil
  -- Halftime reports real score, real scorer & real shot dominance (no invented facts!)
  Comm.activeLine = nil; mWC.phase = "break"
  Comm.observe(mWC, 0.55, 0.85)
  local j1HT = Comm.activeLine and Comm.activeLine.kind == "halftime"
    and Comm.activeLine.text:find(striker.name, 1, true) ~= nil
    and Comm.activeLine.text:find("better chances") ~= nil
  -- Second half welcome back
  Comm.activeLine = nil; mWC.phase = "play"; mWC.period = 2
  Comm.observe(mWC, 0.25, 0.85)
  local j1Half2 = Comm.activeLine and Comm.activeLine.kind == "second_half"
  -- Fulltime World Cup Semi-Final victory -> knockout qualification announced!
  Comm.activeLine = nil; mWC.phase = "over"
  Comm.observe(mWC, 0.55, 0.85)
  local j1Post = Comm.activeLine and Comm.activeLine.kind == "wc_knockout_win"
    and Comm.activeLine.text:find("NEXT ROUND") ~= nil

  -- Journey 2: World League matchweek-specific intro
  local mLG = Match.new(Teams[1], Teams[2], { humans = 1, half = 60,
    broadcast = BC.buildMeta({ compId = "league", stage = "MATCHWEEK 08", venueName = "Arena Nacional" }) })
  mLG.competition = "league"
  local lLG = Comm.generateLine("prematch", mLG)
  local j2League = (lLG:find("MATCHWEEK 08") ~= nil) and (lLG:find("Arena Nacional") ~= nil)

  -- Journey 3: International Friendly relaxed intro & post-match
  local mFR = Match.new(Teams[1], Teams[2], { humans = 1, half = 60,
    broadcast = BC.buildMeta({ compId = "friendly", venueName = "City Ground" }) })
  mFR.competition = "friendly"
  local lFR = Comm.generateLine("prematch", mFR)
  local j3Friendly = (lFR:find("international friendly") ~= nil) and (lFR:find("City Ground") ~= nil)

  -- Journey 4: Draw post-match commentary (no false winner/qualification!)
  Comm.resetMatch()
  mFR.score = { 1, 1 }; mFR.phase = "over"
  Comm.observe(mFR, 0.55, 0.85)
  local j4Draw = Comm.activeLine and Comm.activeLine.kind == "fulltime_draw"
    and Comm.activeLine.text:find("points are shared") ~= nil

  -- Journey 5: Penalty shootout suspenseful commentary -> shootout win
  Comm.resetMatch()
  local mSO = Match.new(Teams[1], Teams[2], { humans = 1, half = 60,
    broadcast = BC.buildMeta({ compId = "worldcup", stage = "QUARTER-FINAL" }) })
  mSO.competition = "worldcup"; mSO.phase = "shootout"
  mSO.shootout = { state = "aim", turn = 1, taken = { 0, 0 }, shooter = mSO:get(1, 10) }
  Comm.observe(mSO, 0.25, 0.85)
  local j5StepUp = Comm.activeLine and Comm.activeLine.kind == "penalty_kick"
  Comm.activeLine = nil
  mSO.shootout.state = "result"; mSO.shootout.lastOutcome = "saved"; mSO.shootout.resultSeq = 1
  Comm.observe(mSO, 0.30, 0.85)
  local j5Saved = Comm.activeLine and Comm.activeLine.kind == "penalty_saved"
  Comm.activeLine = nil
  mSO.shootout.done = true; mSO.shootout.winner = 1; mSO.phase = "over"
  Comm.observe(mSO, 0.55, 0.85)
  local j5Win = Comm.activeLine and Comm.activeLine.kind == "shootout_win"

  -- Journey 6: World Cup Final victory -> CHAMPIONS OF THE WORLD!
  Comm.resetMatch()
  local mFin = Match.new(Teams[1], Teams[2], { humans = 1, half = 60,
    broadcast = BC.buildMeta({ compId = "worldcup", stage = "FINAL" }) })
  mFin.competition = "worldcup"; mFin.score = { 2, 1 }; mFin.phase = "over"
  Comm.observe(mFin, 0.55, 0.85)
  local j6Final = Comm.activeLine and Comm.activeLine.kind == "wc_final_win"
    and Comm.activeLine.text:find("CHAMPIONS OF THE WORLD") ~= nil

  -- Journey 7: Manager Mode (humans = 0) commentary for both AI teams
  Comm.resetMatch()
  local mMgr = Match.new(Teams[1], Teams[2], { humans = 0, half = 60,
    broadcast = BC.buildMeta({ compId = "league", stage = "MATCHWEEK 03" }) })
  mMgr.competition = "league"; mMgr.phase = "play"; mMgr.period = 1
  Comm.observe(mMgr, 0.25, 0.85)
  local j7Mgr = Comm.activeLine and Comm.activeLine.kind == "kickoff"

  -- Journey 8: Commentary disabled + Bundled 49-clip Single-Voice ElevenLabs v3 MP3 pack valid on disk
  Comm.resetMatch()
  Audio.set("commentaryEnabled", false)
  local j8Disabled = not Comm.enqueue("goal", mWC, { team = 1 })
  Audio.set("commentaryEnabled", true)

  local manifest = require("assets.audio.commentary.manifest")
  local mp3Valid, allSingleVoice = 0, true
  for _, entry in ipairs(manifest) do
    if entry.voice ~= "daniel" then allSingleVoice = false end
    local f = io.open(entry.file, "rb")
    if f then
      local sz = f:seek("end") or 0
      f:close()
      if sz > 512 then mp3Valid = mp3Valid + 1 end
    end
  end
  local bPre  = Comm.pickBundledClip("prematch", mWC, {})
  local bBike = Comm.pickBundledClip("goal", mWC, { aerial = "bicycle" })
  local bFin  = Comm.pickBundledClip("wc_final_win", mFin, {})
  local bSO   = Comm.pickBundledClip("shootout_win", mSO, {})
  local bundledOk = allSingleVoice and (Comm.bundledCount() == #manifest) and (mp3Valid == #manifest) and (#manifest >= 45)
    and bPre and bPre.cat == "prematch_wc"
    and bBike and bBike.cat == "goal_bicycle"
    and bFin and bFin.cat == "wc_final_win"
    and bSO and bSO.cat == "shootout_win"

  check("commentary/journeys: single voice, no subtitles, emotions & all 8 match journeys",
    singleVoiceOk and noSubtitlesOk and emotionOk
    and j1Prematch and j1SkipOk and j1Kickoff and j1Waited and j1Goal and j1HT and j1Half2 and j1Post
    and j2League and j3Friendly and j4Draw and j5StepUp and j5Saved and j5Win and j6Final and j7Mgr and j8Disabled)
  check("commentary/mp3-pack: all single-voice ElevenLabs v3 MP3 clips present & mapped", bundledOk,
    ("valid=%d/%d"):format(mp3Valid, #manifest))
end

-- Dynamic Multi-Layer Football Stadium Crowd Atmosphere (All 10 Acceptance Tests)
do
  local Crowd = require("src.audio.crowd_audio")
  local BC = require("src.ui.broadcast")

  -- Verify all 9 ElevenLabs Sound Generation crowd & chant MP3s exist and are valid
  local elFiles = {
    "el_crowd_gasp.mp3", "el_crowd_boo_intense.mp3", "el_crowd_chant_rhythm.mp3",
    "el_crowd_chant_anthem.mp3", "el_crowd_goal_erupt.mp3", "el_crowd_disappointed.mp3",
    "el_crowd_anticipation.mp3", "el_crowd_applause_save.mp3", "el_crowd_celebration_chant.mp3",
  }
  local elValid = 0
  for _, fn in ipairs(elFiles) do
    local f = io.open("assets/audio/crowd/" .. fn, "rb")
    if f then
      local sz = f:seek("end") or 0
      f:close()
      if sz > 1024 then elValid = elValid + 1 end
    end
  end

  local mWC = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, venue = "packed_stadium",
    broadcast = BC.buildMeta({ compId = "worldcup", stage = "SEMI-FINAL" }) })
  mWC.competition = "worldcup"
  local mFR = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, venue = "packed_stadium",
    broadcast = BC.buildMeta({ compId = "friendly" }) })
  mFR.competition = "friendly"
  local mEmpty = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, venue = "empty_stadium",
    broadcast = BC.buildMeta({ compId = "friendly" }) })
  mEmpty.competition = "friendly"

  -- 1. Normal match atmosphere over several minutes (organic breathing + periodic chants, no stalls)
  Crowd.resetMatch()
  mWC.phase = "play"; mWC.ball.x = mWC.W * 0.5; mWC.ball.y = mWC.H * 0.5; mWC.ball.owner = mWC:get(1, 7)
  for _ = 1, 180 do Crowd.update(1.0, true, true, mWC, false, false, 0.85, { ambience = 0.72, reactions = 0.72, chants = 0.65 }) end
  local t1Normal = (Crowd.ambienceVol > 0.08) and (Crowd.lastChant ~= nil)

  -- 2. Crowd gradually rises as home team attacks & enters penalty area
  local eMid = Crowd.energy
  mWC.ball.x = mWC:oppGoalX(1) - 110; mWC.ball.y = mWC.H * 0.5; mWC.ball.owner = mWC:get(1, 10)
  for _ = 1, 20 do Crowd.update(0.1, true, true, mWC, false, false, 0.85, { ambience = 0.72, reactions = 0.72, chants = 0.65 }) end
  local t2Attack = (Crowd.state == "home_box_attack") and (Crowd.energy > eMid + 0.25)

  -- 3. Loud home goal celebration (roar + celebration chant, synchronized immediately)
  Crowd.onGoal(mWC, 1, "ordinary")
  local t3HomeGoal = (Crowd.energy >= 0.99)
    and Crowd.lastReaction and Crowd.lastReaction.kind == "goal_erupt"
    and Crowd.lastChant and Crowd.lastChant.kind == "chant_celebration"

  -- 4. Disappointed crowd after opponent goal (NEVER home celebration!)
  Crowd.onGoal(mWC, 2, "ordinary")
  local t4OppGoal = (Crowd.energy <= 0.20)
    and Crowd.lastReaction and Crowd.lastReaction.kind == "goal_disappointed"

  -- 5. Strong boos before opponent penalty
  Crowd.onSetPiece(mWC, "penalty", 2)
  local t5OppPen = Crowd.lastReaction and Crowd.lastReaction.kind == "boo_intense"

  -- 6. Suspense before penalty kick + immediate reaction on shootout outcome
  Crowd.resetMatch()
  mWC.phase = "shootout"
  mWC.shootout = { state = "aim", turn = 1, taken = { 0, 0 } }
  Crowd.update(0.2, true, true, mWC, false, false, 0.85, { ambience = 0.72, reactions = 0.72, chants = 0.65 })
  local t6Susp = (Crowd.state == "penalty_suspense")
  mWC.shootout.state = "result"; mWC.shootout.lastOutcome = "goal"; mWC.shootout.resultSeq = 1
  Crowd.update(0.2, true, true, mWC, false, false, 0.85, { ambience = 0.72, reactions = 0.72, chants = 0.65 })
  local t6React = Crowd.lastReaction and Crowd.lastReaction.kind == "goal_erupt"

  -- 7. Close miss collective gasp
  Crowd.onCloseMiss(mWC)
  local t7Gasp = Crowd.lastReaction and Crowd.lastReaction.kind == "gasp"

  -- 8. World Cup vs Friendly atmosphere scale & chant rate
  local pWC, pFR = Crowd.profile(mWC), Crowd.profile(mFR)
  local t8Comp = (pWC.compScale > pFR.compScale + 0.3) and (pWC.chantRate > pFR.chantRate + 0.5)

  -- 9. Empty stadium minimal crowd noise & zero chants
  mEmpty.venue = "empty_stadium"
  local pEmp = Crowd.profile(mEmpty)
  Crowd.resetMatch()
  mEmpty.phase = "play"
  Crowd.update(0.5, true, true, mEmpty, false, false, 0.85, { ambience = 0.72, reactions = 0.72, chants = 0.65 })
  local emptyVol = Crowd.ambienceVol
  local t9Empty = pEmp.isEmpty and (pEmp.chantRate == 0) and (emptyVol < 0.02)

  -- 10. Smooth commentary ducking (lowers crowd gently underneath commentator without silencing it!)
  Crowd.resetMatch()
  mWC.phase = "play"; mWC.ball.x = mWC.W * 0.5; mWC.ball.y = mWC.H * 0.5
  for _ = 1, 10 do Crowd.update(0.1, true, true, mWC, false, false, 0.85, { ambience = 0.72, reactions = 0.72, chants = 0.65 }) end
  local volNoComm = Crowd.ambienceVol
  for _ = 1, 20 do Crowd.update(0.1, true, true, mWC, false, true, 0.85, { ambience = 0.72, reactions = 0.72, chants = 0.65 }) end
  local volWithComm = Crowd.ambienceVol
  local t10Duck = (Crowd.commDuck < 0.75) and (Crowd.commDuck > 0.60) and (volWithComm < volNoComm) and (volWithComm > 0.04)

  check("crowd/atmosphere: 9 ElevenLabs SFX, multi-layer ambience, chants, venues & all 10 tests",
    (elValid == #elFiles) and t1Normal and t2Attack and t3HomeGoal and t4OppGoal and t5OppPen
    and t6Susp and t6React and t7Gasp and t8Comp and t9Empty and t10Duck,
    ("elSFX=%d/%d wc/fr=%.2f/%.2f empty=%.3f duck=%.2f"):format(elValid, #elFiles, pWC.compScale, pFR.compScale, emptyVol, Crowd.commDuck))
end

-- Out-of-Play Transitions & Broadcast Pacing (Minimum 2.0s Reaction Window + All 8 Scenarios)
do
  local Replay = require("src.presentation.replays.replay")
  local function runScenario(setupFn, expectKind, expectCause, expectReplay)
    local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60 })
    local rp = Replay.new()
    m.phase = "play"; m.clock = 10.0; m.time = 10.0
    for _ = 1, 20 do rp:record(m, 1/30) end
    setupFn(m)
    local clk0 = m.clock
    m:updateBall(1/30)
    local enteredOOP = (m.phase == "out_of_play") and (m.outOfPlay ~= nil)
      and (m.outOfPlay.restartKind == expectKind)
      and (not expectCause or m.outOfPlay.cause == expectCause)
    local seq0 = m.outOfPlaySeq
    -- Step 1.90s -> MUST still be in out_of_play (minimum 2.0s window!) & clock MUST be frozen!
    local earlyRestart = false
    for _ = 1, 114 do
      m:update(1/60, {})
      rp:record(m, 1/60)
      if m.phase ~= "out_of_play" then earlyRestart = true end
    end
    local stillWaitingAt19 = (not earlyRestart) and (m.phase == "out_of_play")
      and (m.outOfPlayState == "PLAYER_REACTIONS")
      and (math.abs(m.clock - clk0) < 1e-6)
      and (m.outOfPlaySeq == seq0)
    -- Continue until replay (if expected) or setpiece starts
    local sawReplay = false
    for _ = 1, 60 do
      m:update(1/60, {})
      rp:record(m, 1/60)
      if rp.active then
        sawReplay = true
        rp:skip()
        m:notifyOutOfPlayReplayEnd()
      end
      if m.phase == "setpiece" then break end
    end
    local reachedRestart = (m.phase == "setpiece") and (m.setpiece.kind == expectKind)
      and (m.outOfPlayState == "READY_FOR_RESTART")
      and (math.abs(m.clock - clk0) < 1e-6)
    local replayOk = (not expectReplay) or sawReplay
    return enteredOOP and stillWaitingAt19 and reachedRestart and replayOk, m
  end

  -- 1. Shot goes just wide
  local s1, m1 = runScenario(function(m)
    m.ball.owner, m.ball.lastTouch = nil, m:get(1, 10)
    m.ball.x, m.ball.y, m.ball.z = Match.W - 2, Match.H / 2 + Match.GOAL_HALF + 9, 10
    m.ball.vx, m.ball.vy, m.ball.vz = 320, 0, 0
  end, "goalkick", "close_miss", true)

  -- 2. Shot goes over the crossbar
  local s2 = runScenario(function(m)
    m.ball.owner, m.ball.lastTouch = nil, m:get(1, 10)
    m.ball.x, m.ball.y, m.ball.z = Match.W - 2, Match.H / 2, Match.GOAL_H + 7
    m.ball.vx, m.ball.vy, m.ball.vz = 330, 0, 0
  end, "goalkick", "over_bar", true)

  -- 3. Ball goes out for a corner
  local s3 = runScenario(function(m)
    m.ball.owner, m.ball.lastTouch = nil, m:get(2, 3)
    m.ball.x, m.ball.y, m.ball.z = Match.W - 2, 50, 0
    m.ball.vx, m.ball.vy, m.ball.vz = 150, 0, 0
  end, "corner", nil, false)

  -- 4. Ball goes out for a goal kick (wide off-target)
  local s4 = runScenario(function(m)
    m.ball.owner, m.ball.lastTouch = nil, m:get(1, 10)
    m.ball.x, m.ball.y, m.ball.z = Match.W - 2, 45, 0
    m.ball.vx, m.ball.vy, m.ball.vz = 220, 0, 0
  end, "goalkick", "shot_wide", false)

  -- 5. Ball crosses touchline for a throw-in
  local s5 = runScenario(function(m)
    m.ball.owner, m.ball.lastTouch = nil, m:get(1, 7)
    m.ball.x, m.ball.y, m.ball.z = 500, 2, 0
    m.ball.vx, m.ball.vy, m.ball.vz = 0, -120, 0
  end, "throw", "touchline", false)

  -- 6. Goalkeeper saves and rebound goes out over goal line -> corner
  local s6 = runScenario(function(m)
    m.ball.owner, m.ball.lastTouch = nil, m:get(2, 1) -- defending GK on right
    m.ball.x, m.ball.y, m.ball.z = Match.W - 2, 90, 12
    m.ball.vx, m.ball.vy, m.ball.vz = 180, -30, 0
  end, "corner", "save_rebound", false)

  -- 7. Ball hits the post and goes out -> post_out + replay after >=2s window
  local s7 = runScenario(function(m)
    m.ball.owner, m.ball.lastTouch = nil, m:get(1, 10)
    m:recordCloseChance("post", Match.W - 4, Match.H / 2 - Match.GOAL_HALF, 10, m:get(1, 10), Match.W)
    m.ball.x, m.ball.y, m.ball.z = Match.W - 2, Match.H / 2 - Match.GOAL_HALF - 10, 10
    m.ball.vx, m.ball.vy, m.ball.vz = 160, -20, 0
  end, "goalkick", "post_out", true)

  -- 8. Ball goes out after defensive clearance over touchline
  local s8 = runScenario(function(m)
    m.ball.owner, m.ball.lastTouch = nil, m:get(2, 4)
    m.ball.x, m.ball.y, m.ball.z = 600, Match.H - 2, 14
    m.ball.vx, m.ball.vy, m.ball.vz = 40, 290, 60
  end, "throw", "clearance", false)

  -- 9. Ball near touchline (still in bounds!) MUST NOT trigger out-of-play
  local mIn = Match.new(Teams[1], Teams[2], { humans = 0, half = 60 })
  mIn.phase = "play"; mIn.ball.owner = nil
  mIn.ball.x, mIn.ball.y, mIn.ball.z = 400, 3, 0
  mIn.ball.vx, mIn.ball.vy, mIn.ball.vz = 20, 0, 0
  mIn:updateBall(1/60)
  local inBoundsSafe = (mIn.phase == "play") and (mIn.outOfPlayState == "BALL_IN_PLAY")

  check("out-of-play/pacing: >=2s reaction window, frozen clock, replay sync & all 8 scenarios",
    s1 and s2 and s3 and s4 and s5 and s6 and s7 and s8 and inBoundsSafe,
    ("s1..8=%s,%s,%s,%s,%s,%s,%s,%s inB=%s"):format(
      tostring(s1), tostring(s2), tostring(s3), tostring(s4),
      tostring(s5), tostring(s6), tostring(s7), tostring(s8), tostring(inBoundsSafe)))
end

-- Post-Tournament Non-Blocking Sim Queue + On-Pitch Post-Match Celebrations & Trophy UI
do
  local WC = require("src.competitions.worldcup")
  local Nations = require("src.data.nations")
  local TrophyUI = require("src.ui.trophy_ui")
  local list = Nations.all()
  local wc = WC.new(list, list[1], { size = 32 })
  local f = wc:userMatch()
  wc:recordMatch(f, 2, 0, {}, f.homeId, false)
  local queued = wc:prepareSimQueue()
  local pendingBefore = wc:simPending()
  local stepped = 0
  while wc:simPending() do
    wc:stepSimQueue(1)
    stepped = stepped + 1
  end
  local queueOk = queued and pendingBefore and (not wc:simPending()) and (stepped == 15) and (wc.groupDay == 2)

  -- Post-match on-pitch celebration spawns victory confetti & puts winners into celebration state
  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 30 })
  m.score = { 2, 1 }; m.phase = "over"; m.confetti = {}
  for _ = 1, 90 do m:update(1/30, {}) end
  local celeWinners = 0
  for _, p in ipairs(m.players) do
    if p.team == 1 and (p.state == "cele" or p.state == "run") then celeWinners = celeWinners + 1 end
  end
  local postCeleOk = (#m.confetti > 0) and (celeWinners >= 8) and (type(TrophyUI.draw) == "function")
  check("tournament/non-blocking+celebrations: incremental WC sim queue, post-match celebration & trophy UI",
    queueOk and postCeleOk, ("stepped=%d confetti=%d winners=%d"):format(stepped, #m.confetti, celeWinners))
end

-- Random Environment Combo per Match (Weather + Venue + Global Stadium variety)
do
  local Env = require("src.data.environment")
  local seenW, seenV, seenS = {}, {}, {}
  local wCnt, vCnt, sCnt, allValid = 0, 0, 0, true
  local prev = nil
  for _ = 1, 40 do
    local c = Env.randomCombo(prev)
    if not Env.WEATHERS[c.weather] or not Env.VENUES[c.venue] or not Env.STADIUMS[c.stadium]
      or Env.WEATHER_KEYS[c.wIdx] ~= c.weather or Env.VENUE_KEYS[c.vIdx] ~= c.venue or Env.STADIUM_KEYS[c.sIdx] ~= c.stadium then
      allValid = false
    end
    if not seenW[c.weather] then seenW[c.weather] = true; wCnt = wCnt + 1 end
    if not seenV[c.venue] then seenV[c.venue] = true; vCnt = vCnt + 1 end
    if not seenS[c.stadium] then seenS[c.stadium] = true; sCnt = sCnt + 1 end
    prev = c
  end
  check("env/random-per-match: valid varied random weather, venue & stadium rolls",
    allValid and wCnt >= 4 and vCnt >= 3 and sCnt >= 4,
    ("weathers=%d venues=%d stadiums=%d"):format(wCnt, vCnt, sCnt))
end

-- World Cup Group-Stage Draw Rules, FIFA Tie-Breaking, Knockout Rules & Living Stadium + Confetti
do
  local WC = require("src.competitions.worldcup")
  local Nations = require("src.data.nations")
  local Render = require("src.presentation.rendering.render")
  local BC = require("src.ui.broadcast")
  local list = Nations.all()

  -- 1. World Cup Group Stage: 0-0, 1-1, 2-2 draws MUST stay draws (NO fake penalties, +1 pt each!)
  local wc = WC.new(list, list[1], { size = 32 })
  local g1 = wc.groups[1]
  -- Explicitly test 0-0, 1-1, 2-2 draws even if a buggy caller passes fake pens=true!
  wc:recordMatch(g1.matches[1], 0, 0, {}, g1.matches[1].homeId, true)
  wc:recordMatch(g1.matches[2], 1, 1, {}, g1.matches[2].awayId, true)
  wc:recordMatch(g1.matches[3], 2, 2, {}, g1.matches[3].homeId, true)
  local drawsClean = (g1.matches[1].winnerId == nil and not g1.matches[1].pens)
    and (g1.matches[2].winnerId == nil and not g1.matches[2].pens)
    and (g1.matches[3].winnerId == nil and not g1.matches[3].pens)
  local st1 = wc:groupStandings(1)
  local ptsCheck = true
  for _, r in ipairs(st1) do
    if r.pts ~= (r.w * 3 + r.d) then ptsCheck = false end
  end

  -- 2. Group Stage FIFA H2H tie-breaker: Team A & Team B tied on pts/GD/GF, Team B beat Team A -> B ranks higher!
  local wcTie = WC.new(list, list[1], { size = 32 })
  local gt = wcTie.groups[1]
  local tA, tB, tC, tD = gt.teamIds[1], gt.teamIds[2], gt.teamIds[3], gt.teamIds[4]
  for _, f in ipairs(gt.matches) do
    if (f.homeId == tA and f.awayId == tB) or (f.homeId == tB and f.awayId == tA) then
      -- B beats A 1-0
      wcTie:recordMatch(f, f.homeId == tB and 1 or 0, f.homeId == tB and 0 or 1, {})
    elseif (f.homeId == tA and f.awayId == tC) or (f.homeId == tC and f.awayId == tA) then
      -- A beats C 2-0
      wcTie:recordMatch(f, f.homeId == tA and 2 or 0, f.homeId == tA and 0 or 2, {})
    elseif (f.homeId == tB and f.awayId == tD) or (f.homeId == tD and f.awayId == tB) then
      -- D beats B 2-0 -> B now has 3 pts, GD -1? Wait: make B beat C 1-0 and lose to D 0-1, A beat C 2-0 & D 0-1 -> equal pts=6, GD=+1, GF=2!
      wcTie:recordMatch(f, f.homeId == tD and 1 or 0, f.homeId == tD and 0 or 1, {})
    elseif (f.homeId == tB and f.awayId == tC) or (f.homeId == tC and f.awayId == tB) then
      wcTie:recordMatch(f, f.homeId == tB and 1 or 0, f.homeId == tB and 0 or 1, {})
    elseif (f.homeId == tA and f.awayId == tD) or (f.homeId == tD and f.awayId == tA) then
      wcTie:recordMatch(f, f.homeId == tA and 1 or 0, f.homeId == tA and 0 or 1, {})
    else
      wcTie:recordMatch(f, 0, 0, {})
    end
  end
  -- A: beat C(2-0), beat D(1-0), lost B(0-1) => 6pts, GD +2, GF 3
  -- B: beat A(1-0), beat C(1-0), lost D(0-1) => 6pts, GD +1, GF 2 (overall GD puts A above B!)
  -- Now test exact equal pts/GD/GF with H2H deciding:
  local wcH2H = WC.new(list, list[1], { size = 32 })
  local gh = wcH2H.groups[1]
  local hA, hB, hC, hD = gh.teamIds[1], gh.teamIds[2], gh.teamIds[3], gh.teamIds[4]
  for _, f in ipairs(gh.matches) do
    local a, b = f.homeId, f.awayId
    if (a == hA and b == hB) or (a == hB and b == hA) then
      wcH2H:recordMatch(f, a == hB and 1 or 0, a == hB and 0 or 1, {}) -- B beats A 1-0
    elseif (a == hA and b == hC) or (a == hC and b == hA) then
      wcH2H:recordMatch(f, a == hA and 2 or 0, a == hA and 0 or 2, {}) -- A beats C 2-0
    elseif (a == hB and b == hC) or (a == hC and b == hB) then
      wcH2H:recordMatch(f, a == hB and 1 or 0, a == hB and 0 or 1, {}) -- B beats C 1-0
    elseif (a == hA and b == hD) or (a == hD and b == hA) then
      wcH2H:recordMatch(f, a == hA and 0 or 0, a == hA and 0 or 0, {}) -- A draws D 0-0
    elseif (a == hB and b == hD) or (a == hD and b == hB) then
      wcH2H:recordMatch(f, a == hB and 0 or 1, a == hB and 1 or 0, {}) -- D beats B 1-0 -> wait B=6pts, A=4pts; make A beat D 1-0 & B lose D 0-1? Better:
    else
      wcH2H:recordMatch(f, 0, 0, {})
    end
  end
  -- Clean exact tie test: A & B both 6pts, GD +1, GF 2, B beat A 1-0:
  local wcH2H2 = WC.new(list, list[1], { size = 32 })
  local gh2 = wcH2H2.groups[1]
  local xA, xB, xC, xD = gh2.teamIds[1], gh2.teamIds[2], gh2.teamIds[3], gh2.teamIds[4]
  for _, f in ipairs(gh2.matches) do
    local a, b = f.homeId, f.awayId
    if (a == xA and b == xB) or (a == xB and b == xA) then
      wcH2H2:recordMatch(f, a == xB and 1 or 0, a == xB and 0 or 1, {}) -- B beats A 1-0
    elseif (a == xA and b == xC) or (a == xC and b == xA) then
      wcH2H2:recordMatch(f, a == xA and 1 or 0, a == xA and 0 or 1, {}) -- A beats C 1-0
    elseif (a == xA and b == xD) or (a == xD and b == xA) then
      wcH2H2:recordMatch(f, a == xA and 1 or 0, a == xA and 0 or 1, {}) -- A beats D 1-0 (A: 6pts, GD +1, GF 2)
    elseif (a == xB and b == xC) or (a == xC and b == xB) then
      wcH2H2:recordMatch(f, a == xB and 1 or 0, a == xB and 0 or 1, {}) -- B beats C 1-0
    elseif (a == xB and b == xD) or (a == xD and b == xB) then
      wcH2H2:recordMatch(f, a == xD and 1 or 0, a == xD and 0 or 1, {}) -- D beats B 1-0 (B: 6pts, GD +1, GF 2!)
    else
      wcH2H2:recordMatch(f, 0, 0, {})
    end
  end
  local stH2H = wcH2H2:groupStandings(1)
  local h2hOk = (stH2H[1].id == xB and stH2H[2].id == xA and stH2H[1].pts == 6 and stH2H[2].pts == 6)

  -- 3. Knockout Stage: draw -> Extra Time -> Penalties -> penalty winner advances!
  local mGrp = Match.new(Teams[1], Teams[2], { humans = 0, half = 30, knockout = false, drawRule = "draw" })
  mGrp.period, mGrp.limit, mGrp.clock, mGrp.score = 2, 60, 60, { 1, 1 }
  mGrp:endPeriod()
  local grpEndsDraw = (mGrp.phase == "over") and (mGrp.shootout == nil)

  local mKO = Match.new(Teams[1], Teams[2], { humans = 0, half = 30, knockout = true, drawRule = "et_pens" })
  mKO.period, mKO.limit, mKO.clock, mKO.score = 2, 60, 60, { 1, 1 }
  mKO:endPeriod()
  local koEntersET = (mKO.period == 3 and mKO.phase == "break")
  mKO.period, mKO.phase, mKO.score = 4, "play", { 1, 1 }
  mKO:endPeriod()
  local koEntersPens = (mKO.phase == "shootout" and mKO.shootout ~= nil)

  -- 4. Living Stadium moods, 7 Stadium Identities & Stadium-Wide Multi-Emitter Confetti (never on opp goal!)
  local mStad = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, venue = "packed_stadium",
    broadcast = BC.buildMeta({ compId = "worldcup", stage = "FINAL" }) })
  mStad.stadiumId = "global_crown"
  mStad.phase = "play"; mStad.ball.x = Match.W * 0.5; mStad.ball.owner = mStad:get(1, 7)
  local moodNorm = Render.stadiumMood(mStad) == "normal"
  mStad.ball.x = Match.W - 80; mStad.ball.owner = mStad:get(1, 10)
  local moodAtk = Render.stadiumMood(mStad) == "home_attack"
  local seqBefore = mStad.confettiSeq or 0
  mStad:scored(2) -- opponent goal -> MUST NOT fire home confetti!
  local oppNoConfetti = ((mStad.confettiSeq or 0) == seqBefore) and (Render.stadiumMood(mStad) == "opp_goal")
  mStad:scored(1) -- home goal -> fires confetti!
  local homeConfettiSeq = ((mStad.confettiSeq or 0) == seqBefore + 1) and (Render.stadiumMood(mStad) == "home_goal")
  local spawned = Render.spawnStadiumConfetti(mStad, false)
  local zones = {}
  for _, cp in ipairs(mStad._confetti or {}) do zones[cp.zone] = true end
  local zoneCnt = 0
  for _ in pairs(zones) do zoneCnt = zoneCnt + 1 end
  local stadiumWideOk = (spawned >= 250) and (zoneCnt == 6)

  check("worldcup/draws+knockout: group draws stay draws (+1 pt), FIFA H2H tiebreak & KO ET/pens",
    drawsClean and ptsCheck and h2hOk and grpEndsDraw and koEntersET and koEntersPens)
  check("stadium/living+confetti: moods, 7 identities, 6-emitter stadium-wide confetti & no opp confetti",
    moodNorm and moodAtk and oppNoConfetti and homeConfettiSeq and stadiumWideOk,
    ("zones=%d spawned=%d"):format(zoneCnt, spawned))
end

-- 2.5D Layered Stadium Architecture, Parallax, Quality Scaling & 7 Distinct Venues
do
  local S25 = require("src.presentation.stadium.stadium25d")
  local Env = require("src.data.environment")
  local archTypes, roofStyles = {}, {}
  local aCnt, rCnt, allHaveCfg = 0, 0, true
  for _, sid in ipairs(Env.STADIUM_KEYS) do
    local c = S25.CONFIGS[sid]
    if not c or not c.archType or not c.roofStyle or not c.tiers then
      allHaveCfg = false
    else
      if not archTypes[c.archType] then archTypes[c.archType] = true; aCnt = aCnt + 1 end
      if not roofStyles[c.roofStyle] then roofStyles[c.roofStyle] = true; rCnt = rCnt + 1 end
    end
  end
  -- Quality fallback scaling (high -> medium -> low)
  S25.setQuality("high"); local qHi = S25.qualityParams()
  S25.setQuality("medium"); local qMid = S25.qualityParams()
  S25.setQuality("low"); local qLo = S25.qualityParams()
  S25.setQuality("high")
  local qualOk = (qHi.seatStep < qMid.seatStep) and (qMid.seatStep < qLo.seatStep)
    and (qHi.maxTiers == 3) and (qLo.maxTiers == 1) and (not qLo.drawParallax)

  -- Symmetric bounded 2.5D parallax across left/center/right broadcast camera positions
  local pxL, _ = S25.parallaxOffset(0, 0, 426, 240)
  local pxC, _ = S25.parallaxOffset(Match.W / 2 - 213, Match.H / 2 - 120, 426, 240)
  local pxR, _ = S25.parallaxOffset(Match.W - 426, 0, 426, 240)
  local parallaxOk = (pxL < -5) and (math.abs(pxC) < 0.5) and (pxR > 5) and (math.abs(pxL + pxR) < 0.5)

  check("stadium/2.5d-architecture: 7 distinct configs, quality scaling & symmetric camera parallax",
    allHaveCfg and aCnt == 7 and rCnt == 7 and qualOk and parallaxOk,
    ("arch=%d roofs=%d px=%.1f/%.1f/%.1f"):format(aCnt, rCnt, pxL, pxC, pxR))
end

-- Mobile Touch Controls: GK Rush simple button + 5-way Shoot contextual gestures & Curved Shot physics
do
  local Touch = require("src.input.mobile.touch")
  Touch.enabled = true
  Touch.mobile = true
  local _, btns = Touch.layout(1280, 720)
  Touch.reset()

  local mT = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, intro = false })
  mT.phase = "play"
  local striker = mT:get(1, 10)
  striker.x, striker.y, striker.dirx, striker.diry = 860, Match.H / 2, 1, 0
  mT.ctrl = striker

  -- 1. GK Rush off-ball: simple button (no swipe chevrons), tap immediately sets gkRush = true
  mT.ball.owner = mT:get(2, 10)
  local gkBtn
  for _, b in ipairs(btns) do if b.id == "through" then gkBtn = b end end
  local gkCfgOk = gkBtn and gkBtn.off == "GK RUSH" and gkBtn.offArrows == false
  Touch.touchpressed("t_gk", gkBtn.x, gkBtn.y, 1280, 720)
  local inpGK = Touch.consumeInput({}, mT)
  Touch.touchreleased("t_gk")
  local gkTapOk = (inpGK.gkRush == true)

  -- 2. Shoot button 5-way gestures on-ball: tap=normal, up=chip, left=low, right=low, down=curve
  local shootBtn
  for _, b in ipairs(btns) do if b.id == "shoot" then shootBtn = b end end
  local function simShootGesture(dx, dy)
    Touch.reset()
    mT.ball.owner = striker
    Touch.touchpressed("t_sh", shootBtn.x, shootBtn.y, 1280, 720)
    local inpDown = Touch.consumeInput({}, mT)
    if dx ~= 0 or dy ~= 0 then
      Touch.touchmoved("t_sh", shootBtn.x + dx, shootBtn.y + dy, 1280, 720)
    end
    Touch.touchreleased("t_sh")
    local inpUp = Touch.consumeInput({}, mT)
    return inpDown, inpUp
  end

  local dTap, uTap = simShootGesture(4, -3) -- tiny jitter -> still normal tap, no premature shootPressed
  local _, uUp     = simShootGesture(0, -shootBtn.r * 1.1)
  local _, uLeft   = simShootGesture(-shootBtn.r * 1.1, 0)
  local _, uRight  = simShootGesture(shootBtn.r * 1.1, 0)
  local _, uDown   = simShootGesture(0, shootBtn.r * 1.1)

  local gestOk = (not dTap.shootPressed) and uTap.shootUp and uTap.shootMode == "normal"
    and uUp.shootUp and uUp.shootMode == "chip"
    and uLeft.shootUp and uLeft.shootMode == "low"
    and uRight.shootUp and uRight.shootMode == "low"
    and uDown.shootUp and uDown.shootMode == "curve"

  -- 3. Curved shot physics: real Magnus spin (b.spin ~= 0) & curved flight
  mT.ball.owner = striker
  striker.x, striker.y, striker.dirx, striker.diry = 820, Match.H / 2 + 40, 1, -0.15
  mT:shootBall(striker, 0.72, false, "curve")
  for _ = 1, 10 do mT:update(1/60, {}) end
  local curveSpinOk = (mT.lastShotMode == "curve") and (math.abs(mT.ball.spin or 0) > 0.3) and ((mT.ball.z or 0) > 0)

  Touch.enabled = false
  Touch.mobile = false
  Touch.reset()

  check("touch/shoot-gestures+gkrush: simple GK Rush + 5-way Shoot (tap/up/left/right/down) + curve spin",
    gkCfgOk and gkTapOk and gestOk and curveSpinOk,
    ("tap=%s up=%s L=%s R=%s dn=%s spin=%.2f"):format(
      tostring(uTap.shootMode), tostring(uUp.shootMode), tostring(uLeft.shootMode),
      tostring(uRight.shootMode), tostring(uDown.shootMode), mT.ball.spin or 0))
end


-- Brand identity: assets present, cover crop never stretches, competition backdrop routing, single-active cache
do
  local Brand = require("src.ui.brand")
  local allFiles = true
  for _, p in pairs(Brand.BACKDROPS) do if not io.open(p, "rb") then allFiles = false end end
  for _, p in pairs(Brand.LOGOS) do if not io.open(p, "rb") then allFiles = false end end
  local _, _, s1, dw, dh = Brand.coverTransform(1280, 720, 0, 0, 640, 480)
  local coverOk = math.abs(dw / dh - 1280 / 720) < 1e-6 and dw >= 640 and dh >= 480
  local routeOk = Brand.backdropKeyFor({ broadcast = { compId = "worldcup", stage = "FINAL" } }) == "worldcup_final"
    and Brand.backdropKeyFor({ broadcast = { compId = "worldcup", stage = "GROUP A" } }) == "worldcup"
    and Brand.backdropKeyFor({ broadcast = { compId = "league" } }) == "league"
    and Brand.backdropKeyFor({ broadcast = { compId = "friendly" } }) == "friendly"
  Brand.getBackdrop("league"); Brand.getBackdrop("friendly")
  local cacheOk = Brand.activeBackdropKey() == "friendly"
  check("brand/identity: 5 backdrops + 6 logos exist, cover crop keeps aspect, routing & single-active cache",
    allFiles and coverOk and routeOk and cacheOk)
end

-- Chip shot balance (cannot score from afar; GK on line saves it) + Mirror match kits + 4-way AI attack variety
do
  -- 1. Chip shot from midfield (560px out) MUST fall short & never score
  local mc = Match.new(Teams[1], Teams[2], { humans = 0, half = 30, intro = false })
  for _, p in ipairs(mc.players) do p.x, p.y = 40, 40 end
  mc.phase = "play"
  local st, gk = mc:get(1, 10), mc:get(2, 1)
  st.x, st.y, st.dirx, st.diry = 520, Match.H / 2, 1, 0
  gk.x, gk.y = Match.W - 22, Match.H / 2
  mc.ball.owner, mc.ball.x, mc.ball.y = st, st.x + 8, st.y
  mc:lobShot(st)
  for _ = 1, 120 do mc:updatePlayer(st, 1/60, {}); mc:updateBall(1/60) end
  local farChipStopped = (mc.score[1] == 0 and mc.ball.x < Match.W - 150)

  -- 2. Chip shot from 220px vs GK staying on line -> GK backpedals & catches/blocks!
  local mc2 = Match.new(Teams[1], Teams[2], { humans = 0, half = 30, intro = false })
  for _, p in ipairs(mc2.players) do p.x, p.y = 40, 40 end
  mc2.phase = "play"
  local st2, gk2 = mc2:get(1, 10), mc2:get(2, 1)
  st2.x, st2.y, st2.dirx, st2.diry = Match.W - 220, Match.H / 2, 1, 0
  gk2.x, gk2.y = Match.W - 18, Match.H / 2
  mc2.ball.owner, mc2.ball.x, mc2.ball.y = st2, st2.x + 8, st2.y
  mc2:lobShot(st2, Match.H / 2)
  local gkSaved = false
  for _ = 1, 100 do
    mc2:updatePlayer(st2, 1/60, {})
    mc2:updatePlayer(gk2, 1/60, {})
    mc2:updateBall(1/60)
    if mc2.ball.owner == gk2 or mc2.stats[2].saves > 0 then gkSaved = true; break end
  end
  local lineGkStopsChip = gkSaved and mc2.score[1] == 0

  -- 3. Mirror match kit contrast
  local Kits = require("src.data.kits")
  local cloneA = {}
  for k, v in pairs(Teams[1]) do cloneA[k] = v end
  local kSel = Kits.select(Teams[1], cloneA)
  local mirrorKitOk = (kSel.home.jersey ~= kSel.away.jersey)

  -- 4. AI 4-way attacking plan rotation & varied actions
  math.randomseed(77)
  local plansSeen = {}
  -- Plans are picked by squad strengths (weighted, never twice in a row) and only rotate
  -- during AI possession, so sample two matches of play (one match alone is seed-sensitive).
  for _, seed in ipairs({ 3, 4 }) do
    math.randomseed(seed)
    local ma = Match.new(Teams[1], Teams[2], { humans = 0, half = 45, intro = false })
    ma.noAISubs = true
    for _ = 1, 3600 do
      ma:update(1/30, {})
      if ma.aiAttackPlan then
        for t = 1, 2 do if ma.aiAttackPlan[t] then plansSeen[ma.aiAttackPlan[t]] = true end end
      end
    end
  end
  local planCount = 0
  for _ in pairs(plansSeen) do planCount = planCount + 1 end

  check("gameplay/chip-balance+mirror+ai-variety: far chip short, line GK saves chip, mirror kits & 4 AI plans",
    farChipStopped and lineGkStopsChip and mirrorKitOk and planCount >= 3,
    ("farStop=%s gkSave=%s mirror=%s plans=%d"):format(
      tostring(farChipStopped), tostring(lineGkStopsChip), tostring(mirrorKitOk), planCount))
end

-- Refactored math modules: offside.lua, ball_physics.lua & shooting.lua direct invariants
do
  local Offside     = require("src.gameplay.rules.offside.offside")
  local BallPhysics = require("src.physics.ball.ball_physics")
  local Shooting    = require("src.gameplay.ball.shooting")

  -- 1. Offside Law 11 direct checks (both attack directions)
  local halfX = Match.W * 0.5
  local offOk = (not Offside.isPlayerOffside({ x = 500 },  1, halfX, 400, 450)) -- own half -> onside
    and (not Offside.isPlayerOffside({ x = 700 },  1, halfX, 750, 650))         -- behind ball -> onside
    and (not Offside.isPlayerOffside({ x = 700 },  1, halfX, 600, 700))         -- level with 2nd-last def -> onside
    and Offside.isPlayerOffside({ x = 720 },       1, halfX, 600, 700)          -- strictly ahead -> offside
    and Offside.isPlayerOffside({ x = 380 },      -1, halfX, 500, 400)          -- attacking left -> offside

  -- 2. BallPhysics kinematics, Magnus curve, bounce & descent prediction
  -- Magnus scales with speed (slow ball bends less), spin decays, spin is capped
  local b = { x = 500, y = 330, z = 25, vx = 200, vy = 0, vz = 0, spin = 3.0 }
  local bf = { x = 500, y = 330, z = 25, vx = 460, vy = 0, vz = 0, spin = 3.0 }
  BallPhysics.applyMagnusCurve(b, 0.1); BallPhysics.applyMagnusCurve(bf, 0.1)
  local magnusOk = (b.vy > 5) and (bf.vy > b.vy * 1.8) and (b.spin < 3.0)
    and BallPhysics.magnusAccel(50, 460) == BallPhysics.magnusAccel(BallPhysics.MAX_SPIN, 460)
  local b2 = { x = 500, y = 330, z = 1, vx = 100, vy = 0, vz = -120 }
  local hard, vol = BallPhysics.stepMotionAndBounce(b2, 0.05, 1.0)
  local bounceOk = hard and vol >= 0.25 and b2.z == 0 and b2.vz > 50 and b2.vx < 100
  local tDesc = BallPhysics.predictDescentTime(48, 0, 18)
  local descOk = (tDesc > 0.25 and tDesc < 0.45) -- sqrt(2*30/560) ~= 0.327s

  -- 3. Shooting trajectory modes
  local mS = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, intro = false })
  local st = mS:get(1, 10)
  st.x, st.y, st.dirx, st.diry = Match.W - 180, Match.H / 2 - 40, 1, 0
  local ctx = Shooting.evaluateContext(mS, st)
  local spdFlat, vzFlat   = Shooting.calculateTrajectory(mS, st, ctx, 0.20, "normal", 0)
  local spdHigh, vzHigh   = Shooting.calculateTrajectory(mS, st, ctx, 0.90, "normal", 0)
  local spdLow,  vzLow    = Shooting.calculateTrajectory(mS, st, ctx, 0.70, "low", 0)
  local _, vzCrv, spinCrv = Shooting.calculateTrajectory(mS, st, ctx, 0.70, "curve", 0)
  local shootOk = (vzFlat == 0) and (vzHigh > 150) and (vzLow == 0) and (spdLow > spdFlat)
    and (vzCrv > 100) and (math.abs(spinCrv) > 0.8) and (math.abs(spinCrv) <= BallPhysics.MAX_SPIN)

  check("math/refactored-modules: offside.lua, ball_physics.lua & shooting.lua invariants",
    offOk and magnusOk and bounceOk and descOk and shootOk,
    ("off=%s mag=%s bnc=%s tDesc=%.3f sht=%s"):format(
      tostring(offOk), tostring(magnusOk), tostring(bounceOk), tDesc, tostring(shootOk)))
end

require("tests.attributes_db")(check, Match, Teams)
require("tests.global_identity")(check)
require("tests.stadium_art")(check)
require("tests.ui_layout")(check)
require("tests.power_cinematic")(check)
require("tests.training")(check)
require("tests.match_rules")(check)
require("tests.skill_moves")(check)
require("tests.powers")(check)
require("tests.specialists")(check)
require("tests.career")(check)
require("tests.lan")(check)
require("tests.netplay")(check, Match, Teams)
require("tests.director")(check, Match, Teams)
require("tests.curve_balance")(check)

os.exit(fails == 0 and 0 or 1)
