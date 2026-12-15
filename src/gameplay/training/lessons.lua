-- Tutorial Academy: 11 lessons, each a list of steps checked against real match events.
-- A step: text, hint (PC + touch control), btn (touch button to highlight), need (count shown as n/need),
--   setup(m, st)                 place players via Scene (real players, real ball)
--   update(m, st, ev, dt, inp)   -> nil | "ok", msg | "fail", msg | "progress"
--   demo(m, t, ds) -> input|nil  scripted input fed through the SAME match:update path (nil = demo over)
--   timeout = seconds before "TIME UP" (optional)
-- Pure Lua (no love.*).
local S = require("src.gameplay.training.scene")
local E = require("src.gameplay.training.evaluator")

local W, H = S.W, S.H
local CY = H / 2

---------------------------------------------------------------- shared checks
local function find(ev, t, team)
  for _, e in ipairs(ev) do
    if e.type == t and (team == nil or e.team == team) then return e end
  end
end
local function lostMsg(ev)
  local e = find(ev, "won", 2)
  if not e then return nil end
  if e.how == "tackle" then return "TACKLED - KEEP THE BALL AWAY FROM THE DEFENDER" end
  return "INTERCEPTED - PICK A CLEAR PASSING LANE"
end
local function isOut(m) return m.phase == "out_of_play" or m.phase == "setpiece" end
local function near(p, x, y, r) return (p.x - x) ^ 2 + (p.y - y) ^ 2 <= r * r end
local function speed(p) return math.sqrt((p.vx or 0) ^ 2 + (p.vy or 0) ^ 2) end
local function marker(x, y, r, label) return { k = "marker", x = x, y = y, r = r or 22, label = label } end

-- start following a team-1 shot; returns outcome when known
local function shotOutcome(st, ev, m, dt)
  local sh = find(ev, "shot", 1)
  if sh and not st.shot then st.shot = { t = 0, mode = sh.mode, by = sh.by } end
  return E.trackShot(st, ev, m, dt)
end

---------------------------------------------------------------- demo builders (inputs only)
local function aim(m, tx, ty)
  local c = m.ctrl
  if not c then return 0, 0 end
  local dx, dy = tx - c.x, ty - c.y
  local l = math.sqrt(dx * dx + dy * dy)
  if l < 2 then return 0, 0 end
  return dx / l, dy / l
end

-- aim at target(m) for 0.6s, then perform act once; hold = seconds to hold shoot/pass before release
local function demoAct(target, act, hold)
  return function(m, t, ds)
    if t > 3.4 then return nil end
    local tx, ty = target(m)
    local mx, my = aim(m, tx, ty)
    if t < 0.6 then return { mx = mx, my = my } end
    if ds.done then
      local b, c = m.ball, m.ctrl
      if c and not b.owner and act ~= "shoot" and act ~= "chip" and act ~= "curve" and act ~= "low" then
        local fx, fy = aim(m, b.x + b.vx * 0.25, b.y + b.vy * 0.25)    -- follow through: run onto the pass
        return { mx = fx, my = fy }
      end
      return {}
    end
    hold = hold or 0
    if act == "shoot" or act == "pass_hold" then
      local down = (act == "shoot") and "shootDown" or "passDown"
      local up = (act == "shoot") and "shootUp" or "passUp"
      local first = not ds.started
      ds.started = true
      if t < 0.6 + hold then
        return { mx = mx, my = my, [down] = true, shootPressed = first and act == "shoot" or nil, passPressed = first and act == "pass_hold" or nil }
      end
      ds.done = true
      return { mx = mx, my = my, [up] = true }
    end
    ds.done = true
    if act == "pass" then return { mx = mx, my = my, pass = true } end
    if act == "through" then return { mx = mx, my = my, through = true } end
    if act == "lob" then return { mx = mx, my = my, lob = true } end
    if act == "chip" or act == "curve" or act == "low" then return { mx = mx, my = my, shootMode = act, shootUp = true } end
    if act == "switch" then return { switch = true } end
    return {}
  end
end

-- walk a list of waypoints (optionally sprinting); finishes when the last point is reached
local function demoPath(points, sprint)
  return function(m, t, ds)
    ds.i = ds.i or 1
    local p = points[ds.i]
    if not p or t > 9 then return nil end
    local c = m.ctrl
    if near(c, p[1], p[2], 10) then ds.i = ds.i + 1; return {} end
    local mx, my = aim(m, p[1], p[2])
    return { mx = mx, my = my, sprint = sprint }
  end
end

-- press shoot when the incoming aerial ball is close (headers / volleys)
local function demoAerial(maxZ, minZ, reach)
  return function(m, t, ds)
    if t > 4.5 then return nil end
    local b, c = m.ball, m.ctrl
    if not c then return {} end
    if ds.done then   -- keep attacking the ball while the buffered press waits for contact
      if b.owner or (b.z or 0) < 4 then return {} end
      local mx, my = aim(m, b.x + b.vx * 0.1, b.y + b.vy * 0.1)
      return { mx = mx, my = my }
    end
    -- judge where the ball will be on the next simulated frame (the input is applied after it moves)
    local nx, ny, nz = b.x + b.vx / 60, b.y + b.vy / 60, (b.z or 0) + (b.vz or 0) / 60
    local d = math.sqrt((nx - c.x) ^ 2 + (ny - c.y) ^ 2)
    if not b.owner and c ~= b.lastTouch and nz >= minZ and nz <= maxZ and d < (reach or (minZ >= 18 and 90 or 23)) then
      ds.done = true
      local mx, my = aim(m, W, CY)
      return { mx = mx, my = my, shootPressed = true, shootDown = true }
    end
    if not b.owner and c ~= b.lastTouch and (b.z or 0) > 4 then   -- move to meet the ball's path
      local mx, my = aim(m, nx + b.vx * 0.15, ny + b.vy * 0.15)
      return { mx = mx, my = my }
    end
    return {}
  end
end

-- tackle: close down the carrier, stand-tackle when in reach
local function demoTackle()
  return function(m, t, ds)
    if t > 5 then return nil end
    local o, c = m.ball.owner, m.ctrl
    if not o or o.team == 1 or not c then return {} end
    local mx, my = aim(m, o.x, o.y)
    local d = math.sqrt((o.x - c.x) ^ 2 + (o.y - c.y) ^ 2)
    return { mx = mx, my = my, sprint = d > 40, shootPressed = d < 20 or nil }
  end
end

-- two-step free kick / corner: aim, lock (shoot), wait for power, lock, place, kick
local function demoSetPiece(adx, ady, power, px, py)
  return function(m, t, ds)
    if t > 8 then return nil end
    local sp = m.setpiece
    if not sp then return {} end
    if not sp.ready or sp.t < sp.ready then return {} end
    if (sp.stage == "aim" or not sp.stage) and not ds.a then
      ds.aT = (ds.aT or 0) + 1
      if ds.aT < 30 then return { mx = adx, my = ady } end
      ds.a = true
      return { shootPressed = true }
    end
    if sp.stage == "power" and (sp.power or 0) >= power and (sp.powerDir or 1) > 0 then return { shootPressed = true } end
    if sp.stage == "place" then
      ds.pT = (ds.pT or 0) + 1
      if ds.pT < 26 then return { mx = px, my = py } end
      return { shootPressed = true }
    end
    return {}
  end
end

local function demoPenalty(aimY, aimZ)
  return function(m, t, ds)
    if t > 4.5 then return nil end
    local so = m.shootout
    if not so or so.state ~= "aim" then return {} end
    if t < 0.5 then return { my = aimY, mx = aimZ } end
    if t < 1.0 then return { shootDown = true } end
    return { shootUp = true }
  end
end

local function demoDive(dir)
  return function(m, t, ds)
    if t > 4.5 then return nil end
    local so = m.shootout
    if so and so.state == "flight" then
      local vy = m.ball.vy or 0
      return { my = (math.abs(vy) > 5) and (vy > 0 and 1 or -1) or dir }
    end
    return {}
  end
end

---------------------------------------------------------------- lessons
local L = {}

L[#L + 1] = {
  id = "movement", title = "MOVEMENT",
  objective = "Move your player in every direction, sprint and control your speed.",
  howto = { "ARROWS / LEFT STICK MOVE THE PLAYER", "HOLD SHIFT / DASH TO SPRINT", "LET GO TO SLOW DOWN AND STOP" },
  steps = {
    {
      text = "MOVE IN ALL FOUR DIRECTIONS", hint = "ARROW KEYS  ·  TOUCH: LEFT STICK", need = 4,
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 10, x = W / 2, y = CY }, ball = "ctrl",
          cones = { { x = W / 2 - 60, y = CY - 60 }, { x = W / 2 + 60, y = CY - 60 }, { x = W / 2 - 60, y = CY + 60 }, { x = W / 2 + 60, y = CY + 60 } } })
      end,
      update = function(m, st, ev, dt, inp, evs)
        st.n = E.dirCount(evs)
        if st.n >= 4 then return "ok", "ALL DIRECTIONS COVERED" end
      end,
      demo = demoPath({ { W / 2 + 50, CY }, { W / 2 + 50, CY + 50 }, { W / 2 - 10, CY + 50 }, { W / 2 - 10, CY - 10 } }),
    },
    {
      text = "JOG INTO THE MARKER AND STOP INSIDE IT", hint = "RELEASE THE STICK TO STOP  ·  NO SPRINT",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 10, x = W / 2, y = CY }, ball = "ctrl" })
        st.tx, st.ty = W / 2 + 160, CY - 70
        m.trainingProps = { marker(st.tx, st.ty, 22, "STOP HERE") }
      end,
      update = function(m, st)
        local c = m.ctrl
        if c and near(c, st.tx, st.ty, 22) then
          st.inT = (st.inT or 0) + 1
          if speed(c) < 30 and st.inT > 6 then return "ok", "NICE CONTROL" end
        else st.inT = 0 end
      end,
      demo = demoPath({ { W / 2 + 160, CY - 70 } }),
      timeout = 15,
    },
    {
      text = "SPRINT TO THE FAR MARKER", hint = "HOLD SHIFT  ·  TOUCH: HOLD DASH", btn = "sprint",
      setup = function(m, st, evs)
        S.setup(m, { ctrl = { slot = 10, x = W / 2 - 120, y = CY }, ball = "ctrl" })
        st.tx, st.ty = W / 2 + 260, CY + 40
        st.sprint0 = evs.move.sprintT
        m.trainingProps = { marker(st.tx, st.ty, 26, "SPRINT") }
      end,
      update = function(m, st, ev, dt, inp, evs)
        if m.ctrl and near(m.ctrl, st.tx, st.ty, 26) then
          if evs.move.sprintT - st.sprint0 >= 0.6 then return "ok", "FULL SPEED" end
          return "fail", "HOLD SPRINT WHILE YOU RUN"
        end
      end,
      demo = demoPath({ { W / 2 + 260, CY + 40 } }, true),
      timeout = 12,
    },
    {
      text = "CHANGE DIRECTION: TOUCH MARKER A, THEN B", hint = "TURN SHARPLY AFTER A",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 10, x = W / 2 - 60, y = CY }, ball = "ctrl" })
        st.a = { x = W / 2 + 120, y = CY - 40 }
        st.b = { x = W / 2 - 20, y = CY + 90 }
        st.hitA = false
        m.trainingProps = { marker(st.a.x, st.a.y, 20, "A"), marker(st.b.x, st.b.y, 20, "B") }
      end,
      update = function(m, st)
        local c = m.ctrl
        if not st.hitA and near(c, st.a.x, st.a.y, 20) then st.hitA = true; m.trainingProps[1].done = true; return "progress" end
        if st.hitA and near(c, st.b.x, st.b.y, 20) then return "ok", "SHARP TURN" end
      end,
      demo = demoPath({ { W / 2 + 120, CY - 40 }, { W / 2 - 20, CY + 90 } }, true),
      timeout = 15,
    },
  },
}

L[#L + 1] = {
  id = "passing", title = "PASSING",
  objective = "Pick a teammate, aim, set the power and keep the ball moving.",
  howto = { "AIM WITH THE STICK TOWARDS A TEAMMATE", "TAP PASS FOR A SHORT PASS", "HOLD PASS LONGER FOR MORE POWER" },
  steps = {
    {
      text = "PASS TO THE HIGHLIGHTED TEAMMATE", hint = "AIM + S  ·  TOUCH: AIM + PASS", btn = "pass",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 8, x = 480, y = CY }, ball = "ctrl",
          mates = { { slot = 10, x = 640, y = CY - 80 }, { slot = 11, x = 640, y = CY + 90 } } })
        st.target = m:get(1, 10)
        m.trainingProps = { { k = "marker", follow = st.target, r = 18, label = "PASS" } }
      end,
      update = function(m, st, ev)
        local r = find(ev, "received", 1)
        if r then
          if r.by == st.target then return "ok", "CLEAN PASS" end
          return "fail", "WRONG TEAMMATE - AIM AT THE HIGHLIGHTED ONE"
        end
        local l = lostMsg(ev); if l then return "fail", l end
        if isOut(m) then return "fail", "OUT OF PLAY - AIM AT YOUR TEAMMATE" end
      end,
      demo = demoAct(function(m) local q = m:get(1, 10); return q.x, q.y end, "pass"),
      timeout = 15,
    },
    {
      text = "SELECT THE OTHER TEAMMATE", hint = "AIM DOWN-RIGHT, THEN PASS", btn = "pass",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 8, x = 480, y = CY }, ball = "ctrl",
          mates = { { slot = 10, x = 640, y = CY - 80 }, { slot = 11, x = 640, y = CY + 90 } } })
        st.target = m:get(1, 11)
        m.trainingProps = { { k = "marker", follow = st.target, r = 18, label = "PASS" } }
      end,
      update = function(m, st, ev)
        local r = find(ev, "received", 1)
        if r then
          if r.by == st.target then return "ok", "GOOD SELECTION" end
          return "fail", "WRONG TEAMMATE - YOUR AIM PICKS THE RECEIVER"
        end
        local l = lostMsg(ev); if l then return "fail", l end
        if isOut(m) then return "fail", "OUT OF PLAY - AIM AT YOUR TEAMMATE" end
      end,
      demo = demoAct(function(m) local q = m:get(1, 11); return q.x, q.y end, "pass"),
      timeout = 15,
    },
    {
      text = "POWER: HOLD PASS TO REACH THE FAR TEAMMATE", hint = "HOLD S, RELEASE  ·  TOUCH: HOLD PASS", btn = "pass",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 8, x = 420, y = CY + 30 }, ball = "ctrl",
          mates = { { slot = 9, x = 820, y = CY - 30 } } })
        st.target, st.maxCharge = m:get(1, 9), 0
        m.trainingProps = { { k = "marker", follow = st.target, r = 18, label = "LONG PASS" } }
      end,
      update = function(m, st, ev)
        local c = m:get(1, 8)
        if m.ball.owner == c then st.maxCharge = math.max(st.maxCharge, c.passCharge or 0) end
        local r = find(ev, "received", 1)
        if r and r.by == st.target then
          if st.maxCharge >= 0.4 then return "ok", "WEIGHTED PERFECTLY" end
          return "fail", "TOO SOFT - HOLD PASS LONGER FOR DISTANCE"
        end
        local l = lostMsg(ev); if l then return "fail", l end
        if isOut(m) then return "fail", "OUT OF PLAY" end
      end,
      demo = demoAct(function(m) local q = m:get(1, 9); return q.x, q.y end, "pass_hold", 0.55),
      timeout = 15,
    },
    {
      text = "RECEIVE AND PASS: 4 PASSES IN A ROW", hint = "EACH RECEIVER BECOMES YOU - KEEP IT MOVING", btn = "pass", need = 4,
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 8, x = 480, y = CY }, ball = "ctrl", difficulty = "training_passive",
          mates = { { slot = 10, x = 640, y = CY - 90 }, { slot = 11, x = 650, y = CY + 90 }, { slot = 6, x = 560, y = CY + 170 } },
          opps = { { slot = 8, x = 580, y = CY + 10 } } })
        st.n = 0
      end,
      update = function(m, st, ev)
        if find(ev, "received", 1) then
          st.n = st.n + 1
          if st.n >= 4 then return "ok", "4 IN A ROW - GREAT TEMPO" end
          return "progress"
        end
        local l = lostMsg(ev); if l then return "fail", l end
        if isOut(m) then return "fail", "OUT OF PLAY - COUNT RESET" end
      end,
      demo = function(m, t, ds)
        if t > 12 then return nil end
        local b, c = m.ball, m.ctrl
        if b.owner == c then
          ds.hold = (ds.hold or 0) + 1
          if ds.hold < 20 then return {} end
          ds.hold = 0
          local best, bd
          for _, q in ipairs(m.players) do
            if q.team == 1 and q ~= c and q ~= ds.prev and not q.dismissed and q.role ~= "GK" then
              local d = S.dist(q, c)
              if not bd or d < bd then best, bd = q, d end
            end
          end
          ds.prev = c
          local mx, my = aim(m, best.x, best.y)
          return { mx = mx, my = my, pass = true }
        end
        if not b.owner and c then local fx, fy = aim(m, b.x, b.y); return { mx = fx, my = fy } end
        return {}
      end,
      timeout = 40,
    },
  },
}

L[#L + 1] = {
  id = "through_balls", title = "THROUGH BALLS",
  objective = "Play the ball into space for a teammate running in behind.",
  howto = { "LOOK FOR SPACE BEHIND THE DEFENDER", "X SENDS A THROUGH BALL AHEAD OF THE RUNNER", "PASS AS THE RUNNER STARTS HIS RUN" },
  steps = {
    {
      text = "SEND A THROUGH BALL INTO THE SPACE", hint = "AIM AT THE SPACE + X  ·  TOUCH: THROUGH", btn = "through",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 8, x = 560, y = CY + 20 }, ball = "ctrl", difficulty = "training_passive",
          mates = { { slot = 10, x = 700, y = CY - 70 } }, opps = { { slot = 4, x = 760, y = CY } }, gk2 = true })
        st.runner, st.def = m:get(1, 10), m:get(2, 4)
        m.trainingProps = { marker(860, CY - 70, 36, "SPACE") }
      end,
      update = function(m, st, ev)
        local rel = find(ev, "release", 1)
        if rel and rel.kind ~= "through" then return "fail", "USE THROUGH (X), NOT A NORMAL PASS" end
        local r = find(ev, "received", 1)
        if r and r.kind == "through" and r.by.x > st.def.x then return "ok", "SPLIT THE DEFENCE" end
        if r then return "fail", "RECEIVED IN FRONT OF THE DEFENDER - PLAY IT INTO SPACE" end
        local l = lostMsg(ev); if l then return "fail", l end
        if isOut(m) then return "fail", "TOO MUCH POWER - IT RAN OUT" end
      end,
      demo = demoAct(function() return 860, CY - 70 end, "through"),
      timeout = 15,
    },
    {
      text = "TIMING: PASS WHEN THE RUNNER STARTS", hint = "WAIT FOR 'RUN!' THEN PRESS X", btn = "through",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 8, x = 560, y = CY + 20 }, ball = "ctrl", difficulty = "training_passive",
          mates = { { slot = 10, x = 690, y = CY - 70 } }, opps = { { slot = 4, x = 760, y = CY - 10 } }, gk2 = true })
        st.runner, st.def, st.t = m:get(1, 10), m:get(2, 4), 0
        m.trainingProps = { { k = "marker", follow = st.runner, r = 16, label = "WAIT" } }
      end,
      update = function(m, st, ev, dt)
        st.t = st.t + dt
        if st.t >= 1.6 and not st.running then
          st.running = true
          st.runner.trainingRun = { x = 930, y = CY - 70 }
          st.runner.trainingAnchor = { x = 930, y = CY - 70 }
          m.trainingProps[1].label = "RUN!"
          m.trainingProps[1].hot = true
        end
        local rel = find(ev, "release", 1)
        if rel then
          if not st.running then return "fail", "TOO EARLY - WAIT FOR THE RUN" end
          if rel.kind ~= "through" then return "fail", "USE THROUGH (X)" end
        end
        local r = find(ev, "received", 1)
        if r and r.by == st.runner and r.by.x > st.def.x then return "ok", "PERFECT TIMING" end
        if r then return "fail", "CAUGHT BEHIND THE DEFENDER" end
        local l = lostMsg(ev); if l then return "fail", l end
        if isOut(m) then return "fail", "OUT OF PLAY" end
      end,
      demo = function(m, t, ds)
        if t < 1.7 then return {} end
        return demoAct(function() return 900, CY - 70 end, "through")(m, t - 1.1, ds)
      end,
      timeout = 15,
    },
    {
      text = "CREATE A CHANCE: THROUGH BALL, THEN SHOOT", hint = "X TO RELEASE THE RUNNER, A TO FINISH", btn = "through",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 8, x = 600, y = CY + 30 }, ball = "ctrl", difficulty = "training_passive",
          mates = { { slot = 10, x = 740, y = CY - 60, run = { x = 900, y = CY - 50 } } },
          opps = { { slot = 4, x = 800, y = CY + 70 } }, gk2 = true })
        st.runner = m:get(1, 10)
      end,
      update = function(m, st, ev, dt)
        local r = find(ev, "received", 1)
        if r and r.kind == "through" then st.got = true end
        if st.got then
          local sh = find(ev, "shot", 1)
          if sh then
            st.shotT = 0
          end
        end
        if st.shotT then
          st.shotT = st.shotT + dt
          if find(ev, "goal", 1) then return "ok", "GOAL! CHANCE CREATED AND TAKEN" end
          if st.shotT > 0.4 then return "ok", "CHANCE CREATED" end
        end
        local l = lostMsg(ev); if l then return "fail", l end
        if isOut(m) then return "fail", "OUT OF PLAY" end
      end,
      demo = function(m, t, ds)
        if ds.shoot then return demoAct(function() return W, CY end, "shoot", 0.2)(m, t - ds.shoot, ds.sd) end
        local b, c = m.ball, m.ctrl
        if ds.done and b.owner == c and c.slot == 10 then ds.shoot, ds.sd = t - 0.6, {} end
        return demoAct(function() return 900, CY - 50 end, "through")(m, t, ds)
      end,
      timeout = 18,
    },
  },
}

L[#L + 1] = {
  id = "shooting", title = "SHOOTING",
  objective = "Hit the target, place your shot and use power from distance.",
  howto = { "A SHOOTS. FACING GOAL, THE SHOT IS PLACED AWAY FROM THE KEEPER", "HOLD A LONGER FOR A HARDER SHOT (MORE ERROR)", "CLOSER AND MORE CENTRAL = EASIER CHANCE" },
  steps = {
    {
      text = "SHOOT ON TARGET", hint = "AIM AT GOAL + A  ·  TOUCH: SHOOT", btn = "shoot",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 10, x = W - 150, y = CY - 10 }, ball = "ctrl", gk2 = true })
        st.shot = nil
      end,
      update = function(m, st, ev, dt)
        local o = shotOutcome(st, ev, m, dt)
        if o == "goal" then return "ok", "GOAL!" end
        if o == "saved" then return "ok", "ON TARGET - SAVED" end
        if o == "miss" then return "fail", "OFF TARGET - AIM BETWEEN THE POSTS" end
      end,
      demo = demoAct(function() return W, CY - 30 end, "shoot", 0.25),
      timeout = 12,
    },
    {
      text = "DIRECTION: SCORE IN THE OPEN SIDE", hint = "FACE THE GOAL - YOUR SHOT GOES AWAY FROM THE KEEPER", btn = "shoot",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 10, x = W - 175, y = CY + 30 }, ball = "ctrl", gk2 = { x = W - 22, y = CY - 26 } })
        st.shot = nil
        m.trainingProps = { { k = "goal_target", y = CY + 30, z = 12, r = 18, zr = 16 } }
      end,
      update = function(m, st, ev, dt)
        local o = shotOutcome(st, ev, m, dt)
        if o == "goal" then m.trainingProps[1].hit = true; return "ok", "OPEN SIDE - GOAL" end
        if o == "saved" then return "fail", "SAVED - FACE THE GOAL SO THE SHOT IS PLACED" end
        if o then return "fail", "WIDE - FACE THE GOAL WHEN YOU SHOOT" end
      end,
      demo = demoAct(function() return W, CY + 30 end, "shoot", 0.2),
      timeout = 12,
    },
    {
      text = "POWER: SCORE OR FORCE A SAVE FROM DISTANCE", hint = "HOLD A LONGER, RELEASE", btn = "shoot",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 10, x = W - 260, y = CY + 30 }, ball = "ctrl", gk2 = true })
        st.shot = nil
      end,
      update = function(m, st, ev, dt)
        local o = shotOutcome(st, ev, m, dt)
        if o == "goal" then return "ok", "LONG-RANGE GOAL!" end
        if o == "saved" then return "ok", "STINGING SHOT - SAVED" end
        if o == "miss" then return "fail", "OFF TARGET - LESS POWER, MORE AIM" end
      end,
      demo = demoAct(function() return W, CY + 20 end, "shoot", 0.24),
      timeout = 12,
    },
    {
      text = "FINISH INSIDE THE BOX: BEAT THE KEEPER", hint = "AIM AWAY FROM THE KEEPER", btn = "shoot",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 10, x = W - 175, y = CY - 70 }, ball = "ctrl", gk2 = true,
          opps = { { slot = 5, x = W - 260, y = CY - 40 } } })
        st.shot = nil
      end,
      update = function(m, st, ev, dt)
        local o = shotOutcome(st, ev, m, dt)
        if o == "goal" then return "ok", "CLINICAL FINISH" end
        if o == "saved" then return "fail", "SAVED - PLACE IT AWAY FROM THE KEEPER" end
        if o == "miss" then return "fail", "MISSED - STAY CALM" end
        local l = lostMsg(ev); if l then return "fail", "TOO SLOW - SHOOT BEFORE THE DEFENDER ARRIVES" end
      end,
      demo = demoAct(function() return W, CY + 32 end, "shoot", 0.2),
      timeout = 12,
    },
  },
}

L[#L + 1] = {
  id = "adv_shooting", title = "ADVANCED SHOOTING",
  objective = "Chips, driven shots, curlers, headers and volleys with the real shot controls.",
  howto = { "CHIP: CTRL+A  ·  TOUCH: SWIPE UP ON SHOOT", "DRIVEN: DOUBLE-TAP A  ·  SWIPE SIDEWAYS", "CURVE: E  ·  SWIPE DOWN ON SHOOT",
            "HEADER / VOLLEY: PRESS A AS THE BALL ARRIVES", "BACK TO GOAL + HIGH BALL = BICYCLE KICK" },
  steps = {
    {
      text = "CHIP THE KEEPER", hint = "CTRL+A  ·  TOUCH: SWIPE UP ON SHOOT", btn = "shoot",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 10, x = W - 250, y = CY }, ball = "ctrl", gk2 = { x = W - 150, y = CY } })
        st.shot = nil
      end,
      update = function(m, st, ev, dt)
        local o = shotOutcome(st, ev, m, dt)
        if o and st.shot.mode ~= "chip" then return "fail", "THAT WAS NOT A CHIP - CTRL+A / SWIPE UP" end
        if o == "goal" then return "ok", "CHIPPED HIM!" end
        if o then return "fail", "THE CHIP DID NOT GO IN - TRY AGAIN" end
      end,
      demo = demoAct(function() return W, CY end, "chip"),
      timeout = 12,
    },
    {
      text = "DRIVEN SHOT ON TARGET", hint = "DOUBLE-TAP A  ·  TOUCH: SWIPE SIDEWAYS ON SHOOT", btn = "shoot",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 10, x = W - 210, y = CY + 40 }, ball = "ctrl", gk2 = true })
        st.shot = nil
      end,
      update = function(m, st, ev, dt)
        local o = shotOutcome(st, ev, m, dt)
        if o and st.shot.mode ~= "low" then return "fail", "NOT DRIVEN - DOUBLE-TAP A / SWIPE SIDEWAYS" end
        if o == "goal" or o == "saved" then return "ok", (o == "goal") and "DRILLED IN LOW" or "LOW AND HARD - SAVED" end
        if o then return "fail", "OFF TARGET" end
      end,
      demo = demoAct(function() return W, CY + 30 end, "low"),
      timeout = 12,
    },
    {
      text = "CURL A SHOT ON TARGET", hint = "E  ·  TOUCH: SWIPE DOWN ON SHOOT", btn = "shoot",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 10, x = W - 220, y = CY - 90 }, ball = "ctrl", gk2 = true })
        st.shot = nil
      end,
      update = function(m, st, ev, dt)
        local o = shotOutcome(st, ev, m, dt)
        if o and st.shot.mode ~= "curve" then return "fail", "NO CURVE - PRESS E / SWIPE DOWN" end
        if o == "goal" or o == "saved" then return "ok", (o == "goal") and "CURLED IN!" or "CURLER - SAVED" end
        if o then return "fail", "CURLED WIDE" end
      end,
      demo = demoAct(function() return W, CY + 20 end, "curve"),
      timeout = 12,
    },
    {
      text = "HEAD THE CROSS ON TARGET", hint = "PRESS A AS THE CROSS ARRIVES", btn = "shoot",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 9, x = W - 120, y = CY - 10 }, mates = { { slot = 11, x = W - 240, y = 80 } },
          ball = { 1, 11 }, gk2 = true })
        m.ctrl = m:get(1, 9)
        st.t, st.shot = 0, nil
      end,
      update = function(m, st, ev, dt)
        st.t = st.t + dt
        if st.t >= 0.8 and not st.crossed then
          st.crossed = true
          m:lobPassTo(m:get(1, 11), m:get(1, 9))
        end
        if st.crossed and m.ball.owner ~= m:get(1, 11) then m.ctrl = m:get(1, 9) end   -- you are the striker
        local o = shotOutcome(st, ev, m, dt)
        if o and st.shot.mode ~= "header" and st.shot.mode ~= "bicycle" then return "fail", "NOT A HEADER - PRESS A WHILE THE BALL IS HIGH" end
        if o == "goal" or o == "saved" then
          local w = (st.shot.mode == "bicycle") and "BICYCLE KICK!" or "HEADER"
          return "ok", w .. ((o == "goal") and " - GOAL!" or " ON TARGET")
        end
        if o then return "fail", "HEADED WIDE" end
        if st.crossed and not st.shot and (m.ball.owner or isOut(m)) and st.t > 2.0 then return "fail", "MISSED THE CROSS - PRESS A EARLIER" end
      end,
      demo = demoAerial(44, 18),
      timeout = 8,
    },
    {
      text = "VOLLEY THE DROPPING BALL", hint = "PRESS A WHEN THE BALL IS AT KNEE HEIGHT", btn = "shoot",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 9, x = W - 150, y = CY + 10 }, mates = { { slot = 8, x = W - 330, y = CY + 70 } },
          ball = { 1, 8 }, gk2 = true })
        m.ctrl = m:get(1, 9)
        st.t, st.shot = 0, nil
      end,
      update = function(m, st, ev, dt)
        st.t = st.t + dt
        if st.t >= 0.8 and not st.fed then
          st.fed = true
          m:lobPassTo(m:get(1, 8), m:get(1, 9))
        end
        if st.fed and m.ball.owner ~= m:get(1, 8) then m.ctrl = m:get(1, 9) end
        local o = shotOutcome(st, ev, m, dt)
        if o and st.shot.mode == "header" then return "fail", "THAT WAS A HEADER - WAIT FOR THE BALL TO DROP" end
        if o and st.shot.mode ~= "volley" then return "fail", "LET IT DROP, THEN STRIKE BEFORE IT BOUNCES" end
        if o == "goal" or o == "saved" then return "ok", (o == "goal") and "VOLLEY - GOAL!" or "VOLLEY ON TARGET" end
        if o then return "fail", "VOLLEYED WIDE" end
        if st.fed and not st.shot and (m.ball.owner or isOut(m)) and st.t > 2.0 then return "fail", "TOO LATE - IT BOUNCED OR WAS CONTROLLED" end
      end,
      -- no demo: the engine's volley window is a single frame (see report); the brief explains the timing
      timeout = 8,
    },
  },
}

L[#L + 1] = {
  id = "dribbling", title = "DRIBBLING",
  objective = "Keep the ball close, change direction, sprint with it and beat a defender.",
  howto = { "THE BALL STAYS AT YOUR FEET WHILE YOU MOVE", "SPRINTING PUSHES THE BALL FURTHER AHEAD", "TURN AWAY FROM DEFENDERS TO PROTECT IT" },
  steps = {
    {
      text = "DRIBBLE THROUGH THE 4 GATES IN ORDER", hint = "WEAVE BETWEEN THE CONE GATES", need = 4,
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 10, x = 520, y = CY }, ball = "ctrl" })
        st.gates, st.n = {}, 0
        local ys = { CY - 60, CY + 40, CY - 60, CY + 40 }
        m.trainingProps = {}
        for i = 1, 4 do
          local g = { k = "gate", x1 = 560 + i * 90, y1 = ys[i] - 26, x2 = 560 + i * 90, y2 = ys[i] + 26, num = i }
          st.gates[i] = g
          m.trainingProps[#m.trainingProps + 1] = g
        end
        st.gates[1].active = true
        st.px, st.py = m.ball.x, m.ball.y
      end,
      update = function(m, st, ev)
        local b, c = m.ball, m.ctrl
        local g = st.gates[st.n + 1]
        if g and b.owner == c and S.crosses(st.px, st.py, b.x, b.y, g.x1, g.y1, g.x2, g.y2) then
          g.done, g.active = true, false
          st.n = st.n + 1
          if st.gates[st.n + 1] then st.gates[st.n + 1].active = true end
          if st.n >= 4 then return "ok", "SMOOTH DRIBBLING" end
          st.px, st.py = b.x, b.y
          return "progress"
        end
        st.px, st.py = b.x, b.y
        if isOut(m) then return "fail", "OUT OF PLAY" end
      end,
      demo = demoPath({ { 650, CY - 60 }, { 740, CY + 40 }, { 830, CY - 60 }, { 920, CY + 40 }, { 960, CY + 40 } }),
      timeout = 25,
    },
    {
      text = "SPRINT WITH THE BALL TO THE MARKER", hint = "HOLD SHIFT / DASH WITH THE BALL", btn = "sprint",
      setup = function(m, st, evs)
        S.setup(m, { ctrl = { slot = 10, x = 480, y = CY }, ball = "ctrl" })
        st.sprint0 = evs.move.sprintT
        m.trainingProps = { marker(820, CY - 20, 26, "SPRINT") }
      end,
      update = function(m, st, ev, dt, inp, evs)
        local c = m.ctrl
        if m.ball.owner == c and near(c, 820, CY - 20, 26) then
          if evs.move.sprintT - st.sprint0 >= 0.6 then return "ok", "FAST AND CONTROLLED" end
          return "fail", "HOLD SPRINT ON THE WAY"
        end
        if isOut(m) then return "fail", "OUT OF PLAY" end
      end,
      demo = demoPath({ { 820, CY - 20 } }, true),
      timeout = 12,
    },
    {
      text = "BEAT THE DEFENDER: GET PAST HIM WITH THE BALL", hint = "FEINT ONE WAY, GO THE OTHER  ·  SPRINT INTO SPACE",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 10, x = 600, y = CY }, ball = "ctrl", opps = { { slot = 4, x = 730, y = CY } }, difficulty = "normal" })
        st.def = m:get(2, 4)
      end,
      update = function(m, st, ev)
        local c = m.ctrl
        if m.ball.owner and m.ball.owner.team == 1 and c.x > st.def.x + 40 and c.x > 760 then return "ok", "LEFT HIM BEHIND" end
        local l = lostMsg(ev); if l then return "fail", l end
        if isOut(m) then return "fail", "OUT OF PLAY" end
      end,
      demo = demoPath({ { 690, CY - 70 }, { 820, CY - 60 } }, true),
      timeout = 15,
    },
    {
      text = "PROTECT THE BALL FOR 5 SECONDS", hint = "KEEP YOUR BODY BETWEEN BALL AND DEFENDER", need = 5,
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 10, x = 620, y = CY }, ball = "ctrl", opps = { { slot = 6, x = 700, y = CY - 20 } }, difficulty = "normal" })
        st.def, st.hold, st.n = m:get(2, 6), 0, 0
      end,
      update = function(m, st, ev, dt)
        if m.ball.owner and m.ball.owner.team == 1 then st.hold = st.hold + dt end
        st.n = math.floor(st.hold)
        if st.hold >= 5 then return "ok", "POSSESSION KEPT" end
        local l = lostMsg(ev); if l then return "fail", l end
        if isOut(m) then return "fail", "OUT OF PLAY" end
      end,
      demo = function(m, t)
        if t > 5.5 then return nil end
        local d, c = m:get(2, 6), m.ctrl
        local mx, my = aim(m, c.x + (c.x - d.x), c.y + (c.y - d.y))
        return { mx = mx, my = my }
      end,
      timeout = 20,
    },
  },
}

L[#L + 1] = {
  id = "defending", title = "DEFENDING",
  objective = "Stay goal-side, switch to the right player, tackle cleanly and cut out passes.",
  howto = { "STAY BETWEEN THE ATTACKER AND YOUR GOAL", "Q / PASS (OFF THE BALL) SWITCHES PLAYER", "A / SHOOT (OFF THE BALL) = STANDING TACKLE, D = SLIDE",
            "HOLD S / DASH TO PRESS THE CARRIER" },
  steps = {
    {
      text = "STAY GOAL-SIDE OF THE ATTACKER FOR 4 SECONDS", hint = "MIRROR HIS MOVES, DON'T DIVE IN", need = 4,
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 4, x = 560, y = CY }, gk1 = true, opps = { { slot = 10, x = 700, y = CY } }, ball = { 2, 10 } })
        st.att, st.hold, st.n = m:get(2, 10), 0, 0
      end,
      update = function(m, st, ev, dt)
        local c, a = m.ctrl, st.att
        if find(ev, "won", 1) then return "ok", "BALL WON" end
        if find(ev, "shot", 2) then return "fail", "HE GOT A SHOT AWAY" end
        if a.x < c.x - 14 then return "fail", "HE GOT PAST - STAY GOAL-SIDE" end
        if c.x < a.x and math.abs(c.y - a.y) < 50 and S.dist(c, a) < 90 then st.hold = st.hold + dt end
        st.n = math.floor(st.hold)
        if st.hold >= 4 then return "ok", "SOLID POSITIONING" end
      end,
      demo = function(m, t)
        if t > 4.5 then return nil end
        local a = m:get(2, 10)
        local mx, my = aim(m, a.x - 34, a.y)
        return { mx = mx, my = my }
      end,
      timeout = 15,
    },
    {
      text = "SWITCH TO THE DEFENDER NEAREST THE BALL", hint = "Q  ·  TOUCH: PASS (WHEN NOT ON THE BALL)", btn = "pass",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 2, x = 260, y = CY + 190 }, mates = { { slot = 5, x = 380, y = CY - 10 } }, gk1 = true,
          opps = { { slot = 10, x = 480, y = CY } }, ball = { 2, 10 }, difficulty = "training_passive" })
        m.ctrl = m:get(1, 2)
        st.near = m:get(1, 5)
        m.trainingProps = { { k = "marker", follow = st.near, r = 16, label = "SWITCH" } }
      end,
      update = function(m, st, ev, dt, inp)
        if inp and inp.switch then st.pressed = true end
        if st.pressed and m.ctrl == st.near then return "ok", "RIGHT PLAYER SELECTED" end
      end,
      demo = demoAct(function(m) return m.ctrl.x, m.ctrl.y end, "switch"),
      timeout = 10,
    },
    {
      text = "TACKLE TO WIN THE BALL CLEANLY", hint = "GET CLOSE, THEN A  ·  TOUCH: TACKLE", btn = "shoot",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 4, x = 400, y = CY }, gk1 = true, opps = { { slot = 10, x = 480, y = CY } }, ball = { 2, 10 } })
        st.att = m:get(2, 10)
      end,
      update = function(m, st, ev)
        if find(ev, "foul", 1) then return "fail", "FOUL! TIME YOUR TACKLE" end
        local w = find(ev, "won", 1)
        if w then return "ok", (w.how == "tackle") and "CLEAN TACKLE" or "BALL WON" end
        if find(ev, "shot", 2) then return "fail", "HE GOT A SHOT AWAY" end
        if st.att.x < m.ctrl.x - 30 then return "fail", "HE GOT PAST - CLOSE HIM DOWN" end
      end,
      demo = demoTackle(),
      timeout = 12,
    },
    {
      text = "INTERCEPT THE PASS", hint = "STEP INTO THE PASSING LANE BEFORE HE PASSES",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 4, x = 430, y = CY + 20 }, gk1 = true,
          opps = { { slot = 8, x = 540, y = CY - 90 }, { slot = 10, x = 380, y = CY + 80, anchor = true } }, ball = { 2, 8 } })
        st.t, st.passer, st.target = 0, m:get(2, 8), m:get(2, 10)
        m.trainingProps = { { k = "lane", a = st.passer, b = st.target } }
      end,
      update = function(m, st, ev, dt)
        st.t = st.t + dt
        if st.t >= 1.5 and not st.passed and m.ball.owner == st.passer then
          st.passed = true
          m:passTo(st.passer, st.target, 0.85, true)
        end
        local w = find(ev, "won", 1)
        if w then return "ok", (w.how == "interception") and "READ IT - INTERCEPTED" or "BALL WON" end
        if find(ev, "received", 2) then return "fail", "TOO LATE - CUT THE LANE EARLIER" end
      end,
      demo = function(m, t)
        if t > 3.5 then return nil end
        local p, q, c = m:get(2, 8), m:get(2, 10), m.ctrl
        local b = m.ball
        if not b.owner then
          local mx, my = aim(m, b.x + b.vx * 0.12, b.y + b.vy * 0.12)
          return { mx = mx, my = my, sprint = true }
        end
        local lx, ly = q.x - p.x, q.y - p.y
        local k = math.max(0.2, math.min(0.8, ((c.x - p.x) * lx + (c.y - p.y) * ly) / (lx * lx + ly * ly)))
        local mx, my = aim(m, p.x + lx * k, p.y + ly * k)
        return { mx = mx, my = my, sprint = true }
      end,
      timeout = 8,
    },
    {
      text = "PREVENT A SHOT FOR 6 SECONDS", hint = "PRESS, BLOCK, TACKLE - DON'T LET HIM SHOOT", need = 6,
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 4, x = 300, y = CY }, gk1 = true, difficulty = "normal",
          opps = { { slot = 10, x = 440, y = CY - 20 }, { slot = 9, x = 470, y = CY + 90 } }, ball = { 2, 10 } })
        st.hold, st.n = 0, 0
      end,
      update = function(m, st, ev, dt)
        if find(ev, "shot", 2) then return "fail", "SHOT CONCEDED - GET CLOSER" end
        if find(ev, "won", 1) then return "ok", "BALL WON - NO SHOT" end
        st.hold = st.hold + dt
        st.n = math.floor(st.hold)
        if st.hold >= 6 then return "ok", "SHUT HIM DOWN" end
      end,
      demo = demoTackle(),
      timeout = 12,
    },
  },
}

L[#L + 1] = {
  id = "goalkeeping", title = "GOALKEEPING",
  objective = "Rush out in one-on-ones, distribute, and dive to save penalties.",
  howto = { "YOUR KEEPER POSITIONS, CATCHES AND PARRIES AUTOMATICALLY:", "SOFT SHOTS ARE CAUGHT, HARD ONES PARRIED",
            "HOLD X (OFF THE BALL) = KEEPER RUSHES OUT", "KEEPER HOLDING THE BALL: AIM + S TO DISTRIBUTE", "PENALTIES: UP/DOWN TO DIVE AS HE STRIKES" },
  steps = {
    {
      text = "ONE-ON-ONE: RUSH OUT WHEN HE ENTERS THE BOX", hint = "HOLD X  ·  TOUCH: HOLD GK RUSH (THROUGH)", btn = "through",
      setup = function(m, st)
        S.setup(m, { ctrl = { slot = 4, x = 520, y = CY + 150 }, gk1 = true, difficulty = "normal",
          opps = { { slot = 10, x = 280, y = CY - 10 } }, ball = { 2, 10 } })
        st.rushed = false
      end,
      update = function(m, st, ev, dt, inp)
        if inp and inp.gkRush then st.rushed = true end
        if find(ev, "goal", 2) then
          return "fail", st.rushed and "BEATEN - RUSHING FROM FAR OPENS THE GOAL; GO AS HE ENTERS THE BOX" or "BEATEN - HOLD X AS HE ENTERS THE BOX"
        end
        local w = find(ev, "won", 1)
        if (w and w.by.role == "GK") or find(ev, "save", 1) then
          return "ok", st.rushed and "RUSHED OUT AND SAVED" or "SAVED"
        end
        if w then return "ok", "DANGER CLEARED" end
        local gl = find(ev, "goal_line")
        if gl and gl.side == -1 and not gl.inGoal then return "ok", "FORCED A MISS" end
      end,
      demo = function(m, t)
        if t > 6 then return nil end
        local a = m:get(2, 10)
        return { gkRush = (a.x < 160) or nil }
      end,
      timeout = 12,
    },
    {
      text = "DISTRIBUTE: PASS IT OUT TO A TEAMMATE", hint = "AIM + S  ·  TOUCH: AIM + PASS", btn = "pass",
      setup = function(m, st)
        S.setup(m, { gk1 = { x = 40, y = CY }, mates = { { slot = 2, x = 190, y = CY - 160 }, { slot = 3, x = 200, y = CY + 160 } } })
        local gk = m:get(1, 1)
        S.giveBall(m, gk)
        gk.keeperHands = true
        m.ctrl = gk
      end,
      update = function(m, st, ev)
        local r = find(ev, "received", 1)
        if r and r.from and r.from.role == "GK" then return "ok", "GOOD DISTRIBUTION" end
        if find(ev, "won", 2) then return "fail", "GIVEN AWAY" end
        if isOut(m) then return "fail", "OUT OF PLAY" end
      end,
      demo = demoAct(function(m) local q = m:get(1, 2); return q.x, q.y end, "pass"),
      timeout = 12,
    },
    {
      text = "SAVE A PENALTY: DIVE AS HE STRIKES", hint = "UP OR DOWN AT THE KICK  ·  TOUCH: STICK UP/DOWN",
      setup = function(m) S.penalty(m, 2) end,
      update = function(m, st, ev)
        local p = find(ev, "penalty")
        if p then
          if p.outcome == "save" then return "ok", "PENALTY SAVED!" end
          if p.outcome == "miss" then return "ok", "HE MISSED - YOU PUT HIM OFF" end
          return "fail", "SCORED - GUESS THE OTHER SIDE OR DIVE LATER"
        end
      end,
      demo = demoDive(-1),
      timeout = 12,
    },
  },
}

L[#L + 1] = {
  id = "free_kicks", title = "FREE KICKS",
  objective = "Aim, set the power and add curve or height to beat the wall.",
  howto = { "1  AIM WITH THE STICK, A TO LOCK", "2  A AGAIN WHEN THE POWER BAR IS RIGHT", "3  LEFT/RIGHT = CURVE, UP = OVER THE WALL, A TO KICK" },
  steps = {
    {
      text = "GET THE FREE KICK ON TARGET", hint = "AIM, LOCK, POWER, KICK", btn = "shoot",
      setup = function(m, st)
        S.resetFlow(m)
        S.unparkAll(m)
        m:startSetPiece("freekick", 1, W - 240, CY - 20, "FREE KICK")
        st.shot = nil
      end,
      update = function(m, st, ev, dt)
        if find(ev, "sp_kick") then st.shot = { t = 0 } end
        local o = E.trackShot(st, ev, m, dt)
        if o == "goal" then return "ok", "FREE-KICK GOAL!" end
        if o == "saved" then return "ok", "ON TARGET - SAVED" end
        if o == "miss" then return "fail", "OFF TARGET - CHECK AIM AND POWER" end
      end,
      demo = demoSetPiece(1, -0.05, 0.72, 0, -0.2),
      timeout = 25,
    },
    {
      text = "CURL IT AROUND THE WALL", hint = "IN STEP 3 HOLD LEFT OR RIGHT FOR CURVE", btn = "shoot",
      setup = function(m, st)
        S.resetFlow(m)
        S.unparkAll(m)
        m:startSetPiece("freekick", 1, W - 235, CY + 70, "FREE KICK")
        st.shot = nil
      end,
      update = function(m, st, ev, dt)
        local k = find(ev, "sp_kick")
        if k then st.shot, st.curve = { t = 0 }, math.abs(k.placeX or 0) end
        local o = E.trackShot(st, ev, m, dt)
        if o and st.curve < 0.35 then return "fail", "NOT ENOUGH CURVE - HOLD LEFT/RIGHT IN STEP 3" end
        if o == "goal" or o == "saved" then return "ok", (o == "goal") and "BENT IT IN!" or "CURLED ON TARGET" end
        if o == "miss" then return "fail", "CURLED WIDE - LESS CURVE OR AIM INSIDE" end
      end,
      demo = demoSetPiece(1, -0.25, 0.70, -0.9, -0.1),
      timeout = 25,
    },
    {
      text = "LIFT IT OVER THE WALL", hint = "IN STEP 3 HOLD UP FOR HEIGHT", btn = "shoot",
      setup = function(m, st)
        S.resetFlow(m)
        S.unparkAll(m)
        m:startSetPiece("freekick", 1, W - 215, CY, "FREE KICK")
        st.shot = nil
      end,
      update = function(m, st, ev, dt)
        local k = find(ev, "sp_kick")
        if k then st.shot, st.placeY = { t = 0 }, k.placeY or 0 end
        local o = E.trackShot(st, ev, m, dt)
        if o and (st.placeY or 0) > -0.3 then return "fail", "TOO LOW - HOLD UP IN STEP 3 TO CLEAR THE WALL" end
        if o == "goal" or o == "saved" then return "ok", (o == "goal") and "OVER AND IN!" or "OVER THE WALL - SAVED" end
        if o == "miss" then return "fail", "OVER THE BAR - LESS POWER" end
      end,
      demo = demoSetPiece(1, 0, 0.6, 0, -0.55),
      timeout = 25,
    },
  },
}

L[#L + 1] = {
  id = "corners", title = "CORNERS",
  objective = "Pick a delivery area, set the power and finish the cross.",
  howto = { "1  AIM AT THE AREA, A TO LOCK", "2  A TO LOCK POWER (MORE = FURTHER)", "3  ADJUST, A TO DELIVER - THEN A TO HEAD IT IN" },
  steps = {
    {
      text = "DELIVER INTO THE NEAR-POST ZONE", hint = "AIM, LOCK, POWER, DELIVER", btn = "shoot",
      setup = function(m, st)
        S.resetFlow(m)
        S.unparkAll(m)
        m:startSetPiece("corner", 1, W - 10, 14, "CORNER")
        st.zx, st.zy, st.zr = W - 58, CY - 85, 45
        m.trainingProps = { marker(st.zx, st.zy, st.zr, "NEAR POST") }
      end,
      update = function(m, st, ev)
        if find(ev, "sp_kick") then st.kicked = true end
        if not st.kicked then return end
        local b = m.ball
        local r = find(ev, "received", 1) or find(ev, "shot", 1)
        if (b.z or 0) > 6 then st.air = true end
        local landed = st.air and (b.z or 0) < 3 and not st.landed
        if r or landed then
          st.landed = true
          local x, y = b.x, b.y
          if (x - st.zx) ^ 2 + (y - st.zy) ^ 2 <= (st.zr + 10) ^ 2 then return "ok", "INTO THE DANGER ZONE" end
          return "fail", "MISSED THE ZONE - ADJUST AIM OR POWER"
        end
        if isOut(m) then return "fail", "OUT OF PLAY" end
      end,
      demo = demoSetPiece(-0.2, 1, 0.7, 0, 0),
      timeout = 25,
    },
    {
      text = "MORE POWER: REACH THE PENALTY-SPOT ZONE", hint = "AIM A LITTLE WIDER, LOCK THE POWER HIGHER", btn = "shoot",
      setup = function(m, st)
        S.resetFlow(m)
        S.unparkAll(m)
        m:startSetPiece("corner", 1, W - 10, 14, "CORNER")
        st.zx, st.zy, st.zr = W - 108, CY - 25, 45
        m.trainingProps = { marker(st.zx, st.zy, st.zr, "PENALTY SPOT") }
      end,
      update = function(m, st, ev)
        if find(ev, "sp_kick") then st.kicked = true end
        if not st.kicked then return end
        local b = m.ball
        local r = find(ev, "received", 1) or find(ev, "shot", 1)
        if (b.z or 0) > 6 then st.air = true end
        local landed = st.air and (b.z or 0) < 3 and not st.landed
        if r or landed then
          st.landed = true
          if (b.x - st.zx) ^ 2 + (b.y - st.zy) ^ 2 <= (st.zr + 10) ^ 2 then return "ok", "RIGHT INTO THE MIXER" end
          return "fail", "MISSED THE ZONE - MORE POWER"
        end
        if isOut(m) then return "fail", "OUT OF PLAY" end
      end,
      demo = demoSetPiece(-0.35, 0.95, 0.92, 0, 0),
      timeout = 25,
    },
    {
      text = "FINISH THE CORNER: GET A SHOT FROM THE CROSS", hint = "DELIVER, THEN A AS THE BALL ARRIVES", btn = "shoot",
      setup = function(m, st)
        S.resetFlow(m)
        S.unparkAll(m)
        m:startSetPiece("corner", 1, W - 10, 14, "CORNER")
        st.shot = nil
      end,
      update = function(m, st, ev, dt)
        if find(ev, "sp_kick") then st.kicked, st.t = true, 0 end
        if not st.kicked then return end
        st.t = st.t + dt
        local o = shotOutcome(st, ev, m, dt)
        if o == "goal" then return "ok", "CORNER CONVERTED!" end
        if o then return "ok", "CHANCE FROM THE CORNER" end
        if not st.shot and (find(ev, "won", 2) or isOut(m) or st.t > 4) then return "fail", "NO SHOT - PRESS A AS THE CROSS COMES IN" end
      end,
      demo = function(m, t, ds)
        if m.phase == "setpiece" then return demoSetPiece(-0.35, 0.95, 0.92, 0, 0)(m, t, ds) end
        ds.air = ds.air or {}
        return demoAerial(44, 16, 95)(m, t, ds.air) or {}
      end,
      timeout = 25,
    },
  },
}

L[#L + 1] = {
  id = "penalties", title = "PENALTIES",
  objective = "Aim and power your penalty, then learn to save one.",
  howto = { "STICK UP/DOWN = SIDE, LEFT/RIGHT = HEIGHT", "HOLD A FOR POWER, RELEASE TO SHOOT", "KEEPER: UP/DOWN AS THE TAKER STRIKES" },
  steps = {
    {
      text = "SCORE A PENALTY", hint = "AIM, HOLD A, RELEASE", btn = "shoot",
      setup = function(m) S.penalty(m, 1) end,
      update = function(m, st, ev)
        local p = find(ev, "penalty")
        if p then
          if p.outcome == "goal" then return "ok", "SCORED!" end
          return "fail", (p.outcome == "save") and "SAVED - PICK A CORNER" or "MISSED - LESS POWER"
        end
      end,
      demo = demoPenalty(-0.8, 0.3),
      timeout = 15,
    },
    {
      text = "PICK A TOP CORNER", hint = "FULL SIDE + HEIGHT, THEN SHOOT", btn = "shoot",
      setup = function(m) S.penalty(m, 1) end,
      update = function(m, st, ev)
        local so = m.shootout
        if so and so.state == "aim" then st.aimY, st.aimZ = so.aimY, so.aimZ end
        local p = find(ev, "penalty")
        if p then
          if p.outcome == "goal" and math.abs(st.aimY or 0) >= 0.6 and (st.aimZ or 0) >= 0.7 then return "ok", "TOP CORNER!" end
          if p.outcome == "goal" then return "fail", "SCORED, BUT NOT TOP CORNER - AIM HIGHER AND WIDER" end
          return "fail", (p.outcome == "save") and "SAVED" or "MISSED - TOO MUCH POWER"
        end
      end,
      demo = demoPenalty(-1, 1),
      timeout = 15,
    },
    {
      text = "NOW SAVE ONE: DIVE AS HE STRIKES", hint = "UP OR DOWN AT THE KICK",
      setup = function(m) S.penalty(m, 2) end,
      update = function(m, st, ev)
        local p = find(ev, "penalty")
        if p then
          if p.outcome ~= "goal" then return "ok", (p.outcome == "save") and "PENALTY SAVED!" or "HE MISSED" end
          return "fail", "SCORED - READ HIS RUN-UP, TRY AGAIN"
        end
      end,
      demo = demoDive(1),
      timeout = 12,
    },
  },
}

for i, l in ipairs(L) do
  l.num = i
  l.short = l.title
  l.brief = l.steps[1].text
end

return L
