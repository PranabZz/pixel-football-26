-- Power-up cinematics: the sequence runs the REAL ability once, holds the clock/physics during the close-up,
-- never fires when the ability would be refused, and hands the game back in a normal state.
return function(check)
  local Match = require("src.gameplay.match.match")
  local Cine = require("src.presentation.cinematics.power_cinematic")
  local Teams = require("src.data.nations").all()

  local function setup(ability, passes)
    local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, selectedAbility = ability })
    m.phase = "play"
    m.powerKickPasses = passes or 0
    local p = m:get(1, 10)
    p.x, p.y = Match.W * 0.62, Match.H * 0.45
    m.ball.owner, m.ball.lastTouch = p, p
    m.ball.x, m.ball.y, m.ball.z = p.x + 6, p.y, 0
    m.ctrl = p
    return m, p
  end

  -- same loop main.lua runs; returns stats about the sequence
  local function run(m, p, ability)
    local c = Cine.start(m, ability, Cine.focusPlayer(m), 320, 180, 1, "low")
    local clock0, held, fired, maxSteps = m.clock, true, 0, 0
    local heldClockOK, poseOK, ballAtFeet = true, false, true
    local launch
    local usedBefore = m.abilityUsed
    while not Cine.finished(c) and maxSteps < 600 do
      maxSteps = maxSteps + 1
      local wasExec = c.executed
      local sc = Cine.step(c, m, 1 / 60)
      if not wasExec and c.executed then
        fired = fired + 1
        launch = { owner = m.ball.owner, special = m.ball.specialShot, vx = m.ball.vx, x = m.ball.x, px = p.x,
          frozenRem = m.freezeRemaining }
      end
      if not c.executed then
        heldClockOK = heldClockOK and m.clock == clock0 and not m.abilityUsed
        ballAtFeet = ballAtFeet and m.ball.owner == p
        if m._pose and m._pose.p == p then poseOK = true end
      end
      if sc > 0 then m:update(1 / 60 * sc, {}) end
    end
    return { c = c, fired = fired, heldClockOK = heldClockOK, poseOK = poseOK, ballAtFeet = ballAtFeet,
      usedBefore = usedBefore, steps = maxSteps, launch = launch }
  end

  for _, ab in ipairs({ "power_shot", "spinner_shot", "freezer" }) do
    local m, p = setup(ab, 5)
    check(("cine/%s: ability would fire -> no block"):format(ab), m:abilityBlocked() == nil)
    local r = run(m, p, ab)
    local secs = r.c.def.execute
    check(("cine/%s: features the ball carrier, ball stays at feet, clock + ability held until the strike"):format(ab),
      r.c.p == p and r.ballAtFeet and r.heldClockOK and r.poseOK and not r.usedBefore)
    check(("cine/%s: strike fires the real ability exactly once; activation %.1fs within 2-4s"):format(ab, secs),
      r.fired == 1 and m.abilityUsed and secs >= 2 and secs <= 4 and m:abilityBlocked() ~= nil)
    check(("cine/%s: game handed back (pose cleared, play continues, finished)"):format(ab),
      m._pose == nil and Cine.finished(r.c) and (m.phase == "play" or m.phase == "goal"))
    if ab == "freezer" then
      local frozen = 0
      for _, q in ipairs(m.players) do if q.team == 2 and q.state == "frozen" then frozen = frozen + 1 end end
      -- freeze is exactly 15s of game time from the strike (only the short slow-mo has elapsed)
      check("cine/freezer: whole opposing XI frozen, exactly 15s countdown starts at the strike",
        frozen >= 11 and r.launch.frozenRem == 15 and m.freezeRemaining > 14 and m.freezeRemaining < 15)
    else
      local L = r.launch
      check(("cine/%s: strike launches the ball from the player's feet on its special trajectory"):format(ab),
        L.owner == nil and L.special ~= nil and math.abs(L.x - L.px) < 12 and L.vx * (m:atkDir(1)) > 0)
    end
  end

  -- refused abilities never start a cinematic (main checks abilityBlocked first)
  local m1 = setup("power_shot", 2)
  local m2 = setup("spinner_shot", 0); m2.ball.owner = nil
  local m3 = setup("freezer", 0); m3.abilityUsed = true
  check("cine/blocked: <5 passes, no possession, already used -> no cinematic",
    m1:abilityBlocked() ~= nil and m2:abilityBlocked() ~= nil and m3:abilityBlocked() ~= nil)

  -- camera: starts exactly where the gameplay camera was (no teleport), reaches the close-up, eases back
  local m4, p4 = setup("power_shot", 5)
  local c = Cine.start(m4, "power_shot", p4, 300, 200, 1, "high")
  local x0, y0, z0 = Cine.camera(c, m4)
  for _ = 1, 45 do Cine.update(c, 1 / 60) end
  local _, _, zHold = Cine.camera(c, m4)
  check("cine/camera: continuous from gameplay camera, close-up zoom during hold",
    math.abs(x0 - 300) < 0.01 and math.abs(y0 - 200) < 0.01 and math.abs(z0 - 1) < 0.01 and zHold >= 1.9)
  check("cine/simscale: hold=0, slow-mo after strike, then normal",
    Cine.simScale(c) == 0 and (function()
      c.executed, c.postT = true, 0.1; local a = Cine.simScale(c)
      c.postT = 0.5; local b = Cine.simScale(c)
      return a == Cine.SLOWMO and b == 1
    end)())
end
