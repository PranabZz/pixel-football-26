-- DEV LAB (dev.lua): isolated visual & physics inspector for PIXEL CUP 8.
-- Launch directly with:  love . --dev
-- Or toggle from in-game at any time with F10 (or F1 -> F10).
-- Tabs:  [1] PLAYERS   [2] STADIUM   [3] BALL   [4] DRILLS   [5] HUD/MGMT   [6] TRAINING
local E       = require("engine")
local Teams   = require("src.data.nations").all() -- national teams
local Match   = require("src.gameplay.match.match")
local Stadium = require("src.presentation.stadium.stadium")
local Render  = require("src.presentation.rendering.render")
local Hud     = require("src.ui.hud")
local FKTester = require("src.developer.labs.fk_tester")
local Touch   = require("src.input.mobile.touch")

local Dev = {}
local TABS = { "PLAYERS", "STADIUM", "BALL", "DRILLS", "HUD/MGMT", "TRAINING", "FK TESTER" }
local TRAIN_MODES = {
  { id = "alone",   name = "PLAY ALONE (11v0)",  desc = "Full squad vs GK only — practice passing, lobs, shots & powerups" },
  { id = "11v3",    name = "ATTACK (11v3)",      desc = "Your 11 vs 3 defenders + GK" },
  { id = "11v11",   name = "SCRIMMAGE (11v11)",  desc = "Full playable 11v11 training match" },
  { id = "fk",      name = "FREE KICK (CENTRAL)",desc = "1) Aim (Arrows + A)  ->  2) Power Gauge (A)  ->  3) Final Placement (Arrows + A)" },
  { id = "fk_wide", name = "FREE KICK (WIDE)",   desc = "Wide crossing FK: tall attackers flood near/far post! Aim -> Power -> Place" },
  { id = "corner",  name = "CORNER KICK",        desc = "1) Aim (Arrows + A)  ->  2) Power Gauge (A)  ->  3) Final Placement (Arrows + A)" },
  { id = "aerial",  name = "AERIAL / BICYCLE",   desc = "Press A (Bicycle/Header Shot) or S (Header Pass) as cross arrives! R: re-toss" },
  { id = "penalty", name = "PENALTY KICK",       desc = "Aim corner with Up/Down, hold & release A to beat the keeper" },
}
local VIEWS = { "right", "left", "front", "back" }
local SPEEDS = { 0.25, 0.5, 1.0, 1.5, 2.0 }
local DRILLS = {
  { id = "pass",         name = "GROUND PASS",      desc = "Two teammates exchanging crisp ground passes" },
  { id = "lob_pass",     name = "LOB PASS",         desc = "Two teammates exchanging high lofted lob passes" },
  { id = "through_pass", name = "THROUGH PASS",     desc = "Weighted ball into space for a sprinting striker" },
  { id = "lob_shot",     name = "LOB SHOT",         desc = "Chipped lob shot over the advancing keeper" },
  { id = "ground_shot",  name = "GROUND SHOT",      desc = "Low driven ground shot past the diving keeper" },
  { id = "slide_tackle", name = "SLIDE TACKLE",     desc = "Defender sliding in to dispossess a dribbler" },
  { id = "stand_tackle", name = "STANDING TACKLE",  desc = "Defender stepping in with a clean standing tackle" },
}

local BALL_PX = { "..ddd..", ".dwwwd.", "dwwkwwd", "dwkkkwd", "dwwkwwd", ".dwwwd.", "..ddd.." }
local BALL_COL = { d = { 0.1, 0.1, 0.16 }, w = { 0.96, 0.96, 0.96 }, k = { 0.16, 0.16, 0.22 } }

local s = {
  ready = false,
  tab = 1,
  -- Tab 1: Players
  teamIdx = 1,
  isGK = false,
  animIdx = 1,
  anims = {},
  viewIdx = 1,
  paused = false,
  speedIdx = 3,
  t = 0,
  frame = 1,
  showAnchors = false,
  actorCache = {},
  actor = nil,
  runX = 0,
  -- Tab 2: Stadium
  themeIdx = 1,
  homeIdx = 1,
  awayIdx = 2,
  stadMatch = nil,
  camX = Match.W / 2,
  camY = Match.H / 2,
  zoom = 1.0,
  fitAll = true,
  -- Tab 3: Ball sandbox
  ballMatch = nil,
  trail = {},
  loft = 55,
  drag = nil,
  lastDt = 1/60,
  ballStatus = "Click & drag to kick, or press P (post) / B (crossbar) / U (bar-down) / G (goal+net+confetti) / D (drop)",
  -- Tab 4: In-game Drills
  drillIdx = 1,
  drillMatch = nil,
  drillActors = nil,
  drillT = 0,
  drillStep = 0,
  drillPaused = false,
  drillSpeedIdx = 3,
  drillZoom = 2,
  drillCamX = 0,
  drillCamY = 0,
  -- Tab 5: Broadcast HUD + Team Management preview
  hudMode = "broadcast", -- "broadcast" | "mgmt"
  hudHome = 1,
  hudAway = 2,
  hudMatch = nil,
  -- Tab 6: Playable Training Mode
  trainIdx = 1,
  trainMatch = nil,
  trainCamX = 0,
  trainCamY = 0,
  trainEv = {},
  trainScore = 0,
  trainTries = 0,
  trainShotTaken = false,
  trainAimY = 0,
  trainCharge = 0,
  trainDiffIdx = 2,
}

local fonts

local BOOTS = { "#ef4444", "#3b82f6", "#f472b6", "#a855f7", "#10b981", "#f59e0b", "#111827" }
local function makeCfg(team, isGK)
  local P = E.presets
  local cfg = {
    skin = P.skin[(team.id * 2 + 5) % #P.skin + 1],
    hair = P.hair[(team.id * 3 + 25) % #P.hair + 1],
    hairStyle = P.hairStyles[(team.id + 15) % #P.hairStyles + 1],
    number = isGK and "1" or "9",
    shoes = BOOTS[(team.id * 2 + (isGK and 1 or 3)) % #BOOTS + 1],
    headband = false, cap = false, scarf = false, facepaint = false,
  }
  for k, v in pairs(team.home) do cfg[k] = v end
  if isGK then
    cfg.jersey, cfg.jersey2, cfg.shorts, cfg.socks = "#9bff3b", "#111827", "#111827", "#9bff3b"
    cfg.jerseyStyle, cfg.sleeveLen = "plain", 0.95
  end
  return cfg
end

local function loadActor()
  local team = Teams[s.teamIdx]
  local key = team.id .. (s.isGK and "_gk" or "_out")
  if not s.actorCache[key] then
    s.actorCache[key] = E.bake(makeCfg(team, s.isGK), "football")
  end
  s.actor = s.actorCache[key]
  if #s.anims == 0 then
    s.anims = s.actor.names
    for i, n in ipairs(s.anims) do
      if n == "run" then s.animIdx = i; break end
    end
  end
end

local function rebuildStadium()
  s.stadMatch = Match.new(Teams[s.homeIdx], Teams[s.awayIdx], { humans = 0, half = 60 })
  Stadium.build(s.stadMatch, s.themeIdx)
end

local function resetBall(x, y, z, vx, vy, vz, msg)
  if not s.ballMatch then
    s.ballMatch = Match.new(Teams[1], Teams[2], { humans = 0, half = 60 })
    Stadium.build(s.ballMatch, 1)
  end
  local m = s.ballMatch
  m.phase = "play"
  m.setpiece = nil
  local b = m.ball
  b.owner, b.lastTouch = nil, m:get(1, 5)
  b.x = x or (Match.W - 110)
  b.y = y or (Match.H / 2)
  b.z = z or 0
  b.vx, b.vy, b.vz = vx or 0, vy or 0, vz or 0
  -- Move players off the sandbox zone so only the ball & goal frame interact
  for _, p in ipairs(m.players) do p.x, p.y = 20, 20 end
  s.trail = {}
  if msg then s.ballStatus = msg end
end

local function ensureDrillActors()
  if s.drillActors then return end
  local a, b = Teams[1], Teams[2]
  local outA = E.bake(makeCfg(a, false), "football")
  local gkA  = E.bake(makeCfg(a, true),  "football")
  local outB = E.bake(makeCfg(b, false), "football")
  local gkB  = E.bake(makeCfg(b, true),  "football")
  s.drillActors = { {}, {} }
  for slot = 1, Match.TEAM_SIZE do
    s.drillActors[1][slot] = (slot == 1) and gkA or outA
    s.drillActors[2][slot] = (slot == 1) and gkB or outB
  end
end

local function setupDrill()
  ensureDrillActors()
  local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 60 })
  Stadium.build(m, 1)
  m.phase = "play"
  m.banner = nil
  -- Park unused players off-screen to the far left so only drill actors appear
  for _, p in ipairs(m.players) do
    p.x, p.y, p.vx, p.vy = 18, 22, 0, 0
    p.state, p.t, p.noPickup, p.slideCool, p.stunT, p.gain = "idle", 0, 0, 0, 0, 0
  end
  local b = m.ball
  b.owner, b.z, b.vx, b.vy, b.vz, b.spin = nil, 0, 0, 0, 0, 0

  local d = DRILLS[s.drillIdx].id
  local W, H = Match.W, Match.H
  local p1, p2 = m:get(1, 7), m:get(1, 10)
  local def, gk = m:get(2, 3), m:get(2, 1)

  if d == "pass" or d == "lob_pass" then
    p1.x, p1.y, p1.dirx, p1.diry = W/2 - 90, H/2, 1, 0
    p2.x, p2.y, p2.dirx, p2.diry = W/2 + 90, H/2, -1, 0
    b.owner, b.x, b.y = p1, p1.x + 8, p1.y
    s.drillCamX, s.drillCamY = W/2, H/2
  elseif d == "through_pass" then
    p1.x, p1.y, p1.dirx, p1.diry = W/2 - 110, H/2 + 46, 1, -0.35
    p2.x, p2.y, p2.dirx, p2.diry = W/2 - 35, H/2 - 42, 1, 0
    def.x, def.y, def.dirx, def.diry = W/2 + 12, H/2 - 2, -1, 0
    b.owner, b.x, b.y = p1, p1.x + 8, p1.y
    s.drillCamX, s.drillCamY = W/2 + 25, H/2 - 8
  elseif d == "lob_shot" then
    p1.x, p1.y, p1.dirx, p1.diry = W - 195, H/2 + 10, 1, 0
    gk.x, gk.y, gk.dirx, gk.diry = W - 52, H/2 + 4, -1, 0
    b.owner, b.x, b.y = p1, p1.x + 8, p1.y
    s.drillCamX, s.drillCamY = W - 110, H/2
  elseif d == "ground_shot" then
    p1.x, p1.y, p1.dirx, p1.diry = W - 175, H/2 - 8, 1, 0.1
    gk.x, gk.y, gk.dirx, gk.diry = W - 26, H/2 - 10, -1, 0
    b.owner, b.x, b.y = p1, p1.x + 8, p1.y
    s.drillCamX, s.drillCamY = W - 100, H/2
  elseif d == "slide_tackle" or d == "stand_tackle" then
    p1.x, p1.y, p1.dirx, p1.diry = W/2 - 110, H/2, 1, 0
    def.x, def.y, def.dirx, def.diry = W/2 + 75, H/2 + (d == "slide_tackle" and 14 or 6), -1, 0
    b.owner, b.x, b.y = p1, p1.x + 8, p1.y
    s.drillCamX, s.drillCamY = W/2 - 10, H/2
  end

  s.drillMatch = m
  s.drillT = 0
  s.drillStep = 0
end

local function stepDrillPlayer(m, p, dt, mx, my, spdMul)
  local sp = p.spd * (spdMul or 1)
  if p.state == "idle" or p.state == "run" then
    local l = math.sqrt(mx * mx + my * my)
    if l > 0.05 then
      mx, my = mx / l, my / l
      p.vx, p.vy = mx * sp, my * sp
      p.dirx, p.diry = mx, my
      p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
      p.state = "run"
    else
      p.vx, p.vy = 0, 0
      p.state = "idle"
    end
    p.anim = p.anim + dt
    p.noPickup = math.max(0, p.noPickup - dt)
    p.slideCool = p.slideCool - dt
  else
    m:updatePlayer(p, dt, {})
  end
end

local function updateDrill(dt)
  if not s.drillMatch then setupDrill() end
  if s.drillPaused then return end
  dt = dt * SPEEDS[s.drillSpeedIdx]
  local m = s.drillMatch
  local b = m.ball
  local d = DRILLS[s.drillIdx].id
  local p1, p2 = m:get(1, 7), m:get(1, 10)
  local def, gk = m:get(2, 3), m:get(2, 1)
  s.drillT = s.drillT + dt
  m.time = m.time + dt

  if d == "pass" or d == "lob_pass" then
    local isLob = (d == "lob_pass")
    if s.drillT > 0.55 and b.owner == p1 and p1.state ~= "kick" then
      m:startKick(p1, 1, 0, isLob and 215 or 260, isLob and 145 or 0, isLob and "lob" or "pass")
    elseif s.drillT > 0.55 and b.owner == p2 and p2.state ~= "kick" then
      m:startKick(p2, -1, 0, isLob and 215 or 260, isLob and 145 or 0, isLob and "lob" or "pass")
    end
    stepDrillPlayer(m, p1, dt, 0, 0)
    stepDrillPlayer(m, p2, dt, 0, 0)
    m:updateBall(dt)
    if s.drillT > 5.2 then setupDrill() end

  elseif d == "through_pass" then
    if s.drillStep == 0 and s.drillT > 0.42 then
      s.drillStep = 1
      m:throughPassTo(p1, p2)
    end
    stepDrillPlayer(m, p1, dt, 0, 0)
    if b.owner ~= p2 then
      local tx = (p2.runTarget and p2.runTarget.x) or (p2.x + 120)
      local ty = (p2.runTarget and p2.runTarget.y) or p2.y
      stepDrillPlayer(m, p2, dt, tx - p2.x, ty - p2.y, 1.15)
    else
      stepDrillPlayer(m, p2, dt, 1, 0, 0.9)
    end
    stepDrillPlayer(m, def, dt, 0.5, -0.25, 0.55)
    m:updateBall(dt)
    if s.drillT > 3.6 then setupDrill() end

  elseif d == "lob_shot" then
    if s.drillStep == 0 then
      stepDrillPlayer(m, p1, dt, 1, -0.05, 0.9)
      stepDrillPlayer(m, gk, dt, -1, 0, 0.72)
      if s.drillT > 0.50 then
        s.drillStep = 1
        m:lobShot(p1, Match.H/2 - 6)
      end
    else
      stepDrillPlayer(m, p1, dt, 0, 0)
      stepDrillPlayer(m, gk, dt, 1, 0, 0.65)
    end
    m:updateBall(dt)
    if s.drillT > 3.8 then setupDrill() end

  elseif d == "ground_shot" then
    if s.drillStep == 0 then
      stepDrillPlayer(m, p1, dt, 1, 0.05, 1.0)
      stepDrillPlayer(m, gk, dt, 0, 0)
      if s.drillT > 0.45 then
        s.drillStep = 1
        m:startKick(p1, 0.98, 0.20, 410, 8, "kick")
      end
    else
      stepDrillPlayer(m, p1, dt, 0, 0)
      if s.drillStep == 1 and s.drillT > 0.62 then
        s.drillStep = 2
        gk.state, gk.t, gk.ddx, gk.ddy, gk.diveSpeed = "dive", 0, 0, 1, 155
      end
      stepDrillPlayer(m, gk, dt, 0, 0)
    end
    m:updateBall(dt)
    if s.drillT > 3.4 then setupDrill() end

  elseif d == "slide_tackle" or d == "stand_tackle" then
    if b.owner == p1 then
      stepDrillPlayer(m, p1, dt, 1, 0, 0.95)
    else
      stepDrillPlayer(m, p1, dt, 0, 0)
    end
    local dx, dy = p1.x - def.x, p1.y - def.y
    local dist = math.sqrt(dx * dx + dy * dy)
    if s.drillStep == 0 then
      stepDrillPlayer(m, def, dt, dx, dy, 1.05)
      local trig = (d == "slide_tackle") and 44 or 22
      if dist < trig then
        s.drillStep = 1
        def.dirx, def.diry = dx / math.max(1, dist), dy / math.max(1, dist)
        if d == "slide_tackle" then m:startSlide(def) else m:startStandTackle(def) end
      end
    else
      stepDrillPlayer(m, def, dt, (b.owner == def) and -1 or 0, 0, 0.8)
    end
    m:updateBall(dt)
    if s.drillT > 3.2 then setupDrill() end
  end
end

local function rebuildHudMatch()
  local m = Match.new(Teams[s.hudHome], Teams[s.hudAway], { humans = 1, half = 60 })
  Stadium.build(m, 1)
  m.phase = "play"
  m.score = { 2, 1 }
  m.clock = 44
  m.ctrl = m:get(1, 10)
  m.ctrl.stamina = 0.72
  m:get(2, 3).stamina = 0.84
  s.hudMatch = m
end

local function down(...)
  for _, k in ipairs{ ... } do if love.keyboard.isDown(k) then return true end end
end

local function setupTraining()
  ensureDrillActors()
  local mode = TRAIN_MODES[s.trainIdx].id
  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 300, kickoff = 1, difficulty = Match.DIFF_KEYS[s.trainDiffIdx], powerups = false })
  Stadium.build(m, 1)
  m.phase = "play"
  m.banner = nil
  local W, H = Match.W, Match.H
  s.trainShotTaken = false
  s.trainAimY = 0
  s.trainCharge = 0
  s.trainEv = {}

  if mode == "alone" then
    -- Park all opposing outfielders off to the far corner so only opponent GK defends!
    for slot = 2, Match.TEAM_SIZE do
      local p = m:get(2, slot)
      p.x, p.y = 14, 14
    end
    m.ball.owner = m:get(1, 10)
    m.ctrl = m:get(1, 10)
  elseif mode == "11v3" then
    -- Keep 3 opposing defenders (slots 2, 3, 4) + GK; park the rest
    for slot = 5, Match.TEAM_SIZE do
      local p = m:get(2, slot)
      p.x, p.y = 14, 14
    end
    m.ball.owner = m:get(1, 10)
    m.ctrl = m:get(1, 10)
  elseif mode == "11v11" then
    m.ball.owner = m:get(1, 10)
    m.ctrl = m:get(1, 10)
  elseif mode == "fk" then
    m:startSetPiece("freekick", 1, W - 195, H/2 + 26)
    m.setpiece.t = m.setpiece.ready
    m.banner = nil
  elseif mode == "fk_wide" then
    m:startSetPiece("freekick", 1, W - 225, 62)
    m.setpiece.t = m.setpiece.ready
    m.banner = nil
  elseif mode == "corner" then
    m:startSetPiece("corner", 1, W - 2, 2)
    m.setpiece.t = m.setpiece.ready
    m.banner = nil
  elseif mode == "aerial" then
    -- Spawn a clean cross into the penalty area so user can test Header Pass (S), Header Shot / Bicycle Kick (A)!
    for _, p in ipairs(m.players) do
      if p.role ~= "GK" then p.x, p.y = 40, 40; p.vx, p.vy = 0, 0 end
    end
    local st = m:get(1, 10)
    st.x, st.y, st.dirx, st.diry = W - 92, H / 2, 1, 0
    local mate = m:get(1, 9)
    mate.x, mate.y, mate.dirx, mate.diry = W - 110, H / 2 - 68, 1, 0
    local gk = m:get(2, 1)
    gk.x, gk.y, gk.dirx, gk.diry = W - 18, H / 2, -1, 0
    m.ctrl = st
    -- Launch lofted cross from right wing arriving right at bicycle/header height (z ~ 28..32)!
    m.ball.owner = nil
    m.ball.x, m.ball.y, m.ball.z = W - 88, H / 2 + 125, 16
    m.ball.vx, m.ball.vy, m.ball.vz = -4, -195, 195
    m.ball.lastTouch = m:get(1, 7)
    m.ball.passFrom = m:get(1, 7)
    m.ball.passTarget = st
  elseif mode == "penalty" then
    for _, p in ipairs(m.players) do p.x, p.y = 16, 16; p.vx, p.vy = 0, 0 end
    local taker = m:get(1, 10)
    taker.x, taker.y, taker.dirx, taker.diry = W - 92, H/2, 1, 0
    m.ctrl = taker
    m.ball.owner, m.ball.x, m.ball.y, m.ball.z = nil, W - 76, H/2, 0
    m.ball.vx, m.ball.vy, m.ball.vz = 0, 0, 0
    local gk = m:get(2, 1)
    gk.x, gk.y, gk.dirx, gk.diry = W - 14, H/2, -1, 0
  end

  s.trainMatch = m
  s.trainCamX, s.trainCamY = m.ball.x, m.ball.y
end

local function updateTraining(dt)
  if not s.trainMatch then setupTraining() end
  local m = s.trainMatch
  local mode = TRAIN_MODES[s.trainIdx].id
  local mx = (down("right") and 1 or 0) - (down("left") and 1 or 0)
  local my = (down("down") and 1 or 0) - (down("up") and 1 or 0)

  if mode == "fk" or mode == "fk_wide" or mode == "corner" then
    local prevPhase, prevGoals = m.phase, m.score[1]
    local input = {
      mx = mx, my = my,
      ctrl = down("lctrl", "rctrl"),
      shootDown = down("a") or s.trainEv.shootPressed,
      shootPressed = s.trainEv.shootPressed,
      shootUp = s.trainEv.shootUp,
      pass = s.trainEv.pass, lob = s.trainEv.lob, through = s.trainEv.through,
    }
    s.trainEv = {}
    m:update(dt, input)
    if prevPhase == "setpiece" and m.phase == "play" then s.trainTries = s.trainTries + 1 end
    if m.score[1] > prevGoals then s.trainScore = s.trainScore + 1 end
    if m.phase == "setpiece" and m.setpiece and m.setpiece.stage then
      local sp = m.setpiece
      local ax, ay = sp.aimX or 1, sp.aimY or 0
      local tx, ty
      if sp.stage == "place" then
        local reach = 45 + (sp.lockedPower or 0.65) * 65
        tx, ty = sp.x + ax * reach, sp.y + ay * reach
      else
        tx, ty = sp.x + ax * 26, sp.y + ay * 20
      end
      s.trainCamX = s.trainCamX + (tx - s.trainCamX) * math.min(1, dt * 6)
      s.trainCamY = s.trainCamY + (ty - s.trainCamY) * math.min(1, dt * 6)
      return
    end
  elseif mode == "penalty" then
    m.time = m.time + dt
    if not s.trainShotTaken then
      s.trainAimY = math.max(-1, math.min(1, s.trainAimY + my * dt * 1.8))
      if down("a") then
        s.trainCharge = math.min(1, s.trainCharge + dt / 0.7)
      elseif s.trainEv.shootUp and s.trainCharge > 0 then
        local pw = math.max(0.25, s.trainCharge)
        s.trainCharge = 0
        s.trainShotTaken = true
        s.trainTries = s.trainTries + 1
        local b = m.ball
        local taker = m.ctrl
        local targetY = Match.H/2 + s.trainAimY * (Match.GOAL_HALF - 4)
        local dx, dy = Match.W - b.x, targetY - b.y
        local l = math.sqrt(dx*dx + dy*dy)
        dx, dy = dx / l, dy / l
        taker.state, taker.t, taker.struck, taker.kickAnim = "kick", 0.12, true, (mode == "fk") and "lob" or "kick"
        b.vx, b.vy = dx * (mode == "fk" and (275 + 135*pw) or (330 + 185*pw)), dy * (mode == "fk" and (275 + 135*pw) or (330 + 185*pw))
        b.vz = (mode == "fk") and (115 + 75*pw) or (12 + 45*pw)
        b.spin = (mode == "fk") and (s.trainAimY * -2.2) or 0
        b.lastTouch = taker
      end
    else
      local prevGoals = m.score[1]
      m:updatePlayer(m.ctrl, dt, {})
      m:updatePlayer(m:get(2, 1), dt, {})
      m:updateBall(dt)
      if m.score[1] > prevGoals then s.trainScore = s.trainScore + 1 end
      if m.phase == "setpiece" then m.phase = "play"; m.ball.vx, m.ball.vy = 0, 0 end
    end
    s.trainEv = {}
  else
    -- Live playable 11v0, 11v3, 11v11 training!
    local input = {
      mx = mx, my = my,
      sprint = down("lshift", "rshift"),
      ctrl = down("lctrl", "rctrl"),
      pressDown = down("s"),
      gkRush = down("x"),
      shootDown = down("a") or s.trainEv.shootPressed,
      shootPressed = s.trainEv.shootPressed,
      pass = s.trainEv.pass, lob = s.trainEv.lob, through = s.trainEv.through,
      shootUp = s.trainEv.shootUp, switch = s.trainEv.switch, power = s.trainEv.power,
    }
    s.trainEv = {}
    -- Keep parked opponents off the field for 11v0 and 11v3
    if mode == "alone" or mode == "11v3" then
      local startSlot = (mode == "alone") and 2 or 5
      for slot = startSlot, Match.TEAM_SIZE do
        local p = m:get(2, slot)
        p.x, p.y, p.vx, p.vy = 14, 14, 0, 0
      end
    end
    m:update(dt, input)
    if mode == "alone" or mode == "11v3" then
      local startSlot = (mode == "alone") and 2 or 5
      for slot = startSlot, Match.TEAM_SIZE do
        local p = m:get(2, slot)
        p.x, p.y, p.vx, p.vy = 14, 14, 0, 0
      end
    end
  end
  local b = m.ball
  s.trainCamX = s.trainCamX + (b.x - s.trainCamX) * math.min(1, dt * 5)
  s.trainCamY = s.trainCamY + (b.y - s.trainCamY) * math.min(1, dt * 5)
end

function Dev.init(sharedFonts)
  fonts = sharedFonts or {
    xs = love.graphics.newFont(11),
    s = love.graphics.newFont(14),
    m = love.graphics.newFont(20),
    l = love.graphics.newFont(32),
  }
  if not fonts.xs then fonts.xs = love.graphics.newFont(11) end
  if not s.ready then
    loadActor()
    rebuildStadium()
    resetBall()
    rebuildHudMatch()
    s.ready = true
  end
end

function Dev.update(dt)
  if not s.ready then Dev.init() end
  dt = math.min(dt, 1 / 30)
  s.lastDt = dt

  if s.tab == 1 then
    local animName = s.anims[s.animIdx]
    local meta = s.actor.meta[animName]
    if not s.paused then
      local spd = SPEEDS[s.speedIdx]
      s.t = s.t + dt * spd
      s.frame = s.actor:frameIndex(animName, s.t)
      local runSpeed = (animName == "run" and 120) or (animName == "dribble" and 95) or (animName == "walk" and 60) or 0
      if runSpeed > 0 then
        s.runX = (s.runX + dt * spd * runSpeed) % 420
      end
    end
  elseif s.tab == 2 then
    local pan = 280 / math.max(0.5, s.zoom)
    local mx = (down("right", "d") and 1 or 0) - (down("left", "a") and 1 or 0)
    local my = (down("down", "s") and 1 or 0) - (down("up", "w") and 1 or 0)
    if mx ~= 0 or my ~= 0 then
      s.fitAll = false
      s.camX = math.max(-Stadium.OX, math.min(Match.W + Stadium.OX, s.camX + mx * pan * dt))
      s.camY = math.max(-Stadium.OY, math.min(Match.H + Stadium.OY, s.camY + my * pan * dt))
    end
  elseif s.tab == 3 then
    local m = s.ballMatch
    local b = m.ball
    local prevVx, prevVz = b.vx, b.vz
    local prevPhase = m.phase
    if m.phase == "play" or m.phase == "goal" then
      m:updateBall(dt)
    end
    if m.phase == "goal" and prevPhase == "play" then
      s.ballStatus = "GOAL! Ball crossed the line under the crossbar into the 3D net."
    elseif m.phase == "setpiece" and prevPhase == "play" then
      s.ballStatus = "OUT OF PLAY -> " .. (m.setpiece and m.setpiece.kind:upper() or "RESTART") .. " (press R to reset)"
    elseif b.hitFrame then
      s.ballStatus = ("%s BOUNCE! vx: %.0f -> %.0f, vz: %.0f -> %.0f"):format(b.hitFrame:upper(), prevVx, b.vx, prevVz, b.vz)
    end
    if math.abs(b.vx) + math.abs(b.vy) + math.abs(b.vz) > 4 then
      s.trail[#s.trail + 1] = { x = b.x, y = b.y, z = b.z }
      if #s.trail > 80 then table.remove(s.trail, 1) end
    end
  elseif s.tab == 4 then
    updateDrill(dt)
  elseif s.tab == 5 and s.hudMatch then
    s.hudMatch.time = s.hudMatch.time + dt
  elseif s.tab == 6 then
    updateTraining(dt)
  elseif s.tab == 7 then
    if not s.fkTester then s.fkTester = FKTester.new() end
    FKTester.update(s.fkTester, dt)
  end
end

local function drawBallPixel(x, y, z, scale)
  scale = scale or 1
  love.graphics.setColor(0, 0, 0, 0.35)
  love.graphics.ellipse("fill", math.floor(x), math.floor(y), 4 * scale, 2 * scale)
  local bx = math.floor(x) - 3 * scale
  local by = math.floor(y - z * scale) - 7 * scale
  for j, row in ipairs(BALL_PX) do
    for i = 1, #row do
      local ch = row:sub(i, i)
      if ch ~= "." then
        love.graphics.setColor(BALL_COL[ch])
        love.graphics.rectangle("fill", bx + (i - 1) * scale, by + (j - 1) * scale, scale, scale)
      end
    end
  end
  love.graphics.setColor(1, 1, 1, 1)
end

local function drawHeader(sw)
  love.graphics.setColor(0.08, 0.1, 0.16, 0.95)
  love.graphics.rectangle("fill", 0, 0, sw, 48)
  love.graphics.setFont(fonts.m)
  love.graphics.setColor(1, 0.92, 0.25, 1)
  love.graphics.print("DEV LAB", 16, 12)
  for i, name in ipairs(TABS) do
    local x = 112 + (i - 1) * 124
    local active = (s.tab == i)
    love.graphics.setColor(active and { 0.22, 0.55, 0.95, 1 } or { 0.18, 0.22, 0.3, 1 })
    love.graphics.rectangle("fill", x, 8, 118, 32, 6, 6)
    love.graphics.setFont(fonts.xs or fonts.s)
    love.graphics.setColor(active and { 1, 1, 1, 1 } or { 0.72, 0.78, 0.88, 1 })
    love.graphics.printf(("[%d] %s"):format(i, name), x, 16, 118, "center")
  end
  love.graphics.setFont(fonts.s)
  love.graphics.setColor(0.7, 0.75, 0.85, 0.9)
  love.graphics.printf("TAB switch  ·  ESC back", sw - 230, 16, 214, "right")
  love.graphics.setColor(1, 1, 1, 1)
end

local function drawPlayersTab(sw, sh)
  local animName = s.anims[s.animIdx]
  local view = VIEWS[s.viewIdx]
  local meta = s.actor.meta[animName]
  local team = Teams[s.teamIdx]
  local tDraw = s.paused and ((s.frame - 1) / meta.fps + 0.0001) or s.t

  -- Main hero preview panel
  local px, py, pw, ph = 24, 68, 340, 340
  love.graphics.setColor(0.12, 0.16, 0.24, 1)
  love.graphics.rectangle("fill", px, py, pw, ph, 10, 10)
  love.graphics.setColor(0.24, 0.55, 0.27, 1)
  love.graphics.rectangle("fill", px + 14, py + ph - 52, pw - 28, 38, 6, 6)
  local cx, cy = px + pw / 2, py + ph - 34
  love.graphics.setColor(0, 0, 0, 0.35)
  love.graphics.ellipse("fill", cx, cy, 46, 14)
  love.graphics.setColor(1, 1, 1, 1)
  s.actor:draw(animName, tDraw, cx, cy, 7, view)

  if s.showAnchors then
    love.graphics.setColor(1, 1, 1, 0.35)
    love.graphics.line(px + 20, cy, px + pw - 20, cy)
    local cols = {
      footF = { 0.2, 1, 0.4, 1 }, footB = { 0.1, 0.7, 0.3, 1 },
      handF = { 1, 0.9, 0.2, 1 }, handB = { 0.9, 0.5, 0.1, 1 },
      head  = { 0.3, 0.8, 1, 1 }, hip   = { 1, 0.3, 0.6, 1 },
    }
    for k, col in pairs(cols) do
      local ax, ay = s.actor:anchor(animName, tDraw, view, k)
      love.graphics.setColor(col)
      love.graphics.rectangle("fill", cx + ax * 7 - 3, cy + ay * 7 - 3, 6, 6)
    end
  end

  love.graphics.setFont(fonts.m)
  love.graphics.setColor(1, 0.92, 0.25, 1)
  love.graphics.print(animName:upper(), px + 16, py + 12)
  love.graphics.setFont(fonts.s)
  love.graphics.setColor(0.85, 0.9, 1, 1)
  love.graphics.print(("%s  (%s)   view: %s"):format(team.name, s.isGK and "GK" or "OUTFIELD", view), px + 16, py + 40)
  love.graphics.print(("frame %d/%d   %dfps   speed %.2fx%s"):format(
    s.frame, meta.n, meta.fps, SPEEDS[s.speedIdx], s.paused and "  [PAUSED]" or ""), px + 16, py + 60)

  -- All 4 views side-by-side
  local vx, vy, vw, vh = 384, 68, sw - 408, 185
  love.graphics.setColor(0.12, 0.16, 0.24, 1)
  love.graphics.rectangle("fill", vx, vy, vw, vh, 10, 10)
  love.graphics.setFont(fonts.s)
  love.graphics.setColor(0.8, 0.86, 0.96, 1)
  love.graphics.print("ALL 4 VIEWS", vx + 14, vy + 10)
  local slotW = vw / 4
  for i, v in ipairs(VIEWS) do
    local sx = vx + (i - 0.5) * slotW
    local sy = vy + vh - 34
    love.graphics.setColor(0, 0, 0, 0.3)
    love.graphics.ellipse("fill", sx, sy, 24, 8)
    love.graphics.setColor(1, 1, 1, 1)
    s.actor:draw(animName, tDraw, sx, sy, 4, v)
    love.graphics.setColor(i == s.viewIdx and { 1, 0.92, 0.25, 1 } or { 0.7, 0.75, 0.85, 1 })
    love.graphics.printf(v, vx + (i - 1) * slotW, vy + vh - 22, slotW, "center")
  end

  -- Frame filmstrip (every frame of current animation)
  local fx, fy, fw, fh = 384, 268, sw - 408, 140
  love.graphics.setColor(0.12, 0.16, 0.24, 1)
  love.graphics.rectangle("fill", fx, fy, fw, fh, 10, 10)
  love.graphics.setFont(fonts.s)
  love.graphics.setColor(0.8, 0.86, 0.96, 1)
  love.graphics.print(("FILMSTRIP (%d frames)"):format(meta.n), fx + 14, fy + 10)
  local cellW = math.min(92, (fw - 28) / math.max(1, meta.n))
  local sc = math.min(3, math.floor(cellW / 24))
  for i = 1, meta.n do
    local cx2 = fx + 14 + (i - 0.5) * cellW
    local cy2 = fy + fh - 26
    if i == s.frame then
      love.graphics.setColor(1, 0.9, 0.2, 0.22)
      love.graphics.rectangle("fill", fx + 14 + (i - 1) * cellW + 2, fy + 32, cellW - 4, fh - 40, 4, 4)
    end
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(s.actor.views[view].image, s.actor.quads[animName][i],
      cx2, cy2, 0, sc, sc, E.character.HIP_X, E.character.GROUND + 1)
    love.graphics.setColor(i == s.frame and { 1, 0.92, 0.25, 1 } or { 0.65, 0.7, 0.8, 1 })
    love.graphics.printf(tostring(i), fx + 14 + (i - 1) * cellW, fy + fh - 20, cellW, "center")
  end

  -- Live grass treadmill strip at the bottom (see running in motion!)
  local tx, ty, tw, th = 24, 424, sw - 48, sh - 470
  love.graphics.setColor(0.18, 0.45, 0.22, 1)
  love.graphics.rectangle("fill", tx, ty, tw, th, 10, 10)
  -- scrolling grass stripes
  local stripeW = 48
  local offset = math.floor(s.runX) % (stripeW * 2)
  love.graphics.setScissor(tx, ty, tw, th)
  for gx = tx - stripeW * 2, tx + tw + stripeW, stripeW * 2 do
    love.graphics.setColor(0.22, 0.52, 0.26, 1)
    love.graphics.rectangle("fill", gx - offset, ty, stripeW, th)
  end
  love.graphics.setColor(1, 1, 1, 0.75)
  love.graphics.rectangle("fill", tx, ty + th - 26, tw, 2)
  local ry = ty + th - 28
  for idx, sc2 in ipairs{ 2, 3, 4 } do
    local rx = tx + 160 + (idx - 1) * 240
    love.graphics.setColor(0, 0, 0, 0.3)
    love.graphics.ellipse("fill", rx, ry, 8 * sc2, 3 * sc2)
    love.graphics.setColor(1, 1, 1, 1)
    s.actor:draw(animName, tDraw, rx, ry, sc2, view)
    love.graphics.setFont(fonts.s)
    love.graphics.setColor(1, 1, 1, 0.85)
    love.graphics.print(sc2 .. "x", rx - 8, ty + 10)
  end
  love.graphics.setScissor()

  -- Footer controls
  love.graphics.setFont(fonts.s)
  love.graphics.setColor(0.85, 0.9, 1, 0.85)
  love.graphics.print("Left/Right: anim   Up/Down: team   G: GK   V: view   Space: pause   [/]: step frame   -/=: speed   H: anchors", 24, sh - 30)
end

local function drawStadiumTab(sw, sh)
  local cv = s.stadMatch.static
  local cw, ch = cv:getDimensions()
  local viewH = sh - 88
  local scale, ox, oy
  if s.fitAll then
    scale = math.min((sw - 32) / cw, (viewH - 16) / ch)
    ox = math.floor((sw - cw * scale) / 2)
    oy = 54 + math.floor((viewH - ch * scale) / 2)
  else
    scale = s.zoom
    ox = math.floor(sw / 2 - (s.camX + Stadium.OX) * scale)
    oy = math.floor(48 + viewH / 2 - (s.camY + Stadium.OY) * scale)
  end
  love.graphics.setScissor(0, 48, sw, viewH)
  love.graphics.setColor(0.05, 0.07, 0.11, 1)
  love.graphics.rectangle("fill", 0, 48, sw, viewH)
  love.graphics.push()
  love.graphics.translate(ox, oy)
  love.graphics.scale(scale, scale)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(cv, 0, 0)
  love.graphics.translate(Stadium.OX, Stadium.OY)
  Stadium.drawGoalsBack(s.stadMatch.net)
  Stadium.drawGoalsFront(s.stadMatch.net)
  Render.drawConfetti(s.stadMatch, s.lastDt)
  love.graphics.pop()
  love.graphics.setScissor()

  -- Info bar
  local th = Stadium.themes[s.themeIdx]
  love.graphics.setColor(0, 0, 0, 0.72)
  love.graphics.rectangle("fill", 16, 58, 520, 30, 6, 6)
  love.graphics.setFont(fonts.s)
  love.graphics.setColor(1, 0.92, 0.25, 1)
  love.graphics.print(("Theme: %s   |   %s vs %s   |   Zoom: %s"):format(
    th.name, Teams[s.homeIdx].short, Teams[s.awayIdx].short,
    s.fitAll and "FIT ALL" or ("%.1fx"):format(s.zoom)), 26, 65)

  love.graphics.setColor(0.85, 0.9, 1, 0.85)
  love.graphics.print("WASD/Arrows: pan   -/=: zoom   F: fit all   T: theme   H/A: home/away   C: home confetti   R: reset", 20, sh - 28)
end

local function ballScreenTransform(sw, sh)
  -- Show the right attacking third & goal zoomed cleanly for any pitch size
  local viewW, viewH = sw - 40, sh - 120
  local worldX0, worldY0 = Match.W - 420, Match.H/2 - 220
  local worldW, worldH = 480, 440
  local sc = math.min(viewW / worldW, viewH / worldH)
  local ox = 20 + (viewW - worldW * sc) / 2 - worldX0 * sc
  local oy = 60 + (viewH - worldH * sc) / 2 - worldY0 * sc
  return sc, ox, oy
end

local function drawBallTab(sw, sh)
  local m = s.ballMatch
  local b = m.ball
  local sc, ox, oy = ballScreenTransform(sw, sh)

  love.graphics.setScissor(0, 48, sw, sh - 88)
  love.graphics.setColor(0.06, 0.08, 0.13, 1)
  love.graphics.rectangle("fill", 0, 48, sw, sh - 88)
  love.graphics.push()
  love.graphics.translate(ox, oy)
  love.graphics.scale(sc, sc)

  -- Stadium background + 2.5D back net (deforms live on impact)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(m.static, -Stadium.OX, -Stadium.OY)
  Stadium.drawGoalsBack(m.net)

  -- Trajectory trail
  for i, pt in ipairs(s.trail) do
    local a = i / #s.trail
    love.graphics.setColor(1, 0.92, 0.25, a * 0.7)
    love.graphics.circle("fill", pt.x, pt.y - pt.z, 1.5)
  end

  -- Drag aim line
  if s.drag then
    local mx, my = love.mouse.getPosition()
    local wx, wy = (mx - ox) / sc, (my - oy) / sc
    local dx, dy = s.drag.x - wx, s.drag.y - wy
    love.graphics.setColor(1, 0.92, 0.25, 0.9)
    love.graphics.setLineWidth(1.5)
    love.graphics.line(b.x, b.y, b.x + dx, b.y + dy)
    love.graphics.setLineWidth(1)
  end

  -- Ball + 2.5D goal foreground layering (under crossbar when z < GOAL_H, over when z >= GOAL_H)
  local highBall = (b.z or 0) >= Match.GOAL_H
  if not highBall then Render.drawBall(b) end
  Stadium.drawGoalsFront(m.net)
  if highBall then Render.drawBall(b) end
  Render.drawConfetti(m, s.lastDt)
  love.graphics.pop()
  love.graphics.setScissor()

  -- Zoomed ball sprite inspector card + Z-height vs crossbar meter (top-left)
  love.graphics.setColor(0, 0, 0, 0.72)
  love.graphics.rectangle("fill", 16, 58, 326, 134, 8, 8)
  drawBallPixel(62, 138, 0, 6)
  love.graphics.setFont(fonts.s)
  love.graphics.setColor(1, 0.92, 0.25, 1)
  love.graphics.print("BALL INSPECTOR", 112, 66)
  love.graphics.setColor(0.88, 0.92, 1, 1)
  local spd = math.sqrt(b.vx * b.vx + b.vy * b.vy)
  love.graphics.print(("pos: %.0f, %.0f  z: %.1f"):format(b.x, b.y, b.z), 112, 88)
  love.graphics.print(("vel: %.0f, %.0f  vz: %.0f"):format(b.vx, b.vy, b.vz), 112, 108)
  love.graphics.print(("spd: %.0f   loft: %.0f"):format(spd, s.loft), 112, 128)
  love.graphics.print(("phase: %s"):format(m.phase), 112, 148)
  -- Elevation gauge (shows ball z relative to crossbar height GOAL_H)
  local gx, gy, gh = 312, 74, 102
  love.graphics.setColor(0.2, 0.24, 0.32, 1)
  love.graphics.rectangle("fill", gx, gy, 16, gh, 3, 3)
  local barY = gy + gh - (Match.GOAL_H / 75) * gh
  love.graphics.setColor(1, 0.4, 0.4, 0.95)
  love.graphics.rectangle("fill", gx - 3, barY, 22, 2)
  local ballY = gy + gh - math.min(1, (b.z or 0) / 75) * gh
  love.graphics.setColor(1, 0.95, 0.3, 1)
  love.graphics.circle("fill", gx + 8, ballY, 4)

  -- Status banner
  love.graphics.setColor(0, 0, 0, 0.7)
  love.graphics.rectangle("fill", 354, 58, sw - 370, 30, 6, 6)
  love.graphics.setColor(0.5, 1, 0.6, 1)
  love.graphics.print(s.ballStatus, 364, 65)

  -- Footer
  love.graphics.setColor(0.85, 0.9, 1, 0.85)
  love.graphics.print("Drag to shoot   Up/Down: loft   P: post   B: crossbar   U: bar-down   G: goal+net+confetti   D: drop   R: reset", 20, sh - 28)
end

local function drawDrillsTab(sw, sh)
  if not s.drillMatch then setupDrill() end
  local m = s.drillMatch
  local d = DRILLS[s.drillIdx]
  local sc = s.drillZoom
  local ox = math.floor(sw / 2 - s.drillCamX * sc)
  local oy = math.floor(48 + (sh - 88) / 2 - s.drillCamY * sc)

  love.graphics.setScissor(0, 48, sw, sh - 88)
  love.graphics.setColor(0.06, 0.08, 0.13, 1)
  love.graphics.rectangle("fill", 0, 48, sw, sh - 88)
  love.graphics.push()
  love.graphics.translate(ox, oy)
  love.graphics.scale(sc, sc)
  Render.drawWorld(m, s.drillActors, m.time)
  love.graphics.pop()
  love.graphics.setScissor()

  -- Drill selector & info overlay
  love.graphics.setColor(0, 0, 0, 0.76)
  love.graphics.rectangle("fill", 16, 58, 520, 62, 8, 8)
  love.graphics.setFont(fonts.m)
  love.graphics.setColor(1, 0.92, 0.25, 1)
  love.graphics.print(("%d/%d  %s%s"):format(s.drillIdx, #DRILLS, d.name, s.drillPaused and "  [PAUSED]" or ""), 28, 64)
  love.graphics.setFont(fonts.s)
  love.graphics.setColor(0.88, 0.92, 1, 1)
  love.graphics.print(("%s   (speed %.2fx · zoom %dx)"):format(d.desc, SPEEDS[s.drillSpeedIdx], s.drillZoom), 28, 94)

  -- Footer
  love.graphics.setColor(0.85, 0.9, 1, 0.85)
  love.graphics.print("Left/Right: switch drill   Space/R: replay   P: pause   -/=: speed   Z: toggle zoom (2x / 3x)", 20, sh - 28)
end

local function drawHudMgmtTab(sw, sh)
  if not s.hudMatch then rebuildHudMatch() end
  local m = s.hudMatch
  if s.hudMode == "mgmt" then
    Hud.drawMgmt(Teams[s.hudHome], m, fonts, 48)
    love.graphics.setFont(fonts.s)
    love.graphics.setColor(1, 0.92, 0.25, 0.95)
    love.graphics.printf("Press M to switch to the TV Broadcast HUD   ·   H: change club", sw - 460, sh - 32, 432, "right")
  else
    -- Full broadcast HUD preview over the stadium
    local cv = m.static
    local cw, ch = cv:getDimensions()
    local sc = math.max(sw / cw, (sh - 48) / ch)
    local ox = math.floor((sw - cw * sc) / 2)
    local oy = 48 + math.floor((sh - 48 - ch * sc) / 2)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(cv, ox, oy, 0, sc, sc)
    Hud.drawBroadcast(m, fonts, 48)
    love.graphics.setColor(0, 0, 0, 0.65)
    love.graphics.rectangle("fill", sw/2 - 260, sh - 42, 520, 26, 6, 6)
    love.graphics.setFont(fonts.s)
    love.graphics.setColor(1, 0.92, 0.25, 1)
    love.graphics.printf("M: Team Management   H/A: clubs   C: cycle active player   +/-: score", sw/2 - 260, sh - 37, 520, "center")
  end
end

local function drawTrainingTab(sw, sh)
  if not s.trainMatch then setupTraining() end
  local m = s.trainMatch
  local mode = TRAIN_MODES[s.trainIdx]
  local sc = 2
  local ox = math.floor(sw / 2 - s.trainCamX * sc)
  local oy = math.floor(48 + (sh - 48) / 2 - s.trainCamY * sc)

  love.graphics.setScissor(0, 48, sw, sh - 48)
  love.graphics.setColor(0.06, 0.08, 0.13, 1)
  love.graphics.rectangle("fill", 0, 48, sw, sh - 48)
  love.graphics.push()
  love.graphics.translate(ox, oy)
  love.graphics.scale(sc, sc)
  Render.drawWorld(m, s.drillActors, m.time)
  -- Aim target reticle for Penalty Kick training (Free Kick & Corner use Render.drawWorld 2-segment UI!)
  if mode.id == "penalty" and not s.trainShotTaken then
    local ty = Match.H/2 + s.trainAimY * (Match.GOAL_HALF - 4)
    love.graphics.setColor(1, 0.92, 0.25, 0.9)
    love.graphics.circle("line", Match.W, ty - 10, 6)
    love.graphics.line(Match.W - 9, ty - 10, Match.W + 9, ty - 10)
    love.graphics.line(Match.W, ty - 19, Match.W, ty - 1)
    if s.trainCharge > 0 then
      love.graphics.setColor(0, 0, 0, 0.7); love.graphics.rectangle("fill", m.ball.x - 14, m.ball.y + 10, 28, 5)
      love.graphics.setColor(1, 1 - s.trainCharge*0.8, 0.1, 1); love.graphics.rectangle("fill", m.ball.x - 13, m.ball.y + 11, 26*s.trainCharge, 3)
    end
  end
  love.graphics.pop()
  love.graphics.setScissor()

  -- Live TV Broadcast HUD + Training Mode info pill
  Hud.drawBroadcast(m, fonts, 48)
  love.graphics.setColor(0, 0, 0, 0.78)
  love.graphics.rectangle("fill", sw/2 - 250, 56, 500, 52, 8, 8)
  love.graphics.setFont(fonts.m)
  love.graphics.setColor(1, 0.92, 0.25, 1)
  local title = ("%d/%d  %s"):format(s.trainIdx, #TRAIN_MODES, mode.name)
  if mode.id == "fk" or mode.id == "fk_wide" or mode.id == "corner" or mode.id == "penalty" then
    title = title .. ("   (%d / %d)"):format(s.trainScore, s.trainTries)
  end
  love.graphics.printf(title, sw/2 - 244, 60, 488, "center")
  love.graphics.setFont(fonts.xs or fonts.s)
  local sp = (m.phase == "setpiece") and m.setpiece or nil
  if mode.id == "aerial" and m.ctrl then
    local evA = m:evaluateAerial(m.ctrl, "shoot")
    local diag = ("STATE:%s  Z:%.0f  DIST:%.0f  ELIG:%s (%s)  |  A:BICYCLE/HDR  S:HDR PASS  R:RE-TOSS"):format(
      tostring(m.ctrl.state):upper(), m.ball.z or 0, evA.dist or 0,
      evA.eligible and evA.kind:upper() or "NO", evA.reason or "-")
    love.graphics.setColor(evA.eligible and { 0.25, 0.98, 0.58, 1 } or { 1, 0.85, 0.30, 1 })
    love.graphics.printf(diag, sw/2 - 244, 88, 488, "center")
  elseif sp and sp.stage then
    local stepTxt, col = "1/3 AIM DIRECTION (Arrows)  ·  TAP A TO LOCK AIM", { 1, 0.92, 0.25, 1 }
    if sp.stage == "power" then
      stepTxt = ("2/3 POWER GAUGE (%d%%)  ·  TAP A TO LOCK POWER"):format(math.floor((sp.power or 0) * 100 + 0.5))
      col = { 0.22, 0.94, 1, 1 }
    elseif sp.stage == "place" then
      stepTxt = "3/3 FINAL PLACEMENT (Arrows = Curl/Height)  ·  TAP A TO KICK"
      col = { 0.25, 0.98, 0.60, 1 }
    end
    love.graphics.setColor(col)
    love.graphics.printf(stepTxt, sw/2 - 244, 88, 488, "center")
  else
    love.graphics.setColor(0.86, 0.92, 1, 0.95)
    local diffName = Match.DIFFICULTIES[Match.DIFF_KEYS[s.trainDiffIdx]].name:upper()
    love.graphics.printf("M: next mode   R: reset   G: difficulty (" .. diffName .. ")   Arrows + S/D/A/X (Ctrl+S/A)", sw/2 - 244, 88, 488, "center")
  end
end

function Dev.draw()
  if not s.ready then Dev.init() end
  local sw, sh = love.graphics.getDimensions()
  love.graphics.clear(0.08, 0.1, 0.15)
  if s.tab == 1 then drawPlayersTab(sw, sh)
  elseif s.tab == 2 then drawStadiumTab(sw, sh)
  elseif s.tab == 3 then drawBallTab(sw, sh)
  elseif s.tab == 4 then drawDrillsTab(sw, sh)
  elseif s.tab == 5 then drawHudMgmtTab(sw, sh)
  elseif s.tab == 6 then drawTrainingTab(sw, sh)
  else
    ensureDrillActors()
    if not s.fkTester then s.fkTester = FKTester.new() end
    FKTester.draw(s.fkTester, sw, sh, fonts, s.drillActors)
  end
  drawHeader(sw)
end

function Dev.keypressed(k)
  if not s.ready then Dev.init() end
  if k == "1" then s.tab = 1; return true
  elseif k == "2" then s.tab = 2; return true
  elseif k == "3" then s.tab = 3; return true
  elseif k == "4" then s.tab = 4; setupDrill(); return true
  elseif k == "5" then s.tab = 5; return true
  elseif k == "6" then s.tab = 6; setupTraining(); return true
  elseif k == "7" then s.tab = 7; if not s.fkTester then s.fkTester = FKTester.new() end; return true
  elseif k == "tab" then s.tab = s.tab % #TABS + 1; if s.tab == 4 then setupDrill() elseif s.tab == 6 then setupTraining() elseif s.tab == 7 and not s.fkTester then s.fkTester = FKTester.new() end; return true end

  if s.tab == 1 then
    local meta = s.actor.meta[s.anims[s.animIdx]]
    if k == "right" then s.animIdx = s.animIdx % #s.anims + 1; s.t, s.frame = 0, 1
    elseif k == "left" then s.animIdx = (s.animIdx - 2) % #s.anims + 1; s.t, s.frame = 0, 1
    elseif k == "down" then s.teamIdx = s.teamIdx % #Teams + 1; loadActor()
    elseif k == "up" then s.teamIdx = (s.teamIdx - 2) % #Teams + 1; loadActor()
    elseif k == "g" then s.isGK = not s.isGK; loadActor()
    elseif k == "v" then s.viewIdx = s.viewIdx % #VIEWS + 1
    elseif k == "space" then s.paused = not s.paused
    elseif k == "]" or k == "." then s.paused = true; s.frame = s.frame % meta.n + 1
    elseif k == "[" or k == "," then s.paused = true; s.frame = (s.frame - 2) % meta.n + 1
    elseif k == "=" or k == "+" then s.speedIdx = math.min(#SPEEDS, s.speedIdx + 1)
    elseif k == "-" then s.speedIdx = math.max(1, s.speedIdx - 1)
    elseif k == "h" then s.showAnchors = not s.showAnchors
    end
  elseif s.tab == 2 then
    if k == "t" then s.themeIdx = s.themeIdx % #Stadium.themes + 1; rebuildStadium()
    elseif k == "h" then s.homeIdx = s.homeIdx % #Teams + 1; rebuildStadium()
    elseif k == "a" then s.awayIdx = s.awayIdx % #Teams + 1; rebuildStadium()
    elseif k == "c" then s.stadMatch.confettiSeq = (s.stadMatch.confettiSeq or 0) + 1
    elseif k == "f" then s.fitAll = not s.fitAll
    elseif k == "=" or k == "+" then s.fitAll = false; s.zoom = math.min(4.0, s.zoom + 0.5)
    elseif k == "-" then s.fitAll = false; s.zoom = math.max(0.5, s.zoom - 0.5)
    elseif k == "r" then s.camX, s.camY, s.zoom, s.fitAll = Match.W / 2, Match.H / 2, 1.5, true
    end
  elseif s.tab == 3 then
    if k == "r" then resetBall(Match.W - 110, Match.H / 2, 0, 0, 0, 0, "Reset to penalty area.")
    elseif k == "up" then s.loft = math.min(260, s.loft + 20)
    elseif k == "down" then s.loft = math.max(0, s.loft - 20)
    elseif k == "p" then
      resetBall(Match.W - 120, Match.H / 2 - Match.GOAL_HALF, 4, 340, 0, 20, "Preset: shot aimed at TOP-RIGHT POST!")
    elseif k == "b" then
      resetBall(Match.W - 110, Match.H / 2, 12, 340, 0, 148, "Preset: shot aimed dead-on at CROSSBAR!")
    elseif k == "u" then
      resetBall(Match.W - 110, Match.H / 2, 6, 340, 0, 150, "Preset: BAR-DOWN shot (underside of crossbar)!")
    elseif k == "g" then
      resetBall(Match.W - 130, Match.H / 2 - 12, 4, 380, 16, 48, "Preset: rifle into the 3D NET + home confetti!")
    elseif k == "d" then
      resetBall(Match.W - 140, Match.H / 2, 75, 45, 0, 0, "Preset: high drop bounce test!")
    end
  elseif s.tab == 4 then
    if k == "right" then s.drillIdx = s.drillIdx % #DRILLS + 1; setupDrill()
    elseif k == "left" then s.drillIdx = (s.drillIdx - 2) % #DRILLS + 1; setupDrill()
    elseif k == "space" or k == "r" then setupDrill()
    elseif k == "p" then s.drillPaused = not s.drillPaused
    elseif k == "=" or k == "+" then s.drillSpeedIdx = math.min(#SPEEDS, s.drillSpeedIdx + 1)
    elseif k == "-" then s.drillSpeedIdx = math.max(1, s.drillSpeedIdx - 1)
    elseif k == "z" then s.drillZoom = (s.drillZoom == 2) and 3 or 2
    end
  elseif s.tab == 5 then
    if k == "m" then
      s.hudMode = (s.hudMode == "broadcast") and "mgmt" or "broadcast"
      Hud.mgmtReset()
    elseif s.hudMode == "mgmt" then
      if k == "h" then s.hudHome = s.hudHome % #Teams + 1; rebuildHudMatch()
      else Hud.mgmtKey(k, Teams[s.hudHome], s.hudMatch) end
    else
      if k == "h" then s.hudHome = s.hudHome % #Teams + 1; rebuildHudMatch()
      elseif k == "a" then s.hudAway = s.hudAway % #Teams + 1; rebuildHudMatch()
      elseif k == "c" then
        local nxt = (s.hudMatch.ctrl.slot % Match.TEAM_SIZE) + 1
        s.hudMatch.ctrl = s.hudMatch:get(1, nxt)
      elseif k == "=" or k == "+" then s.hudMatch.score[1] = s.hudMatch.score[1] + 1
      elseif k == "-" then s.hudMatch.score[2] = s.hudMatch.score[2] + 1
      end
    end
  elseif s.tab == 6 then
    if k == "m" then s.trainIdx = s.trainIdx % #TRAIN_MODES + 1; s.trainScore, s.trainTries = 0, 0; setupTraining()
    elseif k == "r" then setupTraining()
    elseif k == "g" then
      s.trainDiffIdx = s.trainDiffIdx % #Match.DIFF_KEYS + 1
      if s.trainMatch then s.trainMatch.difficulty = Match.DIFF_KEYS[s.trainDiffIdx] end
    elseif k == "s" then s.trainEv.pass = true
    elseif k == "d" then s.trainEv.lob = true
    elseif k == "a" then s.trainEv.shootPressed = true
    elseif k == "x" then s.trainEv.through = true
    elseif k == "q" or k == "c" then s.trainEv.switch = true
    elseif k == "space" then s.trainEv.power = true
    end
  elseif s.tab == 7 then
    if not s.fkTester then s.fkTester = FKTester.new() end
    FKTester.keypressed(s.fkTester, k)
  end
  return true
end

function Dev.keyreleased(k)
  if s.tab == 6 and k == "a" then
    s.trainEv.shootUp = true
  elseif s.tab == 7 and s.fkTester then
    FKTester.keyreleased(s.fkTester, k)
  end
end

function Dev.mousepressed(x, y, btn)
  if btn ~= 1 then return end
  -- Clickable/tappable header tabs so mobile & desktop can switch directly to [7] FK TESTER
  if y < 48 then
    for i = 1, #TABS do
      local tx = 112 + (i - 1) * 124
      if x >= tx and x <= tx + 118 and y >= 8 and y <= 40 then
        s.tab = i
        if i == 4 then setupDrill() elseif i == 6 then setupTraining() elseif i == 7 and not s.fkTester then s.fkTester = FKTester.new() end
        return
      end
    end
    return
  end
  if s.tab == 7 then
    if not s.fkTester then s.fkTester = FKTester.new() end
    FKTester.pointerPressed(s.fkTester, x, y)
    return
  end
  if s.tab ~= 3 then return end
  local sc, ox, oy = ballScreenTransform(love.graphics.getDimensions())
  local wx, wy = (x - ox) / sc, (y - oy) / sc
  s.drag = { x = wx, y = wy }
end

function Dev.mousemoved(x, y)
  if s.tab == 7 and s.fkTester then
    FKTester.pointerMoved(s.fkTester, x, y)
  end
end

function Dev.touchpressed(id, x, y)
  if y < 48 then Dev.mousepressed(x, y, 1); return end
  if s.tab == 7 then
    if not s.fkTester then s.fkTester = FKTester.new() end
    if FKTester.pointerPressed(s.fkTester, x, y) then return end
    if s.fkTester.mode == "test" and Touch.enabled then Touch.touchpressed(id, x, y) end
  end
end

function Dev.touchmoved(id, x, y)
  if s.tab == 7 and s.fkTester then
    if FKTester.pointerMoved(s.fkTester, x, y) then return end
    if s.fkTester.mode == "test" and Touch.enabled then Touch.touchmoved(id, x, y) end
  end
end

function Dev.touchreleased(id)
  if s.tab == 7 and s.fkTester then
    FKTester.pointerReleased(s.fkTester)
    if Touch.enabled then Touch.touchreleased(id) end
  end
end

function Dev.mousereleased(x, y, btn)
  if s.tab == 7 and s.fkTester then FKTester.pointerReleased(s.fkTester); return end
  if s.tab ~= 3 or btn ~= 1 or not s.drag then return end
  local sc, ox, oy = ballScreenTransform(love.graphics.getDimensions())
  local wx, wy = (x - ox) / sc, (y - oy) / sc
  local dx, dy = s.drag.x - wx, s.drag.y - wy
  s.drag = nil
  local m = s.ballMatch
  if m.phase ~= "play" then resetBall(m.ball.x, m.ball.y) end
  local b = m.ball
  b.vx, b.vy, b.vz = dx * 3.2, dy * 3.2, s.loft
  s.trail = {}
  s.ballStatus = ("Launched! vx=%.0f vy=%.0f vz=%.0f"):format(b.vx, b.vy, b.vz)
end

return Dev
