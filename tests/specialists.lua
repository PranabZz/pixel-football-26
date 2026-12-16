-- Specialist powers: real-event progress (shots on target / pass streak / clean tackles), dedupe, readiness,
-- per-role activation by the assigned player only, availability, charge rules, AI through the same path,
-- assignment repair + save round trip, touch and LAN input.
return function(check)
  local C = require("src.gameplay.abilities.powers.catalog")
  local P = require("src.gameplay.abilities.powers.progression")
  local Spec = require("src.gameplay.abilities.powers.specialists")
  local Save = require("src.data.save_file")
  local AI = require("src.ai.core.player_ai")
  local Match = require("src.gameplay.match.match")
  local Teams = require("src.data.nations").all()
  local A, B = Teams[1], Teams[2]

  local function loadout(team)
    local prof = P.newProfile()
    return P.specialistLoadout(prof, team)
  end
  local function newMatch(humans)
    local m = Match.new(A, B, { humans = humans or 1, half = 600, powers = { loadout(A), loadout(B) } })
    m.phase = "play"
    return m
  end
  local function onPitch(m, team, pid)
    for _, p in ipairs(m.players) do if p.team == team and p.pid == pid then return p end end
  end

  -- Assignment: one eligible player per role, positions respected, distinct, powers compatible.
  local res = P.specialists(P.newProfile(), A)
  local okAssign, seen = true, {}
  for _, s in ipairs(C.SPECIALISTS) do
    local r = res[s.role]
    local e
    for _, q in ipairs(A.squad) do if q.id == r.player then e = q end end
    if not e or e.role ~= s.pos or seen[r.player] or not C.fits(C.BY_ID[r.power], s.role) then okAssign = false end
    seen[r.player or -1] = true
  end
  local gk
  for _, q in ipairs(A.squad) do if q.role == "GK" then gk = q end end
  local repaired = Spec.resolve(A.squad, { attack = { player = gk.id, power = "freeze_field" },
    midfield = { player = B.squad[7].id, power = "nope" } })
  local fixed = repaired.attack.player ~= gk.id and C.fits(C.BY_ID[repaired.attack.power], "attack")
    and repaired.midfield.player ~= B.squad[7].id and repaired.midfield.power == "thunder_pass"
  check("specialists/assign: one eligible player per role, GK/other-team/wrong power repaired", okAssign and fixed)

  -- Save round trip: assignments by stable player id survive serialize/normalize; other roles untouched.
  local prof = P.newProfile()
  local mids = Spec.candidates(A.squad, "midfield")
  local okSet = P.setSpecialist(prof, A, "midfield", "player", mids[#mids].id)
  local badSet = not P.setSpecialist(prof, A, "midfield", "player", gk.id)
  local lockedSet = not P.setSpecialist(prof, A, "attack", "power", "phantom_curve")
  P.addPowerXP(prof, "thunder_pass", 40)
  local back = P.normalize(Save.decode(Save.serialize(prof)))
  local key = P.teamKey(A)
  check("specialists/save: assignments + levels round trip, illegal picks rejected",
    okSet and badSet and lockedSet and back.specialists[key].midfield.player == mids[#mids].id
    and back.powers.thunder_pass.level == 2 and P.specialistLoadout(back, A)[2].level == 2)

  -- 1/18. Two shots on target unlock attack; the same shot never counts twice.
  local m = newMatch()
  local atk = m:powerSlot(1, "attack")
  m.stats[1].shots = 1; m:noteShotOnTarget(1); m:noteShotOnTarget(1)
  local afterDup = atk.progress
  m.stats[1].shots = 2; m:noteShotOnTarget(1)
  check("specialists/attack: 2 shots on target -> READY, duplicate shot ignored", afterDup == 1 and atk.ready)

  -- 2/3. Five passes in a row unlock midfield; losing the ball resets the streak.
  m = newMatch()
  local mid = m:powerSlot(1, "midfield")
  local a1, b1 = m:get(1, 7), m:get(2, 7)
  m.ball.owner = a1; m:updateSpecialists()
  for i = 1, 4 do m.stats[1].passesCompleted = i; m:notePowerPass(1) end
  local four = mid.progress == 4
  m.ball.owner = b1; m:updateSpecialists()
  local reset = mid.progress == 0
  m.ball.owner = a1; m:updateSpecialists()
  for i = 5, 9 do m.stats[1].passesCompleted = i; m:notePowerPass(1) end
  check("specialists/midfield: 5 straight passes -> READY, losing possession resets", four and reset and mid.ready)

  -- 4/5. Two clean tackles unlock defence; a whistled foul or a tackle that never wins the ball does not.
  m = newMatch()
  local def = m:powerSlot(1, "defence")
  local d1 = m:get(1, 3)
  m.ball.owner = b1; m:updateSpecialists()
  m.stats[1].tackles = 1; m:noteTackle(d1); m.phase = "out_of_play"; m:updateSpecialists()   -- foul given
  local foulIgnored = def.progress == 0
  m.phase = "play"
  m.stats[1].tackles = 2; m:noteTackle(d1); m.ball.owner = b1; m.time = m.time + 2; m:updateSpecialists()
  local looseIgnored = def.progress == 0
  for i = 3, 4 do m.stats[1].tackles = i; m:noteTackle(d1); m.ball.owner = d1; m:updateSpecialists(); m.ball.owner = b1 end
  check("specialists/defence: 2 clean tackles -> READY; fouls and lost 50/50s do not count",
    foulIgnored and looseIgnored and def.ready)

  -- 6/7/9/10. Keys reach only their specialist; the carrier never inherits a power; failures keep the charge.
  m = newMatch()
  for _, s in ipairs(m.powers[1]) do s.ready, s.progress = true, s.spec.need end
  atk, mid = m:powerSlot(1, "attack"), m:powerSlot(1, "midfield")
  local striker, playmaker = onPitch(m, 1, atk.player), onPitch(m, 1, mid.player)
  local other
  for _, p in ipairs(m.players) do if p.team == 1 and p.role == "FWD" and p ~= striker then other = p end end
  m.ball.owner, m.ball.x, m.ball.y = other, other.x, other.y
  local bx = m.ball.x
  local ok, why = m:usePower(1, "attack")
  local carrierNo = not ok and why == "SPECIALIST NEEDS THE BALL" and m.ball.owner == other and m.ball.x == bx
  local kept = atk.ready and atk.uses == 0
  -- midfield key with the playmaker on the ball, a forward ahead: Thunder Pass fires, attack untouched
  local dir = m:atkDir(1)
  playmaker.x, playmaker.y = Match.W / 2, Match.H / 2
  other.x, other.y = Match.W / 2 + dir * 160, Match.H / 2 - 30
  for _, q in ipairs(m.players) do if q.team == 2 and q.role ~= "GK" then q.x, q.y = Match.W / 2 - dir * 300, 40 end end
  m.ball.owner, m.ball.x, m.ball.y = playmaker, playmaker.x, playmaker.y
  local okMid = m:usePower(1, "midfield")
  check("specialists/keys: only the assigned specialist acts, carrier never inherits, failures keep charge, reset is per role",
    carrierNo and kept and okMid and m.ball.passTarget == other and not mid.ready and mid.progress == 0
    and atk.ready and atk.progress == 2 and m.powerLog[#m.powerLog].role == "midfield")

  -- 8. A specialist on the bench or sent off cannot activate (and the power does not move to anyone else).
  m = newMatch()
  local fz = m:powerSlot(1, "defence")
  fz.ready = true
  local benchPid = m.bench[1][2].pid
  local realPid = fz.player
  fz.player = benchPid
  local offPitch = m:powerBlocked(1, "defence") == "SPECIALIST OFF THE PITCH"
  fz.player = realPid
  onPitch(m, 1, realPid).dismissed = true
  local sentOff = m:powerBlocked(1, "defence") == "SPECIALIST SENT OFF"
  check("specialists/availability: off the pitch / sent off cannot activate, charge kept", offPitch and sentOff and fz.ready)

  -- Freeze Field: slows nearby opponents only (never stops them), needs one close.
  m = newMatch()
  fz = m:powerSlot(1, "defence")
  fz.ready = true
  local stopper = onPitch(m, 1, fz.player)
  for _, q in ipairs(m.players) do if q.team == 2 then q.x, q.y = 40, 40 end end
  local none = m:powerBlocked(1, "defence") == "NO OPPONENT CLOSE"
  local victim = m:get(2, 9)
  victim.x, victim.y = stopper.x + 30, stopper.y
  local okFz = m:usePower(1, "defence")
  check("specialists/freeze_field: needs an opponent close, slows (never stops) only those in range",
    none and okFz and victim.slowMul and victim.slowMul > 0 and victim.slowMul < 1 and not m:get(2, 4).slowT)

  -- 14. Every implemented power activates at level 1 and level 10.
  local lvOk = true
  for _, lv in ipairs({ 1, 10 }) do
    for _, role in ipairs({ "attack", "midfield", "defence" }) do
      for _, d in ipairs(Spec.powersFor(role)) do
        local mm = Match.new(A, B, { humans = 1, half = 600, powers = { { { role = role, id = d.id, level = lv, player = A.squad[role == "attack" and 10 or (role == "midfield" and 7 or 3)].id } }, {} } })
        mm.phase = "play"
        local s = mm:powerSlot(1, role); s.ready = true
        local p = mm:specialistPlayer(1, s)
        local gx = mm:oppGoalX(1)
        local dr = (gx > Match.W / 2) and 1 or -1
        for _, q in ipairs(mm.players) do if q.role ~= "GK" and q ~= p then q.x, q.y = Match.W / 2, 30 + q.slot * 8 end end
        p.x, p.y = gx - dr * 260, Match.H / 2 + 20
        mm:get(1, 11).x, mm:get(1, 11).y = gx - dr * 130, Match.H / 2 - 40
        mm:get(2, 8).x, mm:get(2, 8).y = p.x + 25, p.y
        mm.ball.owner, mm.ball.x, mm.ball.y = p, p.x, p.y
        if mm.ball.owner ~= p then lvOk = false end
        local okU, w = mm:usePower(1, role)
        if not okU then lvOk = false; print("  level test", d.id, lv, w) end
        for _ = 1, 240 do mm:update(1 / 60, {}) end
      end
    end
  end
  check("specialists/levels: every implemented power activates at levels 1 and 10 and resolves", lvOk)

  -- 11/12/13. AI vs AI: progress only from counted events; every activation came after READY; and the AI
  -- holds a ready power when the moment is poor.
  math.randomseed(77)
  local sim = Match.new(A, B, { humans = 0, half = 240, difficulty = "world_class", powers = { loadout(A), loadout(B) } })
  local readyAt, bypass, counted, uses = {}, false, 0, 0
  local lastLog = 0
  for _ = 1, 60 * 240 do
    sim:update(1 / 60, {})
    for i = lastLog + 1, #sim.specLog do
      local e = sim.specLog[i]
      if e.kind == "count" then counted = counted + 1 end
      if e.kind == "ready" then readyAt[e.team .. e.text:match("^(%u+)")] = true end
      if e.kind == "use" then
        uses = uses + 1
        local k = e.team .. e.text:match("^(%u+)")
        if not readyAt[k] then bypass = true end
        readyAt[k] = nil
      end
    end
    lastLog = #sim.specLog
    if #sim.specLog >= 14 then sim.specLog = {}; lastLog = 0 end
    if sim.phase == "over" then break end
  end
  local hold = newMatch(0)
  local hs = hold:powerSlot(2, "attack")
  hs.ready = true
  local hp = onPitch(hold, 2, hs.player)
  hp.x = hold:oppGoalX(2) == 0 and 600 or (Match.W - 600)
  hold.ball.owner, hold.ball.x, hold.ball.y = hp, hp.x, hp.y
  local held = AI.choosePower(hold, 2, "world_class", "strikers", function() return 0.99 end) == nil
  check("specialists/ai: progress from real events, never activates without READY, holds poor chances",
    counted > 0 and not bypass and held, ("counted %d uses %d bypass %s held %s"):format(counted, uses, tostring(bypass), tostring(held)))

  -- 16/17. Touch buttons and LAN input carry the role; the host's box keeps the press as a one-shot edge.
  local Touch = require("src.input.mobile.touch")
  local wasOn = Touch.enabled
  Touch.enabled = true
  Touch.reset(); Touch.pressed.spec_midfield = true
  local tin = Touch.consumeInput({}, newMatch())
  Touch.enabled = wasOn
  local N = require("src.net.netplay")
  local box = N.newInputBox()
  N.pushInput(box, N.decodeInput(N.encodeInput({ specialist = "defence" })))
  local held = box.edges.specialist == "defence"
  local first, second = N.takeInput(box), N.takeInput(box)
  local lanOk = held and first.specialist == "defence" and second.specialist == nil
  check("specialists/input: touch MID button and LAN joiner input reach the specialist path",
    tin.specialist == "midfield" and lanOk)
end
