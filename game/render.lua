-- Drawing of the LIVE parts of a match (players, ball, markers). Call inside the low-res canvas
-- with the camera already applied. The static stadium lives in game/stadium.lua.
local Match   = require("game.match")
local Stadium = require("game.stadium")
local Env     = require("game.environment")
local Color   = require("engine.color")
local Pix     = require("game.pixfont")
local R = { build = Stadium.build }
local OX, OY = Stadium.OX, Stadium.OY

---------------------------------------------------------------- entities (4-frame rolling ball)
local BALL_FRAMES = {
  { "..ddd..", ".dwwwd.", "dwwkwwd", "dwkkkwd", "dwwkwwd", ".dwwwd.", "..ddd.." },
  { "..ddd..", ".dwkwd.", "dwwwkwd", "dkwwwww", "dwwkwwd", ".dwwwd.", "..ddd.." },
  { "..ddd..", ".dwwwd.", "dkwwwkd", "dwwkwwd", "dwwkwwd", ".dkwkd.", "..ddd.." },
  { "..ddd..", ".dwkwd.", "dwkwwwd", "dwwwwkd", "dwwkwwd", ".dwwwd.", "..ddd.." },
}
local BCOL = { d = { 0.1, 0.1, 0.16 }, w = { 0.96, 0.96, 0.96 }, k = { 0.16, 0.16, 0.22 } }
local BCOL_WINTER = { d = { 0.12, 0.08, 0.06 }, w = { 1.00, 0.48, 0.06 }, k = { 0.18, 0.12, 0.10 } }

local function drawBall(b, highVis)
  -- Shadow shrinks & softens with height z for crisp 2.5D depth read
  local sScale = math.max(0.45, 1 - (b.z or 0) / 110)
  love.graphics.setColor(0, 0, 0, 0.34 * sScale)
  love.graphics.ellipse("fill", math.floor(b.x), math.floor(b.y), 4 * sScale, 2 * sScale)
  local handLift = (b.owner and b.owner.role == "GK" and b.owner.keeperHands) and 14 or 0
  local bx, by = math.floor(b.x) - 3, math.floor(b.y - (b.z or 0) - handLift) - 7
  local frame = BALL_FRAMES[math.floor(b.rot or 0) % #BALL_FRAMES + 1]
  local pal = highVis and BCOL_WINTER or BCOL
  for j, row in ipairs(frame) do for i = 1, #row do
    local ch = row:sub(i, i)
    if ch ~= "." then love.graphics.setColor(pal[ch]); love.graphics.rectangle("fill", bx + i - 1, by + j - 1, 1, 1) end
  end end
  love.graphics.setColor(1, 1, 1, 1)
end
R.drawBall = drawBall

-- Helper: check if (x, y) lies inside any rain puddle on the pitch
local function inPuddle(match, x, y)
  local puds = match.puddles
  if not puds then return false end
  for i = 1, #puds do
    local pu = puds[i]
    local dx, dy = (x - pu.x) / pu.rx, (y - pu.y) / pu.ry
    if dx * dx + dy * dy <= 1.0 then return true end
  end
  return false
end

-- Live pitch surface FX (drawn on top of turf, under players & ball):
-- 1) Rainy: pulsing puddle ripples + boot/ball water splash droplets
-- 2) Snow: persistent fading snow footprints & ball roll trails
local function drawSurfaceFX(match, dt, time)
  local wDef = Env.getWeather(match.weather)
  local w = wDef.kind or "sunny"
  if w == "rain" then
    local puds = match.puddles or {}
    -- Live raindrop ripple rings inside every puddle
    for i = 1, #puds do
      local pu = puds[i]
      for r = 0, 1 do
        local ph = (time * 1.45 + i * 0.37 + r * 0.5) % 1
        local rx = pu.x + math.sin(i * 5 + r * 3) * (pu.rx * 0.45)
        local ry = pu.y + math.cos(i * 7 + r * 2) * (pu.ry * 0.45)
        love.graphics.setColor(0.84, 0.94, 1.00, (1 - ph) * 0.45)
        love.graphics.ellipse("line", rx, ry, 1 + ph * 6, 0.5 + ph * 2.5)
      end
    end
    -- Spawn water splash droplets when players or ground ball cross puddles
    local sp = match._splashes
    if not sp then sp = {}; match._splashes = sp end
    if dt > 0 and #sp < 44 then
      local b = match.ball
      if b and (b.z or 0) < 2 and (b.vx * b.vx + b.vy * b.vy) > 900 and inPuddle(match, b.x, b.y) then
        if math.random() < 0.65 then
          sp[#sp + 1] = { x = b.x, y = b.y, z = 1, vx = (math.random() - 0.5) * 44, vy = (math.random() - 0.5) * 24, vz = 28 + math.random() * 26, age = 0, life = 0.38 }
        end
      end
      for _, p in ipairs(match.players or {}) do
        if #sp < 44 and ((p.vx or 0)^2 + (p.vy or 0)^2) > 400 and inPuddle(match, p.x, p.y) then
          if math.random() < 0.25 then
            sp[#sp + 1] = { x = p.x + (math.random() - 0.5) * 4, y = p.y, z = 1, vx = (math.random() - 0.5) * 34, vy = (math.random() - 0.5) * 18, vz = 22 + math.random() * 22, age = 0, life = 0.34 }
          end
        end
      end
    end
    -- Update & draw water splashes
    for i = #sp, 1, -1 do
      local d = sp[i]
      d.age = d.age + dt
      if d.age >= d.life then
        table.remove(sp, i)
      else
        d.x, d.y = d.x + d.vx * dt, d.y + d.vy * dt
        d.vz = d.vz - 160 * dt
        d.z = math.max(0, d.z + d.vz * dt)
        local a = (1 - d.age / d.life) * 0.85
        love.graphics.setColor(0.82, 0.94, 1.00, a)
        love.graphics.rectangle("fill", math.floor(d.x), math.floor(d.y - d.z), 2, 1)
      end
    end
  elseif w == "snow" then
    -- Persistent snow footprints & ball tracks (ring buffer, zero GC churn, fades over ~12s)
    local tracks = match._snowTracks
    if not tracks then tracks = { head = 0, list = {} }; match._snowTracks = tracks end
    local list = tracks.list
    local function addTrack(x, y, rad)
      tracks.head = (tracks.head % 140) + 1
      list[tracks.head] = { x = x, y = y, r = rad, t = time }
    end
    if dt > 0 then
      local b = match.ball
      if b and (b.z or 0) < 2 and (b.vx * b.vx + b.vy * b.vy) > 400 then
        if not match._lastBallTrack or (time - match._lastBallTrack) > 0.05 then
          match._lastBallTrack = time
          addTrack(b.x, b.y, 2.2)
        end
      end
      if not match._lastFootTrack or (time - match._lastFootTrack) > 0.14 then
        match._lastFootTrack = time
        for _, p in ipairs(match.players or {}) do
          if ((p.vx or 0)^2 + (p.vy or 0)^2) > 700 then
            addTrack(p.x + (math.random() - 0.5) * 3, p.y, (p.state == "slide") and 3.6 or 1.8)
          end
        end
      end
    end
    local scufCol = (match.venue == "basantapur") and { 0.44, 0.28, 0.22 } or { 0.26, 0.46, 0.30 }
    for i = 1, #list do
      local tr = list[i]
      local age = time - tr.t
      if age >= 0 and age < 12 then
        local a = (1 - age / 12) * 0.36
        love.graphics.setColor(scufCol[1], scufCol[2], scufCol[3], a)
        love.graphics.ellipse("fill", tr.x, tr.y, tr.r, tr.r * 0.55)
      end
    end
  end
  love.graphics.setColor(1, 1, 1, 1)
end

-- Living stadium animations: bouncing crowd, camera flashes, scrolling LED boards, waving flags!
local function drawStadiumLife(match, time)
  local W, H = Match.W, Match.H
  local venue = match.venue or "packed_stadium"
  local weather = match.weather or "sunny"
  local excited = (match.phase == "goal") or (match.ball and math.min(match.ball.x, W - match.ball.x) < 175)
  local windSpd = (weather == "rainy") and 11 or ((weather == "snow") and 8 or 5)

  -- 1) Animated fluttering corner flags at all 4 corners (all venues!)
  local corners = { {0, 0}, {W, 0}, {W, H}, {0, H} }
  for i, cp in ipairs(corners) do
    local wave = math.sin(time * windSpd + i * 1.7) * 2.2
    love.graphics.setColor(0.96, 0.22, 0.18, 1)
    love.graphics.polygon("fill", cp[1], cp[2] - 12, cp[1] + 6, cp[2] - 10 + wave, cp[1], cp[2] - 8)
  end

  -- 2) Mountain Ground: rippling colorful Nepali prayer flags in the mountain breeze
  if venue == "mountain" then
    local pCols = { {0.18,0.45,0.92,1}, {0.96,0.96,0.96,1}, {0.86,0.16,0.20,1}, {0.14,0.68,0.28,1}, {0.96,0.82,0.16,1} }
    for fx = -20, W + 16, 14 do
      local sag = math.floor(math.sin((fx % 140) / 140 * math.pi) * 4)
      local flutter = math.floor(math.sin(time * (windSpd + 2) + fx * 0.08) * 1.8)
      love.graphics.setColor(pCols[(math.floor(fx / 14) % #pCols) + 1])
      love.graphics.rectangle("fill", fx, -44 + sag + flutter, 9, 6)
    end
  end

  -- 3) Packed Stadium: scrolling LED boards, jumping front-row fans, waving flags & camera flashes!
  if venue == "packed_stadium" then
    local c1 = Color.hex(match.teams[1].home.jersey)
    local c2 = Color.hex(match.teams[2].home.jersey)
    local goalFlash = (match.phase == "goal") and (math.floor(time * 8) % 2 == 0)
    -- Animated LED shimmer along North & South advertising boards
    local shift = math.floor(time * (goalFlash and 90 or 32))
    for bx = -20, W + 10, 34 do
      local onTopGap = (bx + 34 >= W/2 - 118 and bx <= W/2 + 118)
      local seg = ((math.floor((bx + shift) / 34)) % 3)
      local col = goalFlash and { 1.00, 0.88, 0.20, 0.88 }
        or (seg == 0 and { c1[1], c1[2], c1[3], 0.72 } or (seg == 1 and { 0.12, 0.72, 0.96, 0.72 } or { c2[1], c2[2], c2[3], 0.72 }))
      love.graphics.setColor(col)
      love.graphics.rectangle("fill", bx + 2, H + 23, 28, 3)
      if not onTopGap then love.graphics.rectangle("fill", bx + 2, -26, 28, 3) end
    end

    -- Jumping/cheering animated front-row fans & waving club flags along North & South stands
    local bounceAmp = (match.phase == "goal") and 3.0 or (excited and 1.6 or 0.6)
    local bounceFreq = (match.phase == "goal") and 14 or (excited and 8 or 3.5)
    for fx = -60, W + 60, 18 do
      local isHome = (fx < W / 2)
      local fanCol = isHome and c1 or c2
      local hopN = math.floor(math.abs(math.sin(time * bounceFreq + fx * 0.13)) * bounceAmp)
      local hopS = math.floor(math.abs(math.sin(time * bounceFreq + fx * 0.17 + 1.2)) * bounceAmp)
      love.graphics.setColor(fanCol)
      love.graphics.rectangle("fill", fx, -43 - hopN, 3, 3)
      love.graphics.rectangle("fill", fx + 4, H + 39 - hopS, 3, 3)
      -- Waving supporter flags every 72px when excited or celebrating a goal!
      if (fx % 72 == 0) and (excited or match.phase == "intro") then
        local fw = math.sin(time * 12 + fx) * 3
        love.graphics.setColor(1, 1, 1, 0.85)
        love.graphics.line(fx + 1, -43 - hopN, fx + 1, -53 - hopN)
        love.graphics.setColor(fanCol)
        love.graphics.polygon("fill", fx + 1, -53 - hopN, fx + 9, -51 - hopN + fw, fx + 1, -47 - hopN)
      end
    end

    -- Twinkling stadium camera flashes across the stands
    local nFlashes = (match.phase == "goal" or match.phase == "intro") and 14 or 5
    for i = 1, nFlashes do
      local phase = (time * 2.6 + i * 1.37) % 1.4
      if phase < 0.14 then
        local fx = ((i * 197 + math.floor(time * 1.8) * 83) % (W + 120)) - 60
        local fy = (i % 2 == 0) and (-48 - ((i * 29) % 38)) or (H + 44 + ((i * 23) % 38))
        love.graphics.setColor(1, 1, 0.94, 0.95)
        love.graphics.rectangle("fill", fx, fy, 2, 2)
        love.graphics.setColor(1, 1, 0.90, 0.45)
        love.graphics.rectangle("fill", fx - 2, fy, 6, 1)
        love.graphics.rectangle("fill", fx, fy - 2, 1, 6)
      end
    end
  end
  love.graphics.setColor(1, 1, 1, 1)
end

-- Zero-allocation lightweight weather particles (2-depth rain + splashes, 2-depth snow + cold player breath)
local function drawWeatherFX(match, time)
  local wDef = Env.getWeather(match.weather)
  local w = wDef.kind or "sunny"
  local inten = wDef.intensity or 1
  if w == "sunny" then return end
  local W, H = Match.W, Match.H
  if w == "cloudy" then
    love.graphics.setColor(0.08, 0.11, 0.18, 0.10)
    love.graphics.rectangle("fill", -150, -150, W + 300, H + 300)
    love.graphics.setColor(1, 1, 1, 1)
    return
  end
  if w == "rain" then
    love.graphics.setColor(0.05, 0.10, 0.18, 0.08 + 0.08 * inten)
    love.graphics.rectangle("fill", -150, -150, W + 300, H + 300)
    local count = math.floor(65 + 55 * inten)
    for i = 1, count do
      local fast = (i % 3 == 0)
      local spd = fast and 480 or 370
      local rx = ((i * 73.1 + time * (fast and 160 or 120)) % (W + 180)) - 90
      local ry = ((i * 41.7 + time * spd) % (H + 140)) - 70
      love.graphics.setColor(0.76, 0.88, 1.00, (fast and 0.48 or 0.26) * (0.65 + 0.35 * inten))
      love.graphics.line(rx, ry, rx - (fast and 3.5 or 2.5), ry + (fast and 11 or 7))
      if i % 6 == 0 then
        local phase = (time * 4.5 + i) % 1
        love.graphics.setColor(0.82, 0.92, 1.00, (1 - phase) * 0.28 * inten)
        love.graphics.ellipse("line", rx, ry + 10, 1 + phase * 4.5, 0.5 + phase * 1.8)
      end
    end
  elseif w == "snow" then
    love.graphics.setColor(0.76, 0.87, 0.98, 0.05 + 0.04 * inten)
    love.graphics.rectangle("fill", -150, -150, W + 300, H + 300)
    for idx, p in ipairs(match.players or {}) do
      local bp = (time * 0.9 + idx * 0.37) % 1.7
      if bp < 0.60 then
        local a = (1 - bp / 0.60) * 0.36
        love.graphics.setColor(0.96, 0.99, 1.00, a)
        local bx = math.floor(p.x + (p.dirx or 1) * (4 + bp * 9))
        local by = math.floor(p.y - 16 - bp * 6)
        love.graphics.circle("fill", bx, by, 1.4 + bp * 2.4)
      end
    end
    local count = math.floor(55 + 60 * inten)
    for i = 1, count do
      local big = (i % 4 == 0)
      local sway = math.sin(time * (big and 1.8 or 1.3) + i * 0.9) * (big and 22 or 14)
      local sx = ((i * 89.3 + time * (big and 32 or 20) + sway) % (W + 180)) - 90
      local sy = ((i * 53.7 + time * (big and 72 or 48)) % (H + 140)) - 70
      local sz = big and 2 or 1
      love.graphics.setColor(0.97, 0.99, 1.00, big and 0.84 or 0.52)
      love.graphics.rectangle("fill", math.floor(sx), math.floor(sy), sz, sz)
    end
  end
  love.graphics.setColor(1, 1, 1, 1)
end

local function animOf(p, ball)
  local s = p.state
  if s == "run" then
    return (ball and ball.owner == p) and "dribble" or "run", p.anim
  elseif s == "idle" then return "idle", p.anim
  elseif s == "kick" then return (p.kickAnim or "kick"), p.t*1.6
  elseif s == "header" then return "header", p.t * 1.8
  elseif s == "bicycle" then return "bicycle", p.t * 1.5
  elseif s == "stand_tackle" then return "stand_tackle", p.t*1.5
  elseif s == "slide" then return "slide", p.t*1.5
  elseif s == "dive" then return "keeper_dive", p.t*1.2
  elseif s == "cele" then return (p.celeAnim or "celebrate"), p.t
  else return "sad", p.anim end
end

local function viewOf(p)
  local dx, dy = p.dirx, p.diry
  if p.state == "slide" or p.state == "stand_tackle" then dx, dy = p.sdx, p.sdy elseif p.state == "dive" then dx, dy = p.ddx, p.ddy end
  if math.abs(dx) >= math.abs(dy) * 0.95 then return (dx >= 0) and "right" or "left" end
  return (dy > 0) and "front" or "back"
end

---------------------------------------------------------------- home-team goal confetti
local function spawnHomeConfetti(match)
  local home = match.teams[1]
  local pal = {
    Color.hex(home.home.jersey),
    Color.hex(home.home.jersey2),
    { 1, 0.88, 0.16, 1 },
    { 0.98, 0.98, 1, 1 },
  }
  local list = match._confetti or {}
  local W, H = Match.W, Match.H
  for i = 1, 150 do
    local zone = i % 3
    local x, y, vx, vy
    if zone == 0 then
      -- North home stand erupting downward onto the pitch
      x = math.random(20, W - 20)
      y = math.random(-36, -12)
      vx = (math.random() - 0.5) * 70
      vy = 25 + math.random() * 65
    elseif zone == 1 then
      -- South home stand erupting upward onto the pitch
      x = math.random(20, W - 20)
      y = H + math.random(12, 36)
      vx = (math.random() - 0.5) * 70
      vy = -(25 + math.random() * 65)
    else
      -- Celebration burst around the scoring end / stands
      x = W - math.random(-15, 160)
      y = H/2 + (math.random() - 0.5) * 210
      vx = (math.random() - 0.5) * 90
      vy = (math.random() - 0.5) * 70
    end
    list[#list + 1] = {
      x = x, y = y, z = 12 + math.random() * 28,
      vx = vx, vy = vy, vz = 55 + math.random() * 115,
      col = pal[(i % #pal) + 1],
      phase = math.random() * 6.28,
      freq = 5 + math.random() * 6,
      life = 2.6 + math.random() * 1.4,
      age = 0,
    }
  end
  match._confetti = list
end

function R.drawConfetti(match, dt)
  if (match.confettiSeq or 0) > (match._confettiSeq or 0) then
    match._confettiSeq = match.confettiSeq
    spawnHomeConfetti(match)
  end
  local list = match._confetti
  if not list or #list == 0 then return end
  dt = math.min(dt or 0, 1/20)
  for i = #list, 1, -1 do
    local p = list[i]
    p.age = p.age + dt
    if p.age >= p.life then
      table.remove(list, i)
    else
      if p.z > 0 then
        local sway = math.sin(p.age * p.freq + p.phase) * 26
        p.x = p.x + (p.vx + sway) * dt
        p.y = p.y + p.vy * dt
        p.vx = p.vx * math.max(0, 1 - 1.5 * dt)
        p.vy = p.vy * math.max(0, 1 - 1.5 * dt)
        p.vz = math.max(-34, p.vz - 125 * dt) -- gentle flutter terminal velocity
        p.z = math.max(0, p.z + p.vz * dt)
      end
      local alpha = math.min(1, (p.life - p.age) * 1.6)
      local c = p.col
      love.graphics.setColor(c[1], c[2], c[3], alpha)
      local flip = (p.z > 0) and (math.floor(p.age * 10 + p.phase) % 2 == 0)
      local pw, ph = flip and 3 or 2, flip and 1 or 2
      love.graphics.rectangle("fill", math.floor(p.x), math.floor(p.y - p.z), pw, ph)
    end
  end
  love.graphics.setColor(1, 1, 1, 1)
end

function R.drawWorld(match, actors, time)
  local dt = match._lastRenderT and math.max(0, time - match._lastRenderT) or 0
  match._lastRenderT = time

  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(match.static, -OX, -OY)
  drawSurfaceFX(match, dt, time)
  drawStadiumLife(match, time)
  local venueDef = Env.getVenue(match.venue)
  local highVisBall = Env.getWeather(match.weather).highVisBall
  if venueDef.hasTunnel then
    local tx = math.floor(Match.W / 2)
    love.graphics.setColor(0.04, 0.05, 0.08, 1)
    love.graphics.rectangle("fill", tx - 26, -42, 52, 24)
    love.graphics.setColor(0.68, 0.14, 0.18, 0.92)
    love.graphics.rectangle("fill", tx - 20, -18, 40, 18)
    love.graphics.setColor(0.95, 0.85, 0.25, 0.85)
    love.graphics.rectangle("fill", tx - 20, -18, 2, 18)
    love.graphics.rectangle("fill", tx + 18, -18, 2, 18)
  end
  Stadium.drawGoalsBack(match.net)

  local highBall = (match.ball.z or 0) >= Match.GOAL_H
  local list = {}
  if not highBall then
    local held = match.ball.owner and match.ball.owner.role == "GK" and match.ball.owner.keeperHands
    list[#list+1] = { y = match.ball.y + (held and 1 or 0), ball = true }
  end
  for _, p in ipairs(match.players) do list[#list+1] = { y = p.y, p = p } end
  table.sort(list, function(a, b) return a.y < b.y end)
  for _, p in ipairs(match.players) do
    love.graphics.setColor(0, 0, 0, 0.28)
    love.graphics.ellipse("fill", math.floor(p.x), math.floor(p.y), 10, 4)
    if p == match.powerKicker and (match.powerKickCinematic or 0) > 0 then
      local pulse = 0.55 + 0.35 * math.sin((match.time or 0) * 24)
      local isSpin = (match.specialShotKind == "spinner")
      if isSpin then
        love.graphics.setColor(0.24, 0.90, 1.0, pulse)
        love.graphics.ellipse("line", math.floor(p.x), math.floor(p.y), 22, 9)
        love.graphics.setColor(0.80, 0.38, 1.0, pulse * 0.9)
        local ang = (match.time or 0) * 16
        for k = 0, 3 do
          local a = ang + k * (math.pi / 2)
          love.graphics.rectangle("fill", math.floor(p.x + math.cos(a) * 16) - 1, math.floor(p.y - 12 + math.sin(a) * 8) - 1, 3, 3)
        end
      else
        love.graphics.setColor(1, 0.72, 0.14, pulse)
        love.graphics.ellipse("line", math.floor(p.x), math.floor(p.y), 22, 9)
        love.graphics.setColor(1, 0.36, 0.16, pulse * 0.85)
        love.graphics.ellipse("line", math.floor(p.x), math.floor(p.y), 16, 6)
        love.graphics.setColor(1, 0.96, 0.56, pulse)
        love.graphics.rectangle("fill", math.floor(p.x) - 3, math.floor(p.y) - 40, 6, 3)
      end
    end
    if p.state == "frozen" then
      local pulse = 0.65 + 0.2 * math.sin((match.time or 0) * 7)
      love.graphics.setColor(0.40, 0.88, 1, pulse)
      love.graphics.circle("line", math.floor(p.x), math.floor(p.y) - 12, 13)
      love.graphics.setColor(0.72, 0.96, 1, 0.60)
      love.graphics.rectangle("fill", math.floor(p.x) - 9, math.floor(p.y) - 27, 18, 1)
      love.graphics.rectangle("fill", math.floor(p.x) - 9, math.floor(p.y) - 25, 18, 1)
    end
    -- Celebration ground FX: knee slide turf streaks & SIUUU landing shockwave!
    if p.state == "cele" and p.celeAnim == "celebrate_slide" then
      local sx = (p.dirx or 1) >= 0 and -1 or 1
      love.graphics.setColor(0.24, 0.62, 0.24, 0.75)
      love.graphics.rectangle("fill", math.floor(p.x + sx * 6), math.floor(p.y - 2), sx * 14, 2)
      love.graphics.rectangle("fill", math.floor(p.x + sx * 6), math.floor(p.y + 1), sx * 12, 2)
      love.graphics.setColor(0.88, 0.96, 0.85, 0.8)
      love.graphics.rectangle("fill", math.floor(p.x + sx * 10), math.floor(p.y - 4), 2, 2)
      love.graphics.rectangle("fill", math.floor(p.x + sx * 16), math.floor(p.y - 1), 2, 2)
    elseif p.state == "cele" and p.celeAnim == "celebrate_siuuu" and p.t >= 0.30 and p.t <= 0.78 then
      local k = (p.t - 0.30) / 0.48
      love.graphics.setColor(1, 0.94, 0.30, (1 - k) * 0.85)
      love.graphics.ellipse("line", math.floor(p.x), math.floor(p.y), 10 + k * 18, 4 + k * 7)
    end
    if match.powerupsEnabled and match.canPowerShot and match:canPowerShot(p) then
      love.graphics.setColor(1, 0.86, 0.16, 0.85)
      love.graphics.ellipse("line", math.floor(p.x), math.floor(p.y), 12, 5)
    end
  end
  -- Broadcast ground control ring + directional aim pointer under the controlled player
  if match.humans > 0 and match.ctrl and (match.phase == "play" or match.phase == "setpiece") then
    local cp = match.ctrl
    local cx, cy = math.floor(cp.x), math.floor(cp.y)
    love.graphics.setColor(1, 1, 1, 0.72)
    love.graphics.ellipse("line", cx, cy, 14, 6)
    -- Directional aim arrow outside the ring
    local ux, uy = cp.dirx, cp.diry
    local px, py = -uy, ux
    local tipX, tipY = cx + ux * 20, cy + uy * 10
    local baseX, baseY = cx + ux * 15, cy + uy * 7.5
    love.graphics.setColor(1, 1, 1, 0.88)
    love.graphics.polygon("fill", tipX, tipY, baseX + px*3.5, baseY + py*2.2, baseX - px*3.5, baseY - py*2.2)
  end
  -- Crisp retro white motion arc behind fast / lofted balls (blazing gold-crimson for POWER SHOT, electric cyan-violet spiral for SPINNER SHOT!)
  local b = match.ball
  match._ballTrail = match._ballTrail or {}
  local tr = match._ballTrail
  local bSpd = math.sqrt((b.vx or 0)^2 + (b.vy or 0)^2)
  local maxTrail = (b.specialShot == "spinner") and 18 or ((b.specialShot == "power") and 14 or 12)
  if not b.owner and (b.powerShot or bSpd > 210 or (b.z or 0) > 14) then
    tr[#tr + 1] = { x = b.x, y = b.y - (b.z or 0) - 3 }
    while #tr > maxTrail do table.remove(tr, 1) end
  elseif #tr > 0 then
    table.remove(tr, 1)
  end
  for i = 2, #tr do
    local k = i / #tr
    local a = k * (b.powerShot and 0.96 or 0.65)
    if b.specialShot == "spinner" then
      love.graphics.setColor(0.22 + (1 - k) * 0.62, 0.88 * k + 0.25, 1.0, a)
      love.graphics.setLineWidth(math.max(1, math.floor(k * 4)))
      love.graphics.line(tr[i - 1].x, tr[i - 1].y, tr[i].x, tr[i].y)
      -- Swirling spiral particles orbiting the curved ribbon!
      if i % 2 == 0 then
        local ang = time * 24 + i * 1.15
        local ox = math.cos(ang) * (2 + k * 5)
        local oy = math.sin(ang) * (2 + k * 4)
        love.graphics.setColor(0.88, 0.45, 1.0, a * 0.9)
        love.graphics.rectangle("fill", math.floor(tr[i].x + ox), math.floor(tr[i].y + oy), 2, 2)
      end
    elseif b.powerShot then
      love.graphics.setColor(1.0, 0.88 * k + 0.12, 0.14, a)
      love.graphics.setLineWidth(math.max(1, math.floor(k * 5)))
      love.graphics.line(tr[i - 1].x, tr[i - 1].y, tr[i].x, tr[i].y)
    else
      love.graphics.setColor(1, 1, 1, a)
      love.graphics.setLineWidth(math.max(1, math.floor(i / 4)))
      love.graphics.line(tr[i - 1].x, tr[i - 1].y, tr[i].x, tr[i].y)
    end
  end
  -- Extra anime speed lines around the ball for Power Shot & swirling halo for Spinner Shot
  if b.specialShot == "power" and not b.owner then
    local bx, by = math.floor(b.x), math.floor(b.y - (b.z or 0) - 3)
    local ux, uy = (bSpd > 1) and (b.vx / bSpd) or 1, (bSpd > 1) and (b.vy / bSpd) or 0
    local px, py = -uy, ux
    love.graphics.setColor(1, 0.95, 0.55, 0.90)
    love.graphics.setLineWidth(1)
    for _, off in ipairs({ -5, 5, -9, 9 }) do
      local sx = bx + px * off - ux * 6
      local sy = by + py * off - uy * 6
      love.graphics.line(sx, sy, sx - ux * 16, sy - uy * 16)
    end
  elseif b.specialShot == "spinner" and not b.owner then
    local bx, by = math.floor(b.x), math.floor(b.y - (b.z or 0) - 3)
    love.graphics.setColor(0.32, 0.95, 1.0, 0.88)
    love.graphics.circle("line", bx, by, 7 + math.sin(time * 28) * 1.5)
  end
  love.graphics.setLineWidth(1)
  for _, e in ipairs(list) do
    if e.ball then drawBall(match.ball, highVisBall)
    else
      local p = e.p
      local anim, t = animOf(p, match.ball)
      love.graphics.setColor(1, 1, 1, 1)
      actors[p.team][p.actorSlot or p.slot]:draw(anim, t, math.floor(p.x + 0.5), math.floor(p.y + 0.5), 1, viewOf(p))
      if (p.cardT or 0) > 0 then
        if p.cardRed then love.graphics.setColor(0.92, 0.12, 0.14, 1)
        else love.graphics.setColor(1, 0.86, 0.12, 1) end
        love.graphics.rectangle("fill", math.floor(p.x) + 6, math.floor(p.y) - 34, 5, 7)
        love.graphics.setColor(1, 1, 1, 1)
      end
      if match.humans > 0 and p == match.ctrl and (match.phase == "play" or match.phase == "setpiece") then   -- who you control
        local bob = math.floor(math.sin(time*8) * 1.5)
        love.graphics.setColor(1, 0.9, 0.2, 1)
        local ax, ay = math.floor(p.x), math.floor(p.y) - 36 + bob
        love.graphics.polygon("fill", ax - 4, ay - 3, ax + 4, ay - 3, ax, ay + 2)
        if p.charge > 0 then
          love.graphics.setColor(0, 0, 0, 0.72); love.graphics.rectangle("fill", ax - 11, ay - 9, 22, 4)
          local cCol = (p.charge < 0.45) and { 0.98, 0.88, 0.20, 1 } or ((p.charge < 0.80) and { 0.98, 0.50, 0.14, 1 } or { 0.96, 0.18, 0.22, 1 })
          love.graphics.setColor(cCol); love.graphics.rectangle("fill", ax - 10, ay - 8, math.floor(20 * p.charge + 0.5), 2)
        elseif (p.passCharge or 0) > 0 then
          local pc = p.passCharge
          love.graphics.setColor(0, 0, 0, 0.72); love.graphics.rectangle("fill", ax - 11, ay - 9, 22, 4)
          local pCol = (pc < 0.55) and { 0.22, 0.94, 0.52, 1 } or ((pc < 0.85) and { 0.16, 0.88, 0.96, 1 } or { 0.98, 0.94, 0.30, 1 })
          love.graphics.setColor(pCol); love.graphics.rectangle("fill", ax - 10, ay - 8, math.floor(20 * pc + 0.5), 2)
        end
        local st = p.stamina or 1
        if st < 0.96 then
          local sx, sy = math.floor(p.x) - 8, math.floor(p.y) + 5
          love.graphics.setColor(0, 0, 0, 0.6); love.graphics.rectangle("fill", sx - 1, sy - 1, 18, 4)
          love.graphics.setColor(st > 0.45 and { 0.25, 0.92, 0.4, 1 } or (st > 0.22 and { 1, 0.82, 0.15, 1 } or { 0.98, 0.25, 0.22, 1 }))
          love.graphics.rectangle("fill", sx, sy, math.floor(16 * st + 0.5), 2)
        end
        if match.phase == "setpiece" or (p.role == "GK" and p.keeperHands and match.ball.owner == p) then
          local bx, by = match.ball.x, match.ball.y
          local sp = (match.phase == "setpiece") and match.setpiece or nil
          local ax = (sp and sp.aimX) or p.dirx
          local ay = (sp and sp.aimY) or p.diry
          local twoSeg = sp and (sp.kind == "freekick" or sp.kind == "corner") and sp.stage
          if twoSeg then
            local stage = sp.stage
            -- Pulsing ball spotlight ring so user always sees the ball clearly
            local pulse = 5 + math.floor((math.sin(time * 8) + 1) * 1.5)
            love.graphics.setColor(0.20, 0.92, 1.0, 0.90)
            love.graphics.circle("line", math.floor(bx), math.floor(by), pulse)

            if stage == "aim" then
              -- SEGMENT 1: 360° aiming ray + target crosshair
              local dots, step = 9, 15
              for i = 1, dots do
                love.graphics.setColor(1, 0.94, 0.25, 0.95 - (i / (dots + 2)) * 0.50)
                local px, py = math.floor(bx + ax * i * step), math.floor(by + ay * i * step)
                love.graphics.rectangle("fill", px - 1, py - 1, 2, 2)
              end
              local ex, ey = math.floor(bx + ax * dots * step), math.floor(by + ay * dots * step)
              love.graphics.setColor(1, 0.94, 0.25, 0.95)
              love.graphics.circle("line", ex, ey, 5)
              love.graphics.line(ex - 7, ey, ex + 7, ey)
              love.graphics.line(ex, ey - 7, ex, ey + 7)
            elseif stage == "power" then
              -- SEGMENT 2a: Locked aim line (cyan) + live sweeping POWER GAUGE beside the ball
              local pw = sp.power or 0
              local dots, step = 6 + math.floor(pw * 6), 14
              for i = 1, dots do
                love.graphics.setColor(0.22, 0.92, 1.0, 0.78 - (i / (dots + 3)) * 0.45)
                local px, py = math.floor(bx + ax * i * step), math.floor(by + ay * i * step)
                love.graphics.rectangle("fill", px - 1, py - 1, 2, 2)
              end
              -- Crisp pixel Power Gauge (46x9) above the ball
              local gx, gy, gw, gh = math.floor(bx) - 23, math.floor(by) - 26, 46, 9
              love.graphics.setColor(0.05, 0.08, 0.14, 0.92)
              love.graphics.rectangle("fill", gx - 1, gy - 1, gw + 2, gh + 2)
              love.graphics.setColor(0.85, 0.92, 1.0, 0.95)
              love.graphics.rectangle("line", gx - 1, gy - 1, gw + 2, gh + 2)
              -- Color-coded zones (green -> gold -> crimson)
              local fw = math.floor(gw * pw + 0.5)
              local pCol = (pw < 0.45) and { 0.22, 0.92, 0.45, 1 }
                or ((pw < 0.80) and { 0.98, 0.84, 0.18, 1 } or { 0.96, 0.22, 0.22, 1 })
              love.graphics.setColor(pCol)
              love.graphics.rectangle("fill", gx, gy, fw, gh)
              -- Sweet-spot tick marks & live white needle
              love.graphics.setColor(1, 1, 1, 0.55)
              love.graphics.rectangle("fill", gx + math.floor(gw * 0.65), gy, 1, gh)
              love.graphics.setColor(1, 1, 1, 1)
              love.graphics.rectangle("fill", gx + math.max(0, fw - 1), gy - 2, 2, gh + 4)
            elseif stage == "place" then
              -- SEGMENT 2b: EXACT physics-predicted 3D trajectory preview + wall hit/clearance indicator!
              local pw = sp.lockedPower or 0.65
              local pxOff, pyOff = sp.placeX or 0, sp.placeY or 0
              local pred = match:predictFreeKick(sp, pw, pxOff, pyOff)
              local pts = pred.pts
              local arcCol = pred.hitWall and { 1.0, 0.25, 0.25, 0.92 } or { 0.22, 0.98, 0.58, 0.92 }
              -- Draw ground shadow path + true 3D elevated curved trajectory (x, y - z)
              for i = 2, #pts do
                local pt = pts[i]
                local fade = 1 - (i / (#pts + 4)) * 0.45
                love.graphics.setColor(0, 0, 0, 0.28 * fade)
                love.graphics.rectangle("fill", math.floor(pt.x) - 1, math.floor(pt.y) - 1, 2, 2)
                love.graphics.setColor(arcCol[1], arcCol[2], arcCol[3], arcCol[4] * fade)
                love.graphics.rectangle("fill", math.floor(pt.x) - 1, math.floor(pt.y - pt.z) - 1, 2, 2)
              end
              -- Final destination reticle (or bright red X if blocked by wall!)
              if pred.hitWall and pred.hitPt then
                local hx, hy = math.floor(pred.hitPt.x), math.floor(pred.hitPt.y - pred.hitPt.z)
                love.graphics.setColor(1, 0.20, 0.20, 1)
                love.graphics.line(hx - 5, hy - 5, hx + 5, hy + 5)
                love.graphics.line(hx - 5, hy + 5, hx + 5, hy - 5)
                love.graphics.circle("line", hx, hy, 7)
              elseif pred.endPt then
                local lx = math.floor(pred.endPt.x)
                local ly = math.floor(pred.endPt.y - pred.endPt.z)
                love.graphics.setColor(0.25, 0.98, 0.65, 0.95)
                love.graphics.circle("line", lx, ly, 8)
                love.graphics.setColor(1, 0.92, 0.20, 1)
                love.graphics.circle("fill", lx, ly, 2.5)
                love.graphics.line(lx - 5, ly, lx + 5, ly)
                love.graphics.line(lx, ly - 5, lx, ly + 5)
              end
              -- Compact locked power indicator bar above ball
              local gx, gy, gw = math.floor(bx) - 18, math.floor(by) - 20, 36
              love.graphics.setColor(0.05, 0.08, 0.14, 0.85)
              love.graphics.rectangle("fill", gx - 1, gy - 1, gw + 2, 5)
              love.graphics.setColor(0.22, 0.92, 1.0, 0.95)
              love.graphics.rectangle("fill", gx, gy, math.floor(gw * pw + 0.5), 3)
            end
          else
            local pwr = math.max(p.charge or 0, p.passCharge or 0, p.throughCharge or 0)
            local dots = 5 + math.floor(pwr * 4)
            local step = 13 + pwr * 5
            for i = 1, dots do
              love.graphics.setColor(1, 0.94 - pwr * 0.35, 0.25, 0.95 - (i / (dots + 2)) * 0.55)
              local px, py = math.floor(bx + ax * i * step), math.floor(by + ay * i * step)
              love.graphics.rectangle("fill", px - 1, py - 1, 2, 2)
            end
            -- Clear trajectory arrowhead at end of preview ray
            local ex, ey = bx + ax * dots * step, by + ay * dots * step
            love.graphics.setColor(1, 0.94, 0.25, 0.95)
            love.graphics.circle("line", math.floor(ex), math.floor(ey), 3)
          end
        end
      end
    end
  end
  -- Penalty Shootout aiming reticle inside the right goal mouth when human is kicking
  if match.phase == "shootout" and match.shootout and match.shootout.state == "aim" and match.shootout.turn == 1 and match.humans > 0 then
    local so = match.shootout
    local rx = Match.W - 2
    local ry = math.floor(Match.H / 2 + so.aimY * (Match.GOAL_HALF - 5))
    local rz = math.floor(so.aimZ * (Match.GOAL_H - 4))
    love.graphics.setColor(1, 0.94, 0.25, 0.95)
    love.graphics.circle("line", rx, ry - rz, 6)
    love.graphics.line(rx - 8, ry - rz, rx + 8, ry - rz)
    love.graphics.line(rx, ry - rz - 8, rx, ry - rz + 8)
  end
  -- Foreground 2.5D goal layer (crossbar, roof net, near post & side net)
  Stadium.drawGoalsFront(match.net)
  if venueDef.hasTunnel then
    local tx = math.floor(Match.W / 2)
    love.graphics.setColor(0.16, 0.22, 0.34, 1)
    love.graphics.rectangle("fill", tx - 30, -48, 60, 22)
    love.graphics.setColor(0.863, 0.078, 0.235, 1)
    love.graphics.rectangle("fill", tx - 30, -28, 30, 3)
    love.graphics.setColor(0.000, 0.220, 0.576, 1)
    love.graphics.rectangle("fill", tx, -28, 30, 3)
    love.graphics.setColor(0.85, 0.90, 0.96, 1)
    love.graphics.rectangle("fill", tx - 30, -48, 60, 2)
    love.graphics.setColor(1, 1, 1, 1)
  end
  -- Balls flying OVER the crossbar render in front of the crossbar
  if highBall then drawBall(match.ball, highVisBall) end
  -- Home-team goal confetti shower (only in packed stadium!)
  if venueDef.hasConfetti then R.drawConfetti(match, dt) end
  -- Live Rain / Snow weather particles & cold breath
  drawWeatherFX(match, time)
  if match.devDebug then                       -- dev mode: F7 (Tactical AI Debug Overlay)
    -- Coordinated Defensive Lines & Offside Lines for both teams
    if match.tactCtx then
      for t = 1, 2 do
        local ctx = match.tactCtx[t]
        if ctx then
          love.graphics.setColor(t == 1 and { 0.25, 0.90, 1, 0.55 } or { 1, 0.45, 0.35, 0.55 })
          for y = 12, Match.H - 12, 16 do
            love.graphics.line(ctx.defLineX, y, ctx.defLineX, y + 8)
          end
        end
      end
    end
    for _, p in ipairs(match.players) do
      -- Target position vector
      if p.aiTx and p.aiTy then
        love.graphics.setColor(p.team == 1 and { 0.35, 0.95, 1, 0.45 } or { 1, 0.65, 0.35, 0.45 })
        love.graphics.line(p.x, p.y, p.aiTx, p.aiTy)
        love.graphics.rectangle("line", math.floor(p.aiTx) - 2, math.floor(p.aiTy) - 2, 4, 4)
      end
      -- Marked opponent link
      if p.aiMark then
        love.graphics.setColor(1, 0.25, 0.85, 0.65)
        love.graphics.line(p.x, p.y, p.aiMark.x, p.aiMark.y)
      end
      -- Role & AI action tag
      if p.subRole or p.aiAction then
        local tag = (p.subRole or p.role) .. ":" .. (p.aiAction or "")
        Pix.print(tag, math.floor(p.x) - 24, math.floor(p.y) + 8, 1, { 1, 1, 0.55, 0.95 }, "center", 48, true)
      end
    end
    love.graphics.setColor(0, 1, 1, 0.9); love.graphics.circle("line", match.ball.x, match.ball.y, 5)
  end
  love.graphics.setColor(1, 1, 1, 1)
end
return R
