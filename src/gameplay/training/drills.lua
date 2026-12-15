-- Practice drills (Attacking / Defending / Set-Piece). Open-ended repetitions with success counting.
-- A drill: id, title, desc, levels (allowed opposition ids, first = default; nil = fixed set-piece),
--   setup(m, d, level)                      position real players (Scene)
--   update(m, d, ev, dt, inp) -> "success"|"fail", msg   one attempt finished (training.lua resets it)
-- Pure Lua (no love.*).
local S = require("src.gameplay.training.scene")
local E = require("src.gameplay.training.evaluator")

local W, H = S.W, S.H
local CY = H / 2
local ATK_LEVELS = { "active", "passive", "full", "gk", "none" }
local DEF_LEVELS = { "active", "passive", "full" }

local function find(ev, t, team)
  for _, e in ipairs(ev) do
    if e.type == t and (team == nil or e.team == team) then return e end
  end
end
local function isOut(m) return m.phase == "out_of_play" or m.phase == "setpiece" end
local function lost(ev) return find(ev, "won", 2) end

-- shared: follow a team-1 shot and score it as an attempt
local function shotResult(m, d, ev, dt, needGoal)
  local sh = find(ev, "shot", 1)
  if sh and not d.shot then d.shot = { t = 0, mode = sh.mode } end
  local o = E.trackShot(d, ev, m, dt)
  if o == "goal" then return "success", "GOAL!" end
  if o == "saved" then
    if needGoal then return "fail", "SAVED" end
    return "success", "ON TARGET - SAVED"
  end
  if o == "miss" then return "fail", "OFF TARGET" end
end

local function atk(m, d, level, spec, defenders, extra)
  local opps, gk2, diff = S.opposition(level, defenders, extra)
  spec.opps, spec.gk2, spec.difficulty = opps, gk2, diff
  S.setup(m, spec)
  d.shot, d.t, d.n = nil, 0, 0
end

local D = { attacking = {}, defending = {}, setpiece = {} }

---------------------------------------------------------------- ATTACKING
D.attacking[#D.attacking + 1] = {
  id = "a_combo", title = "PASS AND MOVE", levels = ATK_LEVELS,
  desc = "Three passes in a row against the press, then shoot.",
  setup = function(m, d, level)
    atk(m, d, level, { ctrl = { slot = 8, x = 560, y = CY }, ball = "ctrl",
      mates = { { slot = 10, x = 700, y = CY - 90 }, { slot = 11, x = 710, y = CY + 100 }, { slot = 6, x = 520, y = CY + 150 } } },
      { { slot = 6, x = 640, y = CY }, { slot = 8, x = 660, y = CY - 70 } }, { { slot = 7, x = 620, y = CY + 80 } })
  end,
  update = function(m, d, ev, dt)
    if find(ev, "received", 1) then d.n = d.n + 1 end
    if d.n >= 3 then
      local r = shotResult(m, d, ev, dt)
      if r then return r, (r == "success") and "COMBINATION + SHOT ON TARGET" or "GREAT MOVE, POOR FINISH" end
    end
    if lost(ev) then return "fail", "LOST IT - " .. d.n .. " PASSES" end
    if isOut(m) then return "fail", "OUT OF PLAY" end
  end,
}
D.attacking[#D.attacking + 1] = {
  id = "a_through", title = "THROUGH BALLS", levels = ATK_LEVELS,
  desc = "Release a runner in behind the back line.",
  setup = function(m, d, level)
    atk(m, d, level, { ctrl = { slot = 8, x = 600, y = CY + 20 }, ball = "ctrl",
      mates = { { slot = 10, x = 740, y = CY - 60 }, { slot = 9, x = 740, y = CY + 90 } } },
      { { slot = 4, x = 800, y = CY - 20 }, { slot = 5, x = 800, y = CY + 70 } }, { { slot = 8, x = 680, y = CY + 20 } })
  end,
  update = function(m, d, ev, dt)
    local r = find(ev, "received", 1)
    if r and r.kind == "through" then
      local line = 0
      for _, p in ipairs(m.players) do if p.team == 2 and p.role ~= "GK" and not p.trainingParked then line = math.max(line, p.x) end end
      if r.by.x > line then return "success", "IN BEHIND!" end
      return "fail", "RECEIVED IN FRONT OF THE LINE"
    end
    if r then return "fail", "USE A THROUGH BALL (X)" end
    if lost(ev) then return "fail", "INTERCEPTED" end
    if isOut(m) then return "fail", "OUT OF PLAY" end
  end,
}
D.attacking[#D.attacking + 1] = {
  id = "a_shoot", title = "SHOOTING FROM THE EDGE", levels = ATK_LEVELS,
  desc = "Get a shot on target from the edge of the box.",
  setup = function(m, d, level)
    atk(m, d, level, { ctrl = { slot = 10, x = W - 230, y = CY + (math.random() - 0.5) * 140 }, ball = "ctrl" },
      { { slot = 4, x = W - 140, y = CY - 30 } }, { { slot = 5, x = W - 300, y = CY + 20 } })
  end,
  update = function(m, d, ev, dt)
    local r = shotResult(m, d, ev, dt)
    if r then return r, (r == "success") and "ON TARGET" or "OFF TARGET" end
    if lost(ev) then return "fail", "BLOCKED / TACKLED" end
    if isOut(m) then return "fail", "OUT OF PLAY" end
  end,
}
D.attacking[#D.attacking + 1] = {
  id = "a_1v1", title = "1V1 DRIBBLING", levels = { "active", "passive", "full" },
  desc = "Take on the defender and reach the box with the ball.",
  setup = function(m, d, level)
    atk(m, d, level, { ctrl = { slot = 10, x = 640, y = CY + (math.random() - 0.5) * 120 }, ball = "ctrl" },
      { { slot = 4, x = 780, y = CY } }, { { slot = 5, x = 820, y = CY + 80 } })
    m.trainingProps = { { k = "zone", x = W - 148, y = CY - 132, w = 148, h = 264, tone = "green", label = "GET IN HERE" } }
  end,
  update = function(m, d, ev)
    local b = m.ball
    if b.owner and b.owner.team == 1 and b.owner.x >= W - 148 and math.abs(b.owner.y - CY) <= 132 then return "success", "INTO THE BOX" end
    if lost(ev) then return "fail", "TACKLED" end
    if isOut(m) then return "fail", "OUT OF PLAY" end
  end,
}
D.attacking[#D.attacking + 1] = {
  id = "a_finish", title = "FINISHING IN THE BOX", levels = ATK_LEVELS,
  desc = "A teammate slips you in. Score.",
  setup = function(m, d, level)
    atk(m, d, level, { ctrl = { slot = 9, x = W - 280, y = CY - 40 + (math.random() - 0.5) * 100 },
      mates = { { slot = 8, x = W - 420, y = CY + 60 } }, ball = { 1, 8 } },
      { { slot = 4, x = W - 210, y = CY + 20 } }, { { slot = 5, x = W - 200, y = CY - 80 } })
    m.ctrl = m:get(1, 9)
  end,
  update = function(m, d, ev, dt)
    d.t = d.t + dt
    if d.t >= 0.7 and not d.fed then
      d.fed = true
      m:throughPassTo(m:get(1, 8), m:get(1, 9), 0.55)
      m.ctrl = m:get(1, 9)
    end
    local r = shotResult(m, d, ev, dt, true)
    if r then return r, (r == "success") and "FINISHED" or "NOT IN" end
    if d.fed and not d.shot and (lost(ev) or isOut(m) or d.t > 7) then return "fail", "CHANCE GONE" end
  end,
}
D.attacking[#D.attacking + 1] = {
  id = "a_cross", title = "CROSSING", levels = ATK_LEVELS,
  desc = "Get wide and cross (D near the byline). A teammate attacks it.",
  setup = function(m, d, level)
    local top = math.random() < 0.5
    atk(m, d, level, { ctrl = { slot = 11, x = W - 300, y = top and 70 or H - 70 }, ball = "ctrl",
      mates = { { slot = 9, x = W - 150, y = CY - 20 }, { slot = 10, x = W - 210, y = CY + 40 } } },
      { { slot = 4, x = W - 140, y = CY + 10 } }, { { slot = 2, x = W - 240, y = top and 110 or H - 110 } })
  end,
  update = function(m, d, ev, dt)
    local rel = find(ev, "release", 1)
    if rel and rel.kind == "cross" then d.crossed, d.t = true, 0 end
    if d.crossed then
      d.t = d.t + dt
      local sh = find(ev, "shot", 1)
      if sh then return "success", (sh.mode == "header" or sh.mode == "bicycle") and "CROSS AND HEADER" or "CROSS AND SHOT" end
      if find(ev, "received", 1) then return "success", "CROSS FOUND A TEAMMATE" end
      if lost(ev) or isOut(m) or d.t > 3 then return "fail", "CROSS CLEARED" end
    elseif rel then
      return "fail", "THAT WAS NOT A CROSS - D FROM THE WING"
    end
    if lost(ev) then return "fail", "TACKLED" end
    if isOut(m) then return "fail", "OUT OF PLAY" end
  end,
}

---------------------------------------------------------------- DEFENDING
local function def(m, d, level, attackers, mates)
  local opps, _, diff = S.opposition(level == "full" and "full" or "active", attackers, {})
  S.setup(m, { ctrl = { slot = 4, x = 320, y = CY }, gk1 = true, mates = mates, opps = opps, ball = { 2, attackers[1].slot },
    difficulty = (level == "passive") and "easy" or diff })
  d.t, d.shot = 0, nil
end
D.defending[#D.defending + 1] = {
  id = "d_1v1", title = "1V1 DEFENDING", levels = DEF_LEVELS,
  desc = "Win the ball from a dribbler without fouling.",
  setup = function(m, d, level) def(m, d, level, { { slot = 10, x = 470, y = CY + (math.random() - 0.5) * 120 } }) end,
  update = function(m, d, ev, dt)
    d.t = d.t + dt
    if find(ev, "foul", 1) then return "fail", "FOUL" end
    if find(ev, "won", 1) then return "success", "BALL WON" end
    if find(ev, "shot", 2) then return "fail", "SHOT CONCEDED" end
    if isOut(m) then return "success", "FORCED IT OUT" end
    if d.t > 10 then return "success", "HELD HIM UP" end
  end,
}
D.defending[#D.defending + 1] = {
  id = "d_mark", title = "MARKING A RUNNER", levels = DEF_LEVELS,
  desc = "Stay with the runner; the midfielder will look for him.",
  setup = function(m, d, level)
    def(m, d, level, { { slot = 8, x = 560, y = CY - 60 }, { slot = 9, x = 430, y = CY + 70 } })
    m.ctrl.x, m.ctrl.y = 380, CY + 60
    d.runner = m:get(2, 9)
    m.trainingProps = { { k = "marker", follow = d.runner, r = 14, label = "MARK" } }
  end,
  update = function(m, d, ev, dt)
    d.t = d.t + dt
    if d.t >= 1.8 and not d.passed and m.ball.owner == m:get(2, 8) then
      d.passed = true
      m:throughPassTo(m:get(2, 8), d.runner, 0.55)
    end
    if find(ev, "won", 1) then return "success", "CUT OUT" end
    local r = find(ev, "received", 2)
    if r and r.by == d.runner then
      if S.dist(m.ctrl, d.runner) < 26 then return "success", "TIGHT MARKING - NO SPACE" end
      return "fail", "LOST YOUR RUNNER"
    end
    if find(ev, "shot", 2) then return "fail", "SHOT CONCEDED" end
    if isOut(m) or d.t > 8 then return "success", "RUNNER SHUT OUT" end
  end,
}
D.defending[#D.defending + 1] = {
  id = "d_intercept", title = "INTERCEPTIONS", levels = DEF_LEVELS,
  desc = "Three attackers keep the ball. Read a pass and cut it out.",
  setup = function(m, d, level)
    def(m, d, level, { { slot = 8, x = 520, y = CY - 90 }, { slot = 10, x = 400, y = CY + 80 }, { slot = 11, x = 560, y = CY + 110 } })
    m.ctrl.x, m.ctrl.y = 470, CY + 10
  end,
  update = function(m, d, ev, dt)
    d.t = d.t + dt
    local w = find(ev, "won", 1)
    if w then return "success", (w.how == "interception") and "INTERCEPTED" or "BALL WON" end
    if find(ev, "shot", 2) then return "fail", "THEY GOT A SHOT AWAY" end
    if d.t > 12 then return "fail", "THEY KEPT IT - STEP INTO THE LANES" end
  end,
}
D.defending[#D.defending + 1] = {
  id = "d_gk1v1", title = "KEEPER ONE-ON-ONE", levels = DEF_LEVELS,
  desc = "A striker is through. Hold X to rush the keeper out.",
  setup = function(m, d, level)
    def(m, d, level, { { slot = 10, x = 300, y = CY + (math.random() - 0.5) * 100 } })
    m.ctrl.x, m.ctrl.y = 520, CY + 150
  end,
  update = function(m, d, ev, dt)
    d.t = d.t + dt
    if find(ev, "goal", 2) then return "fail", "BEATEN" end
    if find(ev, "won", 1) or find(ev, "save", 1) then return "success", "KEEPER WINS IT" end
    local gl = find(ev, "goal_line")
    if gl and gl.side == -1 and not gl.inGoal then return "success", "FORCED A MISS" end
    if d.t > 10 then return "success", "DANGER OVER" end
  end,
}

---------------------------------------------------------------- SET PIECES (real set-piece flow)
local function fk(x, y)
  return function(m, d)
    S.resetFlow(m)
    S.unparkAll(m)
    m:startSetPiece("freekick", 1, x, y, "FREE KICK")
    d.shot = nil
  end
end
local function fkUpdate(m, d, ev, dt)
  if find(ev, "sp_kick") then d.shot = { t = 0 } end
  local o = E.trackShot(d, ev, m, dt)
  if o == "goal" then return "success", "FREE-KICK GOAL!" end
  if o == "saved" then return "fail", "ON TARGET - SAVED" end
  if o == "miss" then return "fail", "MISSED" end
end
local function corner(y)
  return function(m, d)
    S.resetFlow(m)
    S.unparkAll(m)
    m:startSetPiece("corner", 1, W - 10, y, "CORNER")
    d.shot, d.kicked = nil, false
  end
end
local function cornerUpdate(m, d, ev, dt)
  if find(ev, "sp_kick") then d.kicked, d.t = true, 0 end
  if not d.kicked then return end
  d.t = d.t + dt
  local sh = find(ev, "shot", 1)
  if sh and not d.shot then d.shot = { t = 0, mode = sh.mode } end
  local o = E.trackShot(d, ev, m, dt)
  if o == "goal" then return "success", "CORNER CONVERTED!" end
  if o then return "fail", (o == "saved") and "CHANCE - SAVED" or "CHANCE - MISSED" end
  if not d.shot and (find(ev, "won", 2) or isOut(m) or d.t > 4) then return "fail", "CLEARED" end
end

D.setpiece = {
  { id = "s_fk_c", title = "FREE KICK - CENTRAL", desc = "Central, 25 yards. Score.", setup = fk(W - 235, CY - 10), update = fkUpdate },
  { id = "s_fk_l", title = "FREE KICK - LEFT", desc = "Left of goal. Curl it.", setup = fk(W - 250, CY - 95), update = fkUpdate },
  { id = "s_fk_r", title = "FREE KICK - RIGHT", desc = "Right of goal. Curl it.", setup = fk(W - 250, CY + 95), update = fkUpdate },
  { id = "s_corner_l", title = "CORNER - LEFT", desc = "Deliver and score from the corner.", setup = corner(14), update = cornerUpdate },
  { id = "s_corner_r", title = "CORNER - RIGHT", desc = "Deliver and score from the corner.", setup = corner(H - 14), update = cornerUpdate },
  { id = "s_pen", title = "PENALTY - TAKE", desc = "Real penalty flow vs the keeper.",
    setup = function(m) S.penalty(m, 1) end,
    update = function(m, d, ev)
      local p = find(ev, "penalty")
      if p then return (p.outcome == "goal") and "success" or "fail", (p.outcome == "goal") and "SCORED" or ((p.outcome == "save") and "SAVED" or "MISSED") end
    end },
  { id = "s_pen_save", title = "PENALTY - SAVE", desc = "Dive with up/down as he strikes.",
    setup = function(m) S.penalty(m, 2) end,
    update = function(m, d, ev)
      local p = find(ev, "penalty")
      if p then return (p.outcome ~= "goal") and "success" or "fail", (p.outcome == "save") and "SAVED!" or ((p.outcome == "miss") and "HE MISSED" or "SCORED") end
    end },
  { id = "s_goalkick", title = "GOAL KICK", desc = "Aim and find a teammate from a goal kick.",
    setup = function(m, d)
      S.resetFlow(m)
      S.unparkAll(m)
      m:startSetPiece("goalkick", 1, 40, CY, "GOAL KICK")
      d.t = 0
    end,
    update = function(m, d, ev, dt)
      if m.phase ~= "setpiece" then d.t = d.t + dt end
      if find(ev, "received", 1) then return "success", "FOUND A TEAMMATE" end
      if find(ev, "won", 2) then return "fail", "GIVEN AWAY" end
      if d.t > 0.5 and isOut(m) then return "fail", "OUT OF PLAY" end
      if d.t > 6 then return "fail", "NOBODY GOT IT" end
    end },
}

D.SECTIONS = {
  attacking = { title = "ATTACKING PRACTICE", list = D.attacking },
  defending = { title = "DEFENDING PRACTICE", list = D.defending },
  setpiece  = { title = "SET-PIECE PRACTICE", list = D.setpiece },
}

function D.byId(id)
  for _, sec in pairs(D.SECTIONS) do
    for _, d in ipairs(sec.list) do if d.id == id then return d end end
  end
end

return D
