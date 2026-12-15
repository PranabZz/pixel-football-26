-- Skill moves: direction zones, validation, real possession + smooth ball, attributes, defender reactions.
return function(check)
  local Match = require("src.gameplay.match.match")
  local Teams = require("src.data.nations").all()
  local Sk = require("src.gameplay.players.skills.skill_moves")

  -- 1. Eight zones relative to the carrier's facing (facing right: screen-up is his LEFT)
  local cases = {
    { 1, 0, "step_over", 0 }, { 1, -1, "body_feint", 1 }, { 0, -1, "ball_roll", 1 }, { -1, -1, "quick_turn", 1 },
    { -1, 0, "drag_back", 0 }, { -1, 1, "quick_turn", -1 }, { 0, 1, "ball_roll", -1 }, { 1, 1, "body_feint", -1 },
    { 0, 0, "knock_on", 0 }, { 0.2, 0.1, "knock_on", 0 },
  }
  local zonesOk, bad = true, ""
  for _, c in ipairs(cases) do
    local r = Sk.resolve(c[1], c[2], 1, 0)
    if r.id ~= c[3] or r.side ~= c[4] then zonesOk, bad = false, bad .. c[1] .. "," .. c[2] .. "->" .. r.id .. " " end
  end
  local mirrored = Sk.resolve(-1, 0, -1, 0).id == "step_over" and Sk.resolve(0, 1, -1, 0).id == "ball_roll"
  check("skills/zones: 8 directions relative to facing + neutral = knock-on", zonesOk and mirrored, bad)

  -- Isolated pitch: carrier in the middle, everyone else frozen far away (or one defender in front)
  local function setup(attrs, defender)
    local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 600 })
    m.phase, m.devFreezeAI = "play", true
    for _, q in ipairs(m.players) do q.x, q.y = (q.team == 1) and 120 or 1000, 40 + q.slot * 50 end
    local p = m:get(1, 10)
    p.x, p.y, p.dirx, p.diry, p.vx, p.vy = 560, 330, 1, 0, 0, 0
    for k, v in pairs(attrs or {}) do p.attrs[k] = v end
    m.ctrl, m.ball.owner, m.ball.x, m.ball.y, m.ball.z = p, p, p.x + 8, p.y, 0
    p.gain = 0.5
    local d
    if defender then
      d = m:get(2, 4)
      d.x, d.y, d.dirx, d.diry = p.x + 30, p.y, -1, 0
      for k, v in pairs(defender) do d.attrs[k] = v end
    end
    return m, p, d
  end
  -- Runs the PRIMARY move for a direction (in play the choice is random; tests need a fixed move)
  local function perform(m, p, dir, frames)
    local maxJump, prevX, prevY = 0, m.ball.x, m.ball.y
    local r = Sk.resolve(dir[1], dir[2], p.dirx, p.diry)
    Sk.start(m, p, r.id, r.side, "test", r.zone)
    for _ = 1, frames or 50 do
      m:update(1 / 60, {})
      maxJump = math.max(maxJump, math.sqrt((m.ball.x - prevX) ^ 2 + (m.ball.y - prevY) ^ 2))
      prevX, prevY = m.ball.x, m.ball.y
    end
    return maxJump
  end

  -- 2. Validation: no possession / set piece / charging = rejected with a reason
  local m, p = setup()
  m.ball.owner = nil
  local okA, whyA = Sk.start(m, p, "step_over", 0, "test")
  m, p = setup(); m.phase = "setpiece"
  local okB = Sk.start(m, p, "step_over", 0, "test")
  m, p = setup(); p.passCharge = 0.4
  local okC, whyC = Sk.start(m, p, "drag_back", 0, "test")
  m, p = setup()
  local okD = Sk.start(m, p, "drag_back", 0, "test")
  check("skills/validation: needs possession, open play, no charging kick",
    not okA and whyA == "no possession" and not okB and not okC and whyC == "charging a kick" and okD)

  -- 3. Every move with a clean touch: possession kept (knock-on: ball pushed ahead), ball never jumps
  local great = { dribbling = 99, ballControl = 99, firstTouch = 99, balance = 99, acceleration = 99 }
  local dirs = { step_over = { 1, 0 }, body_feint = { 1, -1 }, ball_roll = { 0, 1 }, drag_back = { -1, 0 },
    quick_turn = { -1, 1 }, knock_on = { 0, 0 } }
  local allOk, info = true, ""
  for id, dir in pairs(dirs) do
    math.randomseed(7)
    m, p = setup(great)
    local x0, y0 = p.x, p.y
    local jump = perform(m, p, dir, 40)
    local started = m.skillLog and m.skillLog[1] and m.skillLog[1].id == id
    local kept
    if id == "knock_on" then kept = m.ball.x > p.x - 4 or m.ball.owner == p else kept = m.ball.owner == p end
    local moved = { drag_back = p.dirx < -0.5, ball_roll = math.abs(p.y - y0) > 12, quick_turn = p.dirx < 0.2,
      step_over = math.abs(p.diry) > 0.2, body_feint = math.abs(p.diry) > 0.2, knock_on = p.x - x0 > 30 }
    local ok = started and kept and jump < 9 and moved[id]
    if not ok then
      allOk = false
      info = info .. ("%s(start=%s kept=%s jump=%.1f moved=%s) "):format(id, tostring(started), tostring(kept), jump, tostring(moved[id]))
    end
  end
  check("skills/moves: all 6 run through real ball physics, keep the ball, change direction, no teleport", allOk, info)

  -- 4. Attributes: skilled players fail less, but a poor player still succeeds most of the time
  local function successRate(attrs, n)
    local okN = 0
    for i = 1, n do
      math.randomseed(i * 13)
      local mm, pp = setup(attrs)
      perform(mm, pp, { 1, 0 }, 40)
      if mm.ball.owner == pp then okN = okN + 1 end
    end
    return okN / n
  end
  local poor = successRate({ dribbling = 35, ballControl = 35, firstTouch = 35, balance = 35, acceleration = 35 }, 60)
  local elite = successRate(great, 60)
  check("skills/attributes: elite keeps the ball more often than a poor dribbler; poor still > 50%",
    elite > poor + 0.1 and poor > 0.5, ("poor=%.2f elite=%.2f"):format(poor, elite))

  -- 5. Defenders: a clean move wrong-foots a defender in front; good readers are fooled less
  local function fooledRate(read, n)
    local f = 0
    for i = 1, n do
      math.randomseed(i * 29)
      local mm, pp, d = setup(great, { interceptions = read, defPositioning = read, decisions = read, balance = read })
      perform(mm, pp, { 1, 0 }, 20)
      if (d.beatenT or 0) > 0 or (mm.skillLog and #mm.skillLog > 0 and (function()
        for _, e in ipairs(mm.skillLog) do if e.kind == "beat" then return true end end end)()) then f = f + 1 end
    end
    return f / n
  end
  local fooledPoor, fooledGood = fooledRate(30, 60), fooledRate(95, 60)
  local mm, _, d = setup(great, {})
  d.beatenT = 0.5
  local Attr = require("src.gameplay.players.attributes.attributes")
  check("skills/defenders: wrong-footed by clean moves, good readers less often; beaten defender can't steal",
    fooledPoor > fooledGood + 0.15 and fooledGood > 0 and Sk.stealMul(mm:get(1, 10), d) == 0
      and Sk.fooledChance(Attr.skillMove(mm:get(1, 10)), 0.95) < Sk.fooledChance(Attr.skillMove(mm:get(1, 10)), 0.3),
    ("poorReader=%.2f goodReader=%.2f"):format(fooledPoor, fooledGood))

  -- 6. Input detection (shared by all devices)
  local SI = require("src.input.skill_input")
  local dbl = SI.tap("t1", 10.0) == false and SI.tap("t1", 10.2) == true and SI.tap("t1", 10.4) == false
  local slowTaps = SI.tap("t2", 20.0) == false and SI.tap("t2", 20.6) == false
  local bounce = SI.tap("t3", 30.0) == false and SI.tap("t3", 30.01) == false
  local st, fast = {}, nil
  SI.flick(st, 0, 0, 1.00); SI.flick(st, 0.5, 0, 1.03)
  fast = { SI.flick(st, 0.95, 0, 1.06) }
  local held = SI.flick(st, 0.95, 0, 1.30)                     -- still pushed: no repeat
  SI.flick(st, 0.1, 0, 1.40)                                    -- back to centre re-arms
  local again = SI.flick(st, 0, -0.9, 1.45)
  local st2 = {}
  SI.flick(st2, 0, 0, 2.0); SI.flick(st2, 0.4, 0, 2.1); SI.flick(st2, 0.6, 0, 2.3)
  local slow = SI.flick(st2, 0.9, 0, 2.5)                       -- slow push = camera-style hold, not a flick
  local dx0 = SI.direction(0.2, 0)
  local dx1, dy1 = SI.direction(0, -0.8)
  check("skills/input: double-tap window, no triple/bounce, flick needs speed + re-arm, direction threshold",
    dbl and slowTaps and bounce and fast[1] == 1 and held == nil and again == 0 and slow == nil and dx0 == 0
      and dx1 == 0 and dy1 == -1)

  -- 7. Touch: double-tap SPRINT + joystick = skill; single tap = plain sprint, no skill
  local Touch = require("src.input.mobile.touch")
  Touch.enabled = true; Touch.resetDevLayout(); Touch.reset()
  local sw, sh, safe = 2400, 1080, { x = 0, y = 0, w = 2400, h = 1080 }
  local stick, btns = Touch.layout(sw, sh, safe)
  local spr
  for _, b in ipairs(btns) do if b.id == "sprint" then spr = b end end
  local clock, realNow = 50, Touch.now
  Touch.now = function() return clock end
  Touch.touchpressed("j", stick.x, stick.y, sw, sh, safe)
  Touch.touchmoved("j", stick.x - stick.r, stick.y, sw, sh, safe)  -- joystick hard left
  Touch.touchpressed("b", spr.x, spr.y, sw, sh, safe)
  local single = Touch.consumeInput({}, nil)
  Touch.touchreleased("b"); Touch.consumeInput({}, nil)
  clock = 50.2
  Touch.touchpressed("b", spr.x, spr.y, sw, sh, safe)
  local double = Touch.consumeInput({}, nil)
  Touch.touchreleased("b"); Touch.touchreleased("j"); Touch.reset()
  Touch.now, Touch.enabled = realNow, false
  check("skills/touch: sprint double-tap + stick sends the skill direction; single tap stays sprint",
    single.sprint and not single.skillDir and double.skillDir and double.skillDir[1] < -0.9 and double.skillDevice == "touch")

  -- 8. One execution path: the touch direction (screen-left) for a carrier facing right is BACK -> drag back.
  local m8, p8 = setup(great)
  m8:update(1 / 60, { skillDir = double.skillDir, skillDevice = "touch" })
  local Insp = require("src.developer.inspectors.skill_inspector")
  local lines = Insp.lines(m8, SI)
  check("skills/unified: touch direction drives the same executor; inspector shows move + accepted",
    p8.skill and (p8.skill.id == "drag_back" or p8.skill.id == "quick_turn") and lines[2]:find("ACCEPTED"), lines[2])

  -- 9. Arcade variety: same input gives different moves, direction sets the odds, situation filters
  local function sample(attrs, dir, n, defenderAhead)
    local counts, repeats, last = {}, 0, nil
    local mm, pp = setup(attrs, defenderAhead and {} or nil)
    for i = 1, n do
      math.randomseed(i * 7)
      local r = Sk.choose(mm, pp, dir[1], dir[2])
      counts[r.id] = (counts[r.id] or 0) + 1
      if r.id == last then repeats = repeats + 1 end
      last, pp.lastSkill = r.id, r.id
    end
    return counts, repeats / n
  end
  local fwd, rep = sample(great, { 1, 0 }, 300)
  local kinds, top = 0, 0
  for _, c in pairs(fwd) do kinds = kinds + 1; top = math.max(top, c) end
  local back = sample(great, { -1, 0 }, 200)
  local side = sample(great, { 0, 1 }, 200)
  local poorC = sample({ dribbling = 30, ballControl = 30, firstTouch = 30, balance = 30, acceleration = 30 }, { 1, 1 }, 200)
  local blocked = sample(great, { 1, 0 }, 200, true)
  local okVariety = kinds >= 4 and top / 300 < 0.6 and rep < 0.3
    and (back.drag_back or 0) + (back.quick_turn or 0) == 200
    and (side.ball_roll or 0) > (side.step_over or 0)
    and not poorC.body_feint and not poorC.quick_turn and (poorC.step_over or 0) > 0
    and not blocked.knock_on
  local fs = {}
  for k, v in pairs(fwd) do fs[#fs + 1] = k .. "=" .. v end
  table.sort(fs)
  check("skills/variety: random weighted by direction, no streaks, advanced moves need skill, no knock-on into a defender",
    okVariety, table.concat(fs, " ") .. (" repeat=%.2f"):format(rep))
end
