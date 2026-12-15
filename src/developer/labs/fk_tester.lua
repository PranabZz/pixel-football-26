-- game/fk_tester.lua — Developer-Only Manual Free-Kick Position Tester.
-- Isolated from match stats, tournaments, leagues & saves.
-- Uses the EXACT real Match:startSetPiece / AI.setupFreeKick / AI.updateFreeKickMovement code.
local Match   = require("src.gameplay.match.match")
local AI      = require("src.ai.core.player_ai")
local Teams   = require("src.data.nations").all() -- national teams
local Stadium = require("src.presentation.stadium.stadium")
local Render  = require("src.presentation.rendering.render")
local Touch   = require("src.input.mobile.touch")

local FKT = {}

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

-- Quick test presets (computed dynamically for either attacking direction!)
FKT.PRESETS = {
  { id = "central_close", name = "CENTRAL CLOSE" },
  { id = "central_long",  name = "CENTRAL LONG" },
  { id = "left_wing",     name = "LEFT WING" },
  { id = "right_wing",    name = "RIGHT WING" },
  { id = "left_box",      name = "LEFT BOX EDGE" },
  { id = "right_box",     name = "RIGHT BOX EDGE" },
}

-- Clamp & validate world coordinates so direct FKs are never placed inside opponent's penalty box
function FKT.validateCoord(wx, wy, atkDir, indirect)
  local W, H = Match.W, Match.H
  wx = clamp(wx, 20, W - 20)
  wy = clamp(wy, 20, H - 20)
  if not indirect then
    local inOppBoxX = (atkDir > 0 and wx > W - Match.PEN_W) or (atkDir < 0 and wx < Match.PEN_W)
    if inOppBoxX and math.abs(wy - H / 2) < Match.PEN_HALF then
      -- Push just outside the penalty box edge (nearest valid direct free-kick spot)
      if atkDir > 0 then wx = W - Match.PEN_W - 8 else wx = Match.PEN_W + 8 end
    end
  end
  return math.floor(wx + 0.5), math.floor(wy + 0.5)
end

function FKT.presetCoord(presetId, atkDir)
  local W, H = Match.W, Match.H
  local gx = (atkDir > 0) and W or 0
  if presetId == "central_close" then
    return gx - atkDir * 205, H / 2 + 22
  elseif presetId == "central_long" then
    return W * 0.5 - atkDir * 55, H / 2
  elseif presetId == "left_wing" then
    return gx - atkDir * 215, 58
  elseif presetId == "right_wing" then
    return gx - atkDir * 215, H - 58
  elseif presetId == "left_box" then
    return gx - atkDir * 164, H / 2 - 118
  elseif presetId == "right_box" then
    return gx - atkDir * 164, H / 2 + 118
  end
  return gx - atkDir * 205, H / 2
end

function FKT.new()
  local self = {
    mode = "pick",       -- "pick" | "test"
    team = 1,            -- 1 (home) or 2 (away) takes the FK
    attackRight = true,  -- true => taker attacks right (x=W); false => attacks left (x=0)
    indirect = false,
    debugOn = true,
    ballX = Match.W - 205,
    ballY = Match.H / 2 + 22,
    presetId = "central_close",
    match = nil,
    camX = Match.W - 205,
    camY = Match.H / 2,
    dragging = false,
    ev = {},
    buttons = {},
    pitchRect = nil,
    trajDebug = true,
    actualTrail = {},
    lastPred = nil,
  }
  return self
end

function FKT.atkDir(st)
  return st.attackRight and 1 or -1
end

function FKT.setLocation(st, wx, wy, presetId)
  st.ballX, st.ballY = FKT.validateCoord(wx, wy, FKT.atkDir(st), st.indirect)
  st.presetId = presetId or "custom"
end

function FKT.applyPreset(st, presetId)
  local px, py = FKT.presetCoord(presetId, FKT.atkDir(st))
  FKT.setLocation(st, px, py, presetId)
end

-- Build/reset a live isolated Match and run the EXACT real free-kick setup!
function FKT.startTest(st, buildStatic)
  local humans = (st.team == 1) and 1 or 0
  local m = Match.new(Teams[1], Teams[2], { humans = humans, half = 300, kickoff = st.team, powerups = false })
  -- Configure swapEnds so the selected team attacks in the chosen direction!
  local baseDir = (st.team == 1) and 1 or -1
  local wantDir = st.attackRight and 1 or -1
  m.swapEnds = (baseDir ~= wantDir)
  if buildStatic ~= false and love and love.graphics then
    Stadium.build(m, 1)
  end
  local bx, by = FKT.validateCoord(st.ballX, st.ballY, wantDir, st.indirect)
  st.ballX, st.ballY = bx, by
  m:startSetPiece("freekick", st.team, bx, by, nil, st.indirect)
  st.match = m
  st.mode = "test"
  st.camX, st.camY = bx, by
  st.ev = {}
  st.actualTrail = {}
  st.lastPred = nil
  return m
end

-- Fire a quick repeatable test shot from the exact current FK position (over_wall / curl_left / curl_right / low_driven)
function FKT.fireTestShot(st, shotKind)
  local m = st.match
  if not m or m.phase ~= "setpiece" or not m.setpiece then
    m = FKT.startTest(st)
  end
  local sp = m.setpiece
  if not sp then return end
  local pw, px, py = 0.65, 0, -0.35
  if shotKind == "over_wall" then
    pw, px, py = 0.66, 0, -0.40
  elseif shotKind == "curl_left" then
    pw, px, py = 0.72, -0.85, -0.15
    -- Aim slightly outside left of wall so curve bends back toward goal
    local baseAng = math.atan2(sp.aimY or 0, sp.aimX or 1) - 0.14
    sp.aimX, sp.aimY = math.cos(baseAng), math.sin(baseAng)
  elseif shotKind == "curl_right" then
    pw, px, py = 0.72, 0.85, -0.15
    local baseAng = math.atan2(sp.aimY or 0, sp.aimX or 1) + 0.14
    sp.aimX, sp.aimY = math.cos(baseAng), math.sin(baseAng)
  elseif shotKind == "low_driven" then
    pw, px, py = 0.82, 0, 0.90
  end
  st.lastPred = m:predictFreeKick(sp, pw, px, py)
  st.actualTrail = {}
  local fx, fy, spd, vz, spin = m:freeKickParams(sp, pw, px, py)
  m:executeSetPiece(fx, fy, spd, vz, nil, spin)
end

-- Preview analysis without starting a full match (for picker HUD)
function FKT.previewAnalysis(st)
  local m = st.match or Match.new(Teams[1], Teams[2], { humans = 1, half = 300, kickoff = 1, powerups = false })
  local baseDir = (st.team == 1) and 1 or -1
  local wantDir = st.attackRight and 1 or -1
  m.swapEnds = (baseDir ~= wantDir)
  return AI.analyzeFreeKick(m, st.team, st.ballX, st.ballY, st.indirect)
end

-- Convert screen (sx, sy) to world (wx, wy) inside picker pitch rectangle
function FKT.screenToPitch(st, sx, sy)
  local r = st.pitchRect
  if not r then return nil, nil end
  if sx < r.x or sx > r.x + r.w or sy < r.y or sy > r.y + r.h then return nil, nil end
  local wx = ((sx - r.x) / r.w) * Match.W
  local wy = ((sy - r.y) / r.h) * Match.H
  return wx, wy
end

function FKT.update(st, dt, keysDown)
  if st.mode ~= "test" or not st.match then return end
  local m = st.match
  local down = keysDown or function(k) return love and love.keyboard and love.keyboard.isDown(k) end
  local mx = (down("right") and 1 or 0) - (down("left") and 1 or 0)
  local my = (down("down") and 1 or 0) - (down("up") and 1 or 0)

  -- Merge mobile touch joystick/buttons if enabled
  if Touch.enabled then
    local ti = Touch.consumeInput(dt)
    if ti then
      if math.abs(ti.mx or 0) > 0.05 or math.abs(ti.my or 0) > 0.05 then mx, my = ti.mx, ti.my end
      if ti.shootPressed then st.ev.shootPressed = true end
      if ti.shootUp then st.ev.shootUp = true end
      if ti.pass then st.ev.pass = true end
      if ti.lob then st.ev.lob = true end
      if ti.through then st.ev.through = true end
    end
  end

  local input = {
    mx = mx, my = my,
    ctrl = down("lctrl") or down("rctrl"),
    sprint = down("lshift") or down("rshift"),
    shootDown = down("a") or st.ev.shootPressed,
    shootPressed = st.ev.shootPressed,
    shootUp = st.ev.shootUp,
    pass = st.ev.pass, lob = st.ev.lob, through = st.ev.through,
  }
  st.ev = {}
  local prevPhase = m.phase
  if prevPhase == "setpiece" and m.setpiece and m.setpiece.kind == "freekick" then
    local sp = m.setpiece
    local pw = sp.lockedPower or (sp.stage == "power" and sp.power) or 0.65
    st.lastPred = m:predictFreeKick(sp, pw, sp.placeX or 0, sp.placeY or 0)
  end
  m:update(dt, input)
  if m.phase == "play" or m.phase == "goal" then
    local b = m.ball
    if math.abs(b.vx) + math.abs(b.vy) + math.abs(b.vz) > 8 then
      st.actualTrail[#st.actualTrail + 1] = { x = b.x, y = b.y, z = b.z }
      if #st.actualTrail > 90 then table.remove(st.actualTrail, 1) end
    end
  end

  -- Smooth camera tracking
  local tx, ty = m.ball.x, m.ball.y
  if m.phase == "setpiece" and m.setpiece and m.setpiece.stage == "place" then
    local sp = m.setpiece
    local reach = 45 + (sp.lockedPower or 0.65) * 65
    tx, ty = sp.x + (sp.aimX or 1) * reach, sp.y + (sp.aimY or 0) * reach
  end
  st.camX = st.camX + (tx - st.camX) * math.min(1, dt * 6)
  st.camY = st.camY + (ty - st.camY) * math.min(1, dt * 6)
end

-- Register a clickable/tappable button for both desktop mouse and mobile touch
local function addBtn(st, x, y, w, h, label, active, col, onTap)
  st.buttons[#st.buttons + 1] = { x = x, y = y, w = w, h = h, label = label, active = active, col = col, onTap = onTap }
end

local function drawButtons(st, font)
  love.graphics.setFont(font)
  for _, b in ipairs(st.buttons) do
    local bg = b.col or (b.active and { 0.14, 0.48, 0.78, 0.95 } or { 0.12, 0.16, 0.24, 0.92 })
    local bd = b.active and { 0.30, 0.95, 1.0, 1 } or { 0.45, 0.56, 0.72, 0.9 }
    love.graphics.setColor(bg)
    love.graphics.rectangle("fill", b.x, b.y, b.w, b.h, 5, 5)
    love.graphics.setColor(bd)
    love.graphics.rectangle("line", b.x, b.y, b.w, b.h, 5, 5)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.printf(b.label, b.x + 2, b.y + math.floor((b.h - font:getHeight()) / 2), b.w - 4, "center")
  end
end

-- Draw developer-only debug overlays in world space while testing a live free kick!
local function drawDebugWorld(m, font, st)
  local sp = m.setpiece
  local b = m.ball
  local gx = sp and m:oppGoalX(sp.team) or Match.W
  local H = Match.H

  -- 1. Ball position + 9.15m restart circle + ball-to-goal line
  love.graphics.setColor(1, 0.92, 0.20, 0.55)
  love.graphics.circle("line", b.x, b.y, 104)
  love.graphics.setColor(1, 0.45, 0.20, 0.55)
  love.graphics.line(b.x, b.y, gx, H / 2)
  love.graphics.circle("fill", gx, H / 2, 4)

  -- 1B. Trajectory Debug: Predicted path (cyan/red), Actual ball path (gold), Wall collision point (X)
  if st and st.trajDebug then
    if st.lastPred and st.lastPred.pts then
      local pr = st.lastPred
      local col = pr.hitWall and { 1, 0.25, 0.25, 0.85 } or { 0.20, 0.96, 1.0, 0.85 }
      love.graphics.setColor(col)
      for i = 2, #pr.pts do
        local p0, p1 = pr.pts[i - 1], pr.pts[i]
        love.graphics.line(p0.x, p0.y - p0.z, p1.x, p1.y - p1.z)
      end
      if pr.hitWall and pr.hitPt then
        local hx, hy = pr.hitPt.x, pr.hitPt.y - pr.hitPt.z
        love.graphics.setColor(1, 0.18, 0.18, 1)
        love.graphics.line(hx - 6, hy - 6, hx + 6, hy + 6)
        love.graphics.line(hx - 6, hy + 6, hx + 6, hy - 6)
      elseif pr.endPt then
        love.graphics.setColor(0.25, 0.98, 0.55, 0.95)
        love.graphics.circle("line", pr.endPt.x, pr.endPt.y - pr.endPt.z, 6)
      end
    end
    if st.actualTrail and #st.actualTrail >= 2 then
      love.graphics.setColor(1, 0.92, 0.20, 0.95)
      for i = 2, #st.actualTrail do
        local p0, p1 = st.actualTrail[i - 1], st.actualTrail[i]
        love.graphics.line(p0.x, p0.y - p0.z, p1.x, p1.y - p1.z)
      end
    end
  end

  -- 2. Wall alignment line & physical defender collision boundaries (DEF_BODY_R = 6.5px)
  if sp and sp.wall and #sp.wall >= 2 then
    love.graphics.setColor(1, 0.28, 0.28, 0.90)
    love.graphics.line(sp.wall[1].x, sp.wall[1].y, sp.wall[#sp.wall].x, sp.wall[#sp.wall].y)
  end
  for _, p in ipairs(m.players) do
    if not p.dismissed and p.role ~= "GK" and p.team ~= (sp and sp.team or 1) then
      love.graphics.setColor(1, 0.35, 0.25, 0.50)
      love.graphics.circle("line", p.x, p.y, Match.DEF_BODY_R or 6.5)
    end
  end

  local ROLE_SHORT = {
    wall = "WALL", gk = "GK", taker = "TKR", near_post = "NEAR", far_post = "FAR",
    penalty_spot = "PEN", central = "CEN", rebound = "REB", short_option = "SHRT",
    layoff = "LAY", runner = "RUN", rest_def = "REST", mark = "MRK",
    near_post_zonal = "ZN-N", far_post_zonal = "ZN-F", rebound_def = "ZN-R", counter = "CNT", cover = "COV",
  }

  -- 3. Assigned slots, player-to-slot distances, role tags & marking links
  if font then love.graphics.setFont(font) end
  for _, p in ipairs(m.players) do
    local fp = p.fkPlan
    if fp and not p.dismissed then
      local slotD = math.sqrt((p.x - fp.tx)^2 + (p.y - fp.ty)^2)
      -- Player spacing ring (20px diameter)
      love.graphics.setColor(1, 1, 1, 0.18)
      love.graphics.circle("line", p.x, p.y, 10)
      -- Player-to-assigned-slot line
      if slotD > 2 then
        love.graphics.setColor(0.85, 0.90, 1.0, 0.45)
        love.graphics.line(p.x, p.y, fp.tx, fp.ty)
      end

      if fp.role == "wall" then
        love.graphics.setColor(1, 0.30, 0.30, 0.95)
        love.graphics.rectangle("line", fp.tx - 7, fp.ty - 7, 14, 14)
      elseif fp.role == "gk" then
        love.graphics.setColor(0.25, 0.95, 1.0, 0.95)
        love.graphics.circle("line", fp.tx, fp.ty, 11)
        love.graphics.setColor(0.25, 0.95, 1.0, 0.35)
        love.graphics.line(p.x, p.y, b.x, b.y)
      elseif p.team == (sp and sp.team or 1) and fp.role ~= "taker" then
        love.graphics.setColor(0.25, 0.96, 0.55, 0.90)
        love.graphics.circle("line", fp.tx, fp.ty, 5)
        if math.abs(fp.runX - fp.tx) > 3 or math.abs(fp.runY - fp.ty) > 3 then
          love.graphics.line(fp.tx, fp.ty, fp.runX, fp.runY)
          love.graphics.circle("fill", fp.runX, fp.runY, 2.5)
        end
      elseif fp.markTarget then
        love.graphics.setColor(0.98, 0.25, 0.38, 0.85)
        love.graphics.line(p.x, p.y, fp.markTarget.x, fp.markTarget.y)
      else
        love.graphics.setColor(0.96, 0.72, 0.22, 0.75)
        love.graphics.circle("line", fp.tx, fp.ty, 4)
      end

      if font then
        local tag = ROLE_SHORT[fp.role] or fp.role
        love.graphics.setColor(0, 0, 0, 0.70)
        love.graphics.print(tag, math.floor(p.x) - 10, math.floor(p.y) - 24)
        love.graphics.setColor(1, 1, 1, 0.92)
        love.graphics.print(tag, math.floor(p.x) - 11, math.floor(p.y) - 25)
      end
    end
  end
end

function FKT.draw(st, sw, sh, fonts, actors)
  st.buttons = {}
  local topY = 52

  if st.mode == "pick" then
    -- Top control bar: Team, Attack Dir, Direct/Indirect, Debug, Start Test
    local bx = 14
    local bh = 30
    addBtn(st, bx, topY, 122, bh, "TEAM: " .. (st.team == 1 and "HOME (1)" or "AWAY (2)"), true, nil, function()
      st.team = (st.team == 1) and 2 or 1
    end); bx = bx + 128
    addBtn(st, bx, topY, 134, bh, "DIR: " .. (st.attackRight and "RIGHT ->" or "<- LEFT"), true, nil, function()
      st.attackRight = not st.attackRight
      if st.presetId ~= "custom" then FKT.applyPreset(st, st.presetId) end
    end); bx = bx + 140
    addBtn(st, bx, topY, 132, bh, st.indirect and "TYPE: INDIRECT" or "TYPE: DIRECT", st.indirect, nil, function()
      st.indirect = not st.indirect
      st.ballX, st.ballY = FKT.validateCoord(st.ballX, st.ballY, FKT.atkDir(st), st.indirect)
    end); bx = bx + 138
    addBtn(st, bx, topY, 112, bh, "DEBUG: " .. (st.debugOn and "ON" or "OFF"), st.debugOn, nil, function()
      st.debugOn = not st.debugOn
    end); bx = bx + 118
    addBtn(st, sw - 188, topY, 174, bh, "START FREE KICK TEST", true, { 0.12, 0.62, 0.32, 0.98 }, function()
      FKT.startTest(st)
    end)

    -- Preset bar (6 quick presets)
    local py = topY + 36
    local pw = math.floor((sw - 28 - 5 * 6) / #FKT.PRESETS)
    for i, pr in ipairs(FKT.PRESETS) do
      local px = 14 + (i - 1) * (pw + 6)
      addBtn(st, px, py, pw, 26, pr.name, st.presetId == pr.id, nil, function()
        FKT.applyPreset(st, pr.id)
      end)
    end

    -- Pitch viewport (full world pitch 1120 x 660, click/tap/drag anywhere!)
    local availY = py + 34
    local availH = sh - availY - 40
    local availW = sw - 36
    local sc = math.min(availW / Match.W, availH / Match.H)
    local rw, rh = math.floor(Match.W * sc), math.floor(Match.H * sc)
    local rx, ry = math.floor((sw - rw) / 2), math.floor(availY + (availH - rh) / 2)
    st.pitchRect = { x = rx, y = ry, w = rw, h = rh, sc = sc }

    -- Pitch turf stripes
    for i = 0, 9 do
      love.graphics.setColor((i % 2 == 0) and { 0.14, 0.44, 0.20, 1 } or { 0.16, 0.49, 0.23, 1 })
      love.graphics.rectangle("fill", rx + i * (rw / 10), ry, rw / 10 + 1, rh)
    end
    -- Pitch markings
    love.graphics.setColor(0.94, 0.98, 0.94, 0.90)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", rx, ry, rw, rh)
    love.graphics.line(rx + rw / 2, ry, rx + rw / 2, ry + rh)
    love.graphics.circle("line", rx + rw / 2, ry + rh / 2, 62 * sc)
    -- Penalty areas & goals
    local penW, penH = Match.PEN_W * sc, Match.PEN_HALF * 2 * sc
    love.graphics.rectangle("line", rx, ry + rh / 2 - penH / 2, penW, penH)
    love.graphics.rectangle("line", rx + rw - penW, ry + rh / 2 - penH / 2, penW, penH)
    local gH = Match.GOAL_HALF * 2 * sc
    love.graphics.setColor(1, 0.92, 0.25, 0.95)
    love.graphics.rectangle("fill", rx - 5, ry + rh / 2 - gH / 2, 5, gH)
    love.graphics.rectangle("fill", rx + rw, ry + rh / 2 - gH / 2, 5, gH)
    love.graphics.setLineWidth(1)

    -- Selected ball marker + goal vector + 9.15m ring
    local bxScr = rx + (st.ballX / Match.W) * rw
    local byScr = ry + (st.ballY / Match.H) * rh
    local atk = FKT.atkDir(st)
    local gxScr = (atk > 0) and (rx + rw) or rx
    local gyScr = ry + rh / 2
    love.graphics.setColor(1, 0.85, 0.20, 0.45)
    love.graphics.circle("line", bxScr, byScr, 104 * sc)
    love.graphics.setColor(0.25, 0.96, 1.0, 0.85)
    love.graphics.line(bxScr, byScr, gxScr, gyScr)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.circle("fill", bxScr, byScr, 6)
    love.graphics.setColor(0.95, 0.22, 0.22, 1)
    love.graphics.circle("line", bxScr, byScr, 9)

    -- Coordinate & tactical zone footer
    local an = FKT.previewAnalysis(st)
    love.graphics.setFont(fonts.s)
    love.graphics.setColor(0.94, 0.96, 1, 1)
    love.graphics.printf(
      ("WORLD COORD: X=%d, Y=%d   |   DIST: %dpx   |   ZONE: %s   |   WALL: %d   |   TAP/CLICK PITCH TO MOVE BALL"):format(
        st.ballX, st.ballY, math.floor(an.dGoal + 0.5), an.zone:upper(), an.wallCount),
      14, sh - 28, sw - 28, "center")

    drawButtons(st, fonts.xs or fonts.s)
  else
    -- LIVE TEST MODE: render real world + optional debug overlay + action buttons!
    local m = st.match
    local sc = 2
    local ox = math.floor(sw / 2 - st.camX * sc)
    local oy = math.floor(48 + (sh - 48) / 2 - st.camY * sc)
    love.graphics.setScissor(0, 48, sw, sh - 48)
    love.graphics.setColor(0.06, 0.08, 0.13, 1)
    love.graphics.rectangle("fill", 0, 48, sw, sh - 48)
    love.graphics.push()
    love.graphics.translate(ox, oy)
    love.graphics.scale(sc, sc)
    Render.drawWorld(m, actors, m.time)
    if st.debugOn then drawDebugWorld(m, fonts.xs or fonts.s, st) end
    love.graphics.pop()
    love.graphics.setScissor()

    -- Top action bar: Restart, Pick Location, Switch Team, Debug, Trajectory
    local bx = 14
    local bh = 26
    addBtn(st, bx, topY, 102, bh, "RESTART (R)", false, nil, function() FKT.startTest(st) end); bx = bx + 106
    addBtn(st, bx, topY, 118, bh, "PICK SPOT (L)", false, nil, function() st.mode = "pick" end); bx = bx + 122
    addBtn(st, bx, topY, 116, bh, "SWITCH (T)", false, nil, function()
      st.team = (st.team == 1) and 2 or 1
      FKT.startTest(st)
    end); bx = bx + 120
    addBtn(st, bx, topY, 96, bh, "DBG: " .. (st.debugOn and "ON" or "OFF"), st.debugOn, nil, function()
      st.debugOn = not st.debugOn
    end); bx = bx + 100
    addBtn(st, bx, topY, 104, bh, "TRAJ: " .. (st.trajDebug and "ON" or "OFF"), st.trajDebug, nil, function()
      st.trajDebug = not st.trajDebug
    end)

    -- Second row: Quick repeatable test shots from the exact same spot!
    local sy2 = topY + 30
    addBtn(st, 14,  sy2, 102, 24, "OVER WALL",  false, { 0.12, 0.45, 0.30, 0.92 }, function() FKT.fireTestShot(st, "over_wall") end)
    addBtn(st, 120, sy2, 96,  24, "CURL LEFT",  false, { 0.14, 0.38, 0.56, 0.92 }, function() FKT.fireTestShot(st, "curl_left") end)
    addBtn(st, 220, sy2, 100, 24, "CURL RIGHT", false, { 0.14, 0.38, 0.56, 0.92 }, function() FKT.fireTestShot(st, "curl_right") end)
    addBtn(st, 324, sy2, 102, 24, "LOW DRIVEN", false, { 0.50, 0.32, 0.14, 0.92 }, function() FKT.fireTestShot(st, "low_driven") end)

    -- Live status + trajectory clearance readout
    local sp = (m.phase == "setpiece") and m.setpiece or nil
    local pr = st.lastPred
    local clearTag = pr and (pr.hitWall and ("HITS WALL z=%.0f"):format(pr.wallZ or 0) or ("CLEARS WALL maxZ=%.0f"):format(pr.maxZ or 0)) or ""
    local statusTxt = ("Z=%.0f  %s"):format(m.ball.z or 0, clearTag)
    if sp and sp.stage and st.team == 1 then
      if sp.stage == "aim" then statusTxt = "1/3 AIM · " .. clearTag
      elseif sp.stage == "power" then statusTxt = ("2/3 PWR %d%% · %s"):format(math.floor((sp.power or 0) * 100 + 0.5), clearTag)
      elseif sp.stage == "place" then statusTxt = "3/3 PLACE · " .. clearTag end
    end
    love.graphics.setColor(0, 0, 0, 0.80)
    love.graphics.rectangle("fill", sw - 330, topY, 316, 26, 5, 5)
    love.graphics.setFont(fonts.xs or fonts.s)
    love.graphics.setColor((pr and pr.hitWall) and { 1, 0.35, 0.35, 1 } or { 0.30, 0.98, 0.60, 1 })
    love.graphics.printf(statusTxt, sw - 326, topY + 6, 308, "center")

    drawButtons(st, fonts.xs or fonts.s)
    if Touch.enabled then Touch.draw(sw, sh, m) end
  end
end

function FKT.pointerPressed(st, x, y)
  for _, b in ipairs(st.buttons) do
    if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
      if b.onTap then b.onTap() end
      return true
    end
  end
  if st.mode == "pick" then
    local wx, wy = FKT.screenToPitch(st, x, y)
    if wx then
      FKT.setLocation(st, wx, wy, "custom")
      st.dragging = true
      return true
    end
  end
  return false
end

function FKT.pointerMoved(st, x, y)
  if st.mode == "pick" and st.dragging then
    local wx, wy = FKT.screenToPitch(st, x, y)
    if wx then FKT.setLocation(st, wx, wy, "custom"); return true end
  end
  return false
end

function FKT.pointerReleased(st)
  st.dragging = false
end

function FKT.keypressed(st, k)
  if st.mode == "pick" then
    if k == "return" or k == "space" then FKT.startTest(st); return true
    elseif k == "t" then st.team = (st.team == 1) and 2 or 1; return true
    elseif k == "d" then st.attackRight = not st.attackRight; return true
    elseif k == "i" then st.indirect = not st.indirect; st.ballX, st.ballY = FKT.validateCoord(st.ballX, st.ballY, FKT.atkDir(st), st.indirect); return true
    elseif k == "v" then st.debugOn = not st.debugOn; return true
    end
  else
    if k == "r" then FKT.startTest(st); return true
    elseif k == "l" or k == "backspace" then st.mode = "pick"; return true
    elseif k == "t" then st.team = (st.team == 1) and 2 or 1; FKT.startTest(st); return true
    elseif k == "v" then st.debugOn = not st.debugOn; return true
    elseif k == "a" then st.ev.shootPressed = true; return true
    elseif k == "s" then st.ev.pass = true; return true
    elseif k == "d" then st.ev.lob = true; return true
    elseif k == "x" then st.ev.through = true; return true
    end
  end
  return false
end

function FKT.keyreleased(st, k)
  if st.mode == "test" and k == "a" then st.ev.shootUp = true end
end

return FKT
