-- Skill Games: repeatable scored challenges. Scores come only from real match events (evaluator.lua).
-- A game: id, title, desc, rules, medals = { bronze, silver, gold }, time (seconds) or rounds,
--   start(m, g)                     first set-up; g.score/g.att/g.hit/g.round are initialised by training.lua
--   update(m, g, ev, dt, inp) -> "end" when finished (time-limited games end automatically)
-- g.toast(text, good) shows feedback. Pure Lua (no love.*).
local S = require("src.gameplay.training.scene")
local E = require("src.gameplay.training.evaluator")

local W, H = S.W, S.H
local CY = H / 2
local Match_GOAL_H_HALF = require("src.gameplay.match.match").GOAL_H / 2

local function find(ev, t, team)
  for _, e in ipairs(ev) do
    if e.type == t and (team == nil or e.team == team) then return e end
  end
end
local function isOut(m) return m.phase == "out_of_play" or m.phase == "setpiece" end

local G = {}

---------------------------------------------------------------- 1. PASSING
-- Diamond of four players around two passive defenders. Pass through the lit gate: 100 + speed bonus.
-- Any other completed pass 20. Interception -50 (restart). 60 seconds.
local DIAMOND = { { W / 2 - 170, CY }, { W / 2, CY - 140 }, { W / 2 + 170, CY }, { W / 2, CY + 140 } }
local SLOTS = { 8, 10, 11, 6 }
local function passingSetup(m, g, from)
  from = from or 1
  local mates = {}
  for i = 1, 4 do
    if i ~= from then mates[#mates + 1] = { slot = SLOTS[i], x = DIAMOND[i][1], y = DIAMOND[i][2] } end
  end
  S.setup(m, { ctrl = { slot = SLOTS[from], x = DIAMOND[from][1], y = DIAMOND[from][2] }, ball = "ctrl", mates = mates,
    difficulty = "training_passive", opps = { { slot = 8, x = W / 2 - 25, y = CY - 15, anchor = true }, { slot = 7, x = W / 2 + 25, y = CY + 20, anchor = true } } })
  g.gates = {}
  local props = { { k = "zone", x = W / 2 - 60, y = CY - 50, w = 120, h = 100, tone = "red", label = "INTERCEPTION ZONE" } }
  for i = 1, 4 do
    local a, b = DIAMOND[i], DIAMOND[i % 4 + 1]
    local mx, my = (a[1] + b[1]) / 2, (a[2] + b[2]) / 2
    local dx, dy = b[1] - a[1], b[2] - a[2]
    local l = math.sqrt(dx * dx + dy * dy)
    local nx, ny = -dy / l * 24, dx / l * 24
    local gate = { k = "gate", x1 = mx - nx, y1 = my - ny, x2 = mx + nx, y2 = my + ny }
    g.gates[i] = gate
    props[#props + 1] = gate
  end
  m.trainingProps = props
  g.active = g.active or 1
  for i, gt in ipairs(g.gates) do gt.active = (i == g.active) end
  g.bx, g.by, g.viaGate = m.ball.x, m.ball.y, false
end

G[#G + 1] = {
  id = "passing", title = "PASSING CHALLENGE", time = 60, medals = { 500, 900, 1300 },
  desc = "Pass through the lit gates as fast as you can.",
  rules = { "LIT GATE PASS: 100 + SPEED BONUS", "OTHER COMPLETED PASS: 20", "INTERCEPTED: -50", "60 SECONDS" },
  start = function(m, g) g.last = 0; passingSetup(m, g, 1) end,
  update = function(m, g, ev, dt)
    local b = m.ball
    local gate = g.gates[g.active]
    if not b.owner and S.crosses(g.bx, g.by, b.x, b.y, gate.x1, gate.y1, gate.x2, gate.y2) then g.viaGate = true end
    g.bx, g.by = b.x, b.y
    if find(ev, "release", 1) then g.att = g.att + 1; g.viaGate = false end
    local r = find(ev, "received", 1)
    if r then
      g.hit = g.hit + 1
      if g.viaGate then
        local bonus = math.max(0, math.floor(50 - (g.time - g.last) * 10))
        g.score = g.score + 100 + bonus
        g.toast("GATE +" .. (100 + bonus), true)
        gate.active = false
        g.active = (g.active % 4) + 1 + ((math.random() < 0.5) and 1 or 0)
        if g.active > 4 then g.active = g.active - 4 end
        for i, gt in ipairs(g.gates) do gt.active = (i == g.active) end
      else
        g.score = g.score + 20
        g.toast("PASS +20", true)
      end
      g.last, g.viaGate = g.time, false
    end
    if find(ev, "won", 2) or isOut(m) then
      g.score = math.max(0, g.score - 50)
      g.toast(isOut(m) and "OUT OF PLAY -50" or "INTERCEPTED -50", false)
      passingSetup(m, g, 1)
      return "reset"
    end
  end,
}

---------------------------------------------------------------- 2. SHOOTING
-- 10 shots against a real keeper from five spots (close, wide, long). Placement comes from the game's
-- real shot aim (facing goal = away from the keeper), so the bonus panels reward good shooting positions.
-- Goal 100, + corner panel 50, + high (top half of the goal) 25. Saved 20. 10 seconds per shot.
local SPOTS = { { W - 140, CY }, { W - 190, CY - 80 }, { W - 190, CY + 80 }, { W - 250, CY + 10 }, { W - 165, CY + 40 } }
local function shootingRound(m, g)
  local sp = SPOTS[(g.round - 1) % #SPOTS + 1]
  S.setup(m, { ctrl = { slot = 10, x = sp[1], y = sp[2] }, ball = "ctrl", gk2 = true })
  m.trainingProps = {
    { k = "goal_target", y = CY - 36, z = 12, r = 12, zr = 16 },
    { k = "goal_target", y = CY + 36, z = 12, r = 12, zr = 16 },
  }
  g.shot, g.wait, g.rt = nil, nil, 0
end
G[#G + 1] = {
  id = "shooting", title = "SHOOTING CHALLENGE", rounds = 10, medals = { 650, 1000, 1300 },
  desc = "Ten shots at a real keeper from five spots. Placement and height earn bonuses.",
  rules = { "GOAL: 100", "CORNER PANEL: +50   HIGH: +25", "SAVED: 20", "10 SHOTS, 10 SECONDS EACH" },
  start = function(m, g) shootingRound(m, g) end,
  update = function(m, g, ev, dt)
    if g.wait then
      g.wait = g.wait - dt
      if g.wait <= 0 then
        if g.round >= 10 then return "end" end
        g.round = g.round + 1
        shootingRound(m, g)
        return "reset"
      end
      return
    end
    g.rt = g.rt + dt
    if find(ev, "shot", 1) and not g.shot then g.shot = { t = 0 }; g.att = g.att + 1 end
    local o = E.trackShot(g, ev, m, dt)
    if o == "goal" then
      local y, z = g.shot.y or m.ball.y, g.shot.z or m.ball.z or 0
      local pts, tag = 100, "GOAL"
      local corner = math.abs(y - CY) >= 24
      if corner then
        pts, tag = pts + 50, "CORNER"
        for _, pn in ipairs(m.trainingProps) do if (pn.y - CY) * (y - CY) > 0 then pn.hit = true end end
      end
      if z >= Match_GOAL_H_HALF then pts, tag = pts + 25, tag .. " + HIGH" end
      g.score, g.hit = g.score + pts, g.hit + 1
      g.toast(tag .. " +" .. pts, true)
      g.wait = 1.2
    elseif o == "saved" then
      g.score = g.score + 20
      g.toast("SAVED +20", false)
      g.wait = 1.1
    elseif o == "miss" then
      g.toast("MISSED", false)
      g.wait = 1.0
    elseif not g.shot and (isOut(m) or find(ev, "won", 2) or g.rt > 10) then
      g.att = g.att + 1
      g.toast(g.rt > 10 and "TOO SLOW" or "LOST IT", false)
      g.wait = 0.9
    end
  end,
}

---------------------------------------------------------------- 3. DRIBBLING
-- Slalom: 6 gates (cones + mannequins) then beat a defender to the finish zone. 45 seconds.
-- Gate 100, finish 300 + 15 per second left, mannequin contact -30, lost ball -100 (back to last gate).
local function dribbleGates()
  local gates = {}
  local ys = { CY - 50, CY + 50, CY - 50, CY + 50, CY - 50, CY + 50 }
  for i = 1, 6 do
    local x = 420 + i * 80
    gates[i] = { k = "gate", x1 = x, y1 = ys[i] - 26, x2 = x, y2 = ys[i] + 26, num = i }
  end
  return gates
end
local function dribbleSetup(m, g)
  local start = (g.n > 0) and g.gates[g.n] or nil
  local sx, sy = start and start.x1 + 20 or 420, start and (start.y1 + start.y2) / 2 or CY
  S.setup(m, { ctrl = { slot = 10, x = sx, y = sy }, ball = "ctrl", difficulty = "normal",
    opps = { { slot = 4, x = 1000, y = CY } }, gk2 = false })
  local props = {}
  for _, gt in ipairs(g.gates) do props[#props + 1] = gt end
  for _, mk in ipairs(g.mannequins) do props[#props + 1] = mk end
  props[#props + 1] = g.finish
  m.trainingProps = props
  for i, gt in ipairs(g.gates) do gt.active = (i == g.n + 1) end
  g.bx, g.by = m.ball.x, m.ball.y
end
G[#G + 1] = {
  id = "dribbling", title = "DRIBBLING CHALLENGE", time = 45, medals = { 700, 1100, 1400 },
  desc = "Weave through six gates, avoid the mannequins, then beat the defender.",
  rules = { "EACH GATE IN ORDER: 100", "FINISH: 300 + 15 PER SECOND LEFT", "TOUCH A MANNEQUIN: -30", "LOSE THE BALL: -100" },
  start = function(m, g)
    g.gates, g.n = dribbleGates(), 0
    g.mannequins = {}
    for i = 1, 5 do
      local a, b = g.gates[i], g.gates[i + 1]
      g.mannequins[i] = { k = "mannequin", x = (a.x1 + b.x1) / 2, y = (i % 2 == 1) and CY + 5 or CY - 5 }
    end
    g.finish = { k = "zone", x = W - 150, y = CY - 70, w = 60, h = 140, tone = "green", label = "FINISH" }
    dribbleSetup(m, g)
  end,
  update = function(m, g, ev, dt)
    local b, c = m.ball, m.ctrl
    local gate = g.gates[g.n + 1]
    if gate and b.owner == c and S.crosses(g.bx, g.by, b.x, b.y, gate.x1, gate.y1, gate.x2, gate.y2) then
      gate.done, gate.active = true, false
      g.n, g.hit, g.att = g.n + 1, g.hit + 1, g.att + 1
      g.score = g.score + 100
      g.toast("GATE " .. g.n .. " +100", true)
      if g.gates[g.n + 1] then g.gates[g.n + 1].active = true end
    end
    g.bx, g.by = b.x, b.y
    for _, mk in ipairs(g.mannequins) do
      mk.cool = math.max(0, (mk.cool or 0) - dt)
      if mk.cool == 0 and (b.x - mk.x) ^ 2 + (b.y - mk.y) ^ 2 < 100 then
        mk.cool, mk.hitT = 1.0, 0.4
        g.score = math.max(0, g.score - 30)
        g.toast("MANNEQUIN -30", false)
      end
    end
    local f = g.finish
    if g.n >= 6 and b.owner == c and b.x >= f.x and b.x <= f.x + f.w and b.y >= f.y and b.y <= f.y + f.h then
      local left = math.max(0, math.floor(g.limit - g.time))
      g.score = g.score + 300 + left * 15
      g.toast("FINISHED +" .. (300 + left * 15), true)
      return "end"
    end
    if find(ev, "won", 2) or isOut(m) then
      g.score = math.max(0, g.score - 100)
      g.toast("BALL LOST -100", false)
      dribbleSetup(m, g)
      return "reset"
    end
  end,
}

---------------------------------------------------------------- 4. DEFENDING
-- 5 rounds: an attacker (plus a runner) comes at you. Clean tackle 250, interception 250,
-- no shot for 8s 120, shot conceded 0, goal -100, foul -100.
local function defRound(m, g)
  local side = (g.round % 2 == 0) and -1 or 1
  S.setup(m, { ctrl = { slot = 4, x = 300, y = CY }, gk1 = true, difficulty = "normal",
    mates = {}, opps = { { slot = 10, x = 470, y = CY + side * 40 }, { slot = 9, x = 480, y = CY - side * 110 } }, ball = { 2, 10 } })
  g.rt, g.wait, g.close = 0, nil, false
  m.trainingProps = { { k = "zone", x = 0, y = CY - 132, w = 148, h = 264, tone = "blue", label = "PROTECT THE BOX" } }
end
G[#G + 1] = {
  id = "defending", title = "DEFENDING CHALLENGE", rounds = 5, medals = { 450, 800, 1050 },
  desc = "Five attacks. Win the ball cleanly or stop the shot.",
  rules = { "TACKLE OR INTERCEPTION: 250", "NO SHOT FOR 8 SECONDS: 120", "GOAL CONCEDED: -100", "FOUL: -100" },
  start = function(m, g) defRound(m, g) end,
  update = function(m, g, ev, dt)
    if g.wait then
      g.wait = g.wait - dt
      if g.wait <= 0 then
        if g.round >= 5 then return "end" end
        g.round = g.round + 1
        defRound(m, g)
        return "reset"
      end
      return
    end
    g.rt = g.rt + dt
    local function done(pts, msg, good)
      g.score = math.max(0, g.score + pts)
      g.att = g.att + 1
      if good then g.hit = g.hit + 1 end
      g.toast(msg, good)
      g.wait = 1.1
    end
    if find(ev, "foul", 1) then return done(-100, "FOUL -100", false) end
    -- points only for the defender's own work: a keeper save is not a tackle, a hold-up needs real pressure
    local o = m.ball.owner
    local c = m.ctrl
    if c and o and o.team == 2 and S.dist(c, o) < 40 and math.abs(c.vx or 0) + math.abs(c.vy or 0) > 20 then g.close = true end
    local w = find(ev, "won", 1)
    if w and (w.how == "keeper" or w.how == "save") then w = nil end
    if w then return done(250, (w.how == "interception") and "INTERCEPTED +250" or "BALL WON +250", true) end
    if find(ev, "goal", 2) then return done(-100, "GOAL CONCEDED -100", false) end
    if find(ev, "shot", 2) then g.shotT = 0 end
    if g.shotT then
      g.shotT = g.shotT + dt
      if g.shotT > 2.5 or isOut(m) then g.shotT = nil; return done(0, "SHOT CONCEDED", false) end
      return
    end
    if g.rt >= 8 then
      if g.close then return done(120, "HELD HIM UP +120", true) end
      return done(0, "TOO PASSIVE - PRESS HIM", false)
    end
    if isOut(m) then return done(g.close and 60 or 0, g.close and "FORCED OUT +60" or "OUT", g.close) end
  end,
}

---------------------------------------------------------------- 5. FINISHING
-- 8 deliveries from real teammates: through balls from three angles, crosses and lofted passes.
-- Goal 150 (+50 header/volley/first-time), on target 30, miss 0.
local FIN = {
  { kind = "through", feeder = { 600, CY + 40 }, striker = { 760, CY - 50 } },
  { kind = "through", feeder = { 640, CY - 120 }, striker = { 780, CY + 60 } },
  { kind = "cross", feeder = { W - 230, 70 }, striker = { W - 125, CY - 10 } },
  { kind = "through", feeder = { 620, CY }, striker = { 790, CY - 120 } },
  { kind = "lob", feeder = { W - 330, CY + 80 }, striker = { W - 150, CY + 10 } },
  { kind = "cross", feeder = { W - 230, H - 70 }, striker = { W - 120, CY + 20 } },
  { kind = "through", feeder = { 640, CY + 130 }, striker = { 790, CY + 20 } },
  { kind = "cross", feeder = { W - 240, 70 }, striker = { W - 140, CY + 30 } },
}
local function finRound(m, g)
  local r = FIN[g.round]
  S.setup(m, { ctrl = { slot = 9, x = r.striker[1], y = r.striker[2] }, mates = { { slot = 8, x = r.feeder[1], y = r.feeder[2] } },
    ball = { 1, 8 }, gk2 = true, difficulty = (g.level == "full") and "pro" or "normal",
    opps = (g.level ~= "gk") and { { slot = 4, x = r.striker[1] + 50, y = r.striker[2] + 30 } } or nil })
  m.ctrl = m:get(1, 9)
  g.rt, g.fed, g.shot, g.wait = 0, false, nil, nil
end
G[#G + 1] = {
  id = "finishing", title = "FINISHING CHALLENGE", rounds = 8, medals = { 500, 850, 1150 },
  desc = "Eight deliveries: through balls, crosses and lofted passes. Finish them.",
  rules = { "GOAL: 150", "HEADER / VOLLEY / BICYCLE GOAL: +50", "ON TARGET: 30", "8 CHANCES, DIFFERENT ANGLES" },
  start = function(m, g) finRound(m, g) end,
  update = function(m, g, ev, dt)
    if g.wait then
      g.wait = g.wait - dt
      if g.wait <= 0 then
        if g.round >= #FIN then return "end" end
        g.round = g.round + 1
        finRound(m, g)
        return "reset"
      end
      return
    end
    g.rt = g.rt + dt
    local r = FIN[g.round]
    local feeder, striker = m:get(1, 8), m:get(1, 9)
    if g.rt >= 0.7 and not g.fed then
      g.fed = true
      -- crosses use the lofted pass: it reaches the striker at header height (crossBall "lofted" lands short)
      if r.kind == "through" then m:throughPassTo(feeder, striker, 0.6)
      else m:lobPassTo(feeder, striker) end
      m.ctrl = striker
    end
    local sh = find(ev, "shot", 1)
    if sh and not g.shot then g.shot = { t = 0, mode = sh.mode }; g.att = g.att + 1 end
    local o = E.trackShot(g, ev, m, dt)
    if o then
      local aerial = g.shot.mode == "header" or g.shot.mode == "bicycle" or g.shot.mode == "volley"
      if o == "goal" then
        local pts = 150 + (aerial and 50 or 0)
        g.score, g.hit = g.score + pts, g.hit + 1
        g.toast((aerial and (g.shot.mode:upper() .. " GOAL +") or "GOAL +") .. pts, true)
      elseif o == "saved" then
        g.score = g.score + 30
        g.toast("SAVED +30", false)
      else
        g.toast("MISSED", false)
      end
      g.wait = 1.1
      return
    end
    if not g.shot and g.fed and (g.rt > 6 or isOut(m) or find(ev, "won", 2)) then
      g.att = g.att + 1
      g.toast("CHANCE GONE", false)
      g.wait = 0.9
    end
  end,
}

function G.medal(game, score)
  local md = game.medals
  if score >= md[3] then return "gold" elseif score >= md[2] then return "silver" elseif score >= md[1] then return "bronze" end
  return nil
end

function G.byId(id)
  for _, g in ipairs(G) do if g.id == id then return g end end
end

return G
