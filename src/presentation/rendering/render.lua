-- Drawing of the LIVE parts of a match (players, ball, markers). Call inside the low-res canvas
-- with the camera already applied. The static stadium lives in src/presentation/stadium/stadium.lua.
local Match      = require("src.gameplay.match.match")
local Stadium    = require("src.presentation.stadium.stadium")
local Stadium25D = require("src.presentation.stadium.stadium25d")
local StadiumArt = require("src.presentation.stadium.stadium_art")
local Env        = require("src.data.environment")
local Color      = require("engine.color")
local Pix        = require("src.ui.pixfont")
local R = {
  build = function(...)
    if Env.crowdDetail == "auto" then Stadium25D.autoQuality() else Stadium25D.setQuality(Env.crowdDetail) end
    return Stadium.build(...)
  end,
  Stadium25D = Stadium25D,
}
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
    local scufCol = { 0.26, 0.46, 0.30 }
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

-- Stadium-specific visual identities (architecture, stand density, LED palettes, floodlight cones, banners)
R.STADIUM_IDENTITIES = {
  euro_arena      = { rows = 3, step = 12, lights = true,  led = { {0.10,0.48,0.92}, {0.96,0.84,0.20} }, banner = {0.14,0.52,0.94} },
  sa_cauldron     = { rows = 3, step = 11, lights = false, led = { {0.96,0.76,0.14}, {0.14,0.74,0.34} }, banner = {0.98,0.80,0.16} },
  asia_dome       = { rows = 3, step = 12, lights = true,  led = { {0.88,0.16,0.26}, {0.16,0.78,0.96} }, banner = {0.90,0.18,0.28} },
  africa_fortress = { rows = 2, step = 13, lights = false, led = { {0.96,0.54,0.12}, {0.16,0.72,0.32} }, banner = {0.96,0.56,0.14} },
  na_coliseum     = { rows = 3, step = 12, lights = true,  led = { {0.18,0.74,0.98}, {0.92,0.20,0.28} }, banner = {0.20,0.76,0.98} },
  oceania_park    = { rows = 2, step = 14, lights = false, led = { {0.12,0.76,0.68}, {0.96,0.92,0.30} }, banner = {0.14,0.78,0.70} },
  global_crown    = { rows = 3, step = 11, lights = true,  led = { {1.00,0.84,0.20}, {0.20,0.82,0.98} }, banner = {1.00,0.84,0.20} },
}

-- Pure-Lua stadium crowd mood classifier (event-driven, headless-testable)
function R.stadiumMood(match)
  if not match then return "normal" end
  local ph = match.phase
  if ph == "goal" then
    return (match.scorer == 1) and "home_goal" or "opp_goal"
  elseif ph == "over" then
    local s1, s2 = match.score and match.score[1] or 0, match.score and match.score[2] or 0
    local so = match.shootout
    local homeWon = (so and so.done and so.winner == 1) or (s1 > s2)
    return homeWon and "victory" or "normal"
  elseif ph == "setpiece" and match.setpiece and match.setpiece.kind == "penalty" then
    return (match.setpiece.team == 2) and "opp_penalty" or "home_attack"
  elseif ph == "shootout" and match.shootout and match.shootout.turn == 2 then
    return "opp_penalty"
  elseif ph == "out_of_play" and match.outOfPlay then
    local c = match.outOfPlay.cause
    if c == "close_miss" or c == "over_bar" or c == "post_out" or c == "shot_wide" then
      return "close_miss"
    end
  end
  if match.ball then
    local atkX = match.oppGoalX and match:oppGoalX(1) or Match.W
    local d = math.abs(atkX - match.ball.x)
    local homePoss = (match.ball.owner and match.ball.owner.team == 1)
      or (not match.ball.owner and match.ball.lastTouch and match.ball.lastTouch.team == 1)
    if homePoss and d < Match.W * 0.34 then return "home_attack" end
  end
  return "normal"
end

-- Living stadium animations: multi-tier individualized crowd, reactions, flags, banners, LEDs & floodlights!
local function drawStadiumLife(match, time)
  local W, H = Match.W, Match.H
  local venue = match.venue or "packed_stadium"
  local weather = match.weather or "sunny"
  local wDef = Env.getWeather(weather)
  local mood = R.stadiumMood(match)
  local sid = match.stadiumId or "global_crown"
  local ident = R.STADIUM_IDENTITIES[sid] or R.STADIUM_IDENTITIES.global_crown
  local windSpd = (wDef.kind == "rain") and 11 or ((wDef.kind == "snow") and 8 or 5)

  -- 1) Animated fluttering corner flags at all 4 corners (all venues!)
  local corners = { {0, 0}, {W, 0}, {W, H}, {0, H} }
  for i, cp in ipairs(corners) do
    local wave = math.sin(time * windSpd + i * 1.7) * 2.2
    love.graphics.setColor(0.96, 0.22, 0.18, 1)
    love.graphics.polygon("fill", cp[1], cp[2] - 12, cp[1] + 6, cp[2] - 10 + wave, cp[1], cp[2] - 8)
  end

  -- 3) Empty stadium: subtle floodlights only, ZERO crowd animations!
  if venue == "empty_stadium" then
    if ident.lights then
      love.graphics.setColor(1, 0.98, 0.86, 0.05)
      love.graphics.polygon("fill", 40, -64, 160, 40, -20, 40)
      love.graphics.polygon("fill", W - 40, -64, W + 20, 40, W - 160, 40)
    end
    love.graphics.setColor(1, 1, 1, 1)
    return
  end

  -- 4) Packed Stadium & Community Pitch: Living Multi-Section Crowd + Stadium-Specific Identity!
  if venue == "packed_stadium" or venue == "community" then
    local c1 = Color.hex(match.teams[1].home.jersey)
    local c2 = Color.hex(match.teams[2].home.jersey)
    local isHomeCelebrate = (mood == "home_goal" or mood == "victory")
    local isOppGoal = (mood == "opp_goal")
    local isHostile = (mood == "opp_penalty")
    local isAttack = (mood == "home_attack")
    local isMiss = (mood == "close_miss")
    local goalFlash = isHomeCelebrate and (math.floor(time * 8) % 2 == 0)
    local rows = (venue == "community") and 1 or ident.rows
    local step = (venue == "community") and 20 or ident.step

    -- 4a) Stadium-specific LED advertising boards (North & South)
    if venue == "packed_stadium" then
      local shift = math.floor(time * (isHomeCelebrate and 96 or (isHostile and 62 or 30)))
      for bx = -20, W + 10, 34 do
        local onTopGap = (bx + 34 >= W/2 - 118 and bx <= W/2 + 118)
        local seg = ((math.floor((bx + shift) / 34)) % 3)
        local col
        if goalFlash then
          col = { 1.00, 0.88, 0.20, 0.92 }
        elseif isHostile then
          col = (seg == 0) and { 0.96, 0.22, 0.18, 0.85 } or { 0.98, 0.62, 0.14, 0.72 }
        elseif isOppGoal then
          col = { 0.14, 0.18, 0.28, 0.65 }
        else
          local lc = ident.led[(seg % #ident.led) + 1]
          col = (seg == 2) and { c1[1], c1[2], c1[3], 0.78 } or { lc[1], lc[2], lc[3], 0.78 }
        end
        love.graphics.setColor(col)
        love.graphics.rectangle("fill", bx + 2, H + 23, 28, 3)
        if not onTopGap then love.graphics.rectangle("fill", bx + 2, -26, 28, 3) end
      end

      -- Supporter terrace banners along upper tier fascia
      love.graphics.setColor(ident.banner[1], ident.banner[2], ident.banner[3], 0.85)
      love.graphics.rectangle("fill", 30, -33, 140, 3)
      love.graphics.rectangle("fill", W - 170, -33, 140, 3)
      love.graphics.setColor(c1[1], c1[2], c1[3], 0.88)
      love.graphics.rectangle("fill", 48, H + 30, 160, 3)
      love.graphics.setColor(c2[1], c2[2], c2[3], 0.88)
      love.graphics.rectangle("fill", W - 208, H + 30, 160, 3)
    end

    -- 4b) Multi-tier individualized spectators (non-synchronized phase per seat + section wave delay!)
    local neutralCols = { {0.86,0.88,0.92,1}, {0.26,0.34,0.48,1}, {0.92,0.82,0.28,1}, {0.72,0.24,0.28,1} }
    for r = 0, rows - 1 do
      local yN = -42 - r * 11
      local yS = H + 39 + r * 11
      for fx = -56, W + 56, step do
        local seed = fx * 0.17 + r * 3.1
        local secDelay = (fx / W) * 0.65
        local isHomeSec = (fx < W * 0.65)
        local fanCol = (r == rows - 1 and (fx % (step * 3) == 0))
          and neutralCols[(math.floor(math.abs(fx) / step + r) % #neutralCols) + 1]
          or (isHomeSec and c1 or c2)

        local freq = isHomeCelebrate and (11 + (seed % 5))
          or (isHostile and (9 + (seed % 4))
          or (isAttack and (6.5 + (seed % 3))
          or (2.2 + (seed % 2.4))))
        local amp = isHomeCelebrate and (isHomeSec and 3.4 or 1.4)
          or (isOppGoal and (isHomeSec and 0.15 or 2.8)
          or (isHostile and 2.1
          or (isAttack and (isHomeSec and 1.9 or 0.7)
          or (isMiss and 1.2 or 0.55))))
        local slump = (isOppGoal and isHomeSec) and 2 or 0
        local hopN = math.floor(math.abs(math.sin((time - secDelay) * freq + seed)) * amp)
        local hopS = math.floor(math.abs(math.sin((time - secDelay) * freq + seed + 1.3)) * amp)

        love.graphics.setColor(fanCol)
        love.graphics.rectangle("fill", fx, yN - hopN + slump, 3, 4)
        love.graphics.rectangle("fill", fx + 4, yS - hopS + slump, 3, 4)

        local armsUp = (isHomeCelebrate and isHomeSec)
          or (isHostile and isHomeSec and ((math.floor(time * 6 + seed) % 2) == 0))
          or (isAttack and isHomeSec and ((math.floor(seed * 3) % 3) == 0) and hopN >= 1)
          or (isMiss and ((math.floor(seed * 5) % 2) == 0))
          or (mood == "normal" and (math.sin(time * 1.4 + seed * 2.1) > 0.86))
        if armsUp and not (isOppGoal and isHomeSec) then
          love.graphics.setColor(0.95, 0.84, 0.72, 0.9)
          love.graphics.rectangle("fill", fx - 1, yN - hopN - 2, 1, 2)
          love.graphics.rectangle("fill", fx + 3, yN - hopN - 2, 1, 2)
          love.graphics.rectangle("fill", fx + 3, yS - hopS - 2, 1, 2)
          love.graphics.rectangle("fill", fx + 7, yS - hopS - 2, 1, 2)
        end

        if r == 0 and (fx % 60 == 0) then
          local waveSpd = isHomeCelebrate and 14 or (isHostile and 12 or (isAttack and 9 or 4.5))
          local showFlag = isHomeCelebrate or isHostile or isAttack or match.phase == "intro" or (fx % 120 == 0)
          if showFlag and not (isOppGoal and isHomeSec) then
            local fw = math.sin(time * waveSpd + fx * 0.1) * (isHomeCelebrate and 3.8 or 2.2)
            love.graphics.setColor(1, 1, 1, 0.85)
            love.graphics.line(fx + 1, yN - hopN, fx + 1, yN - hopN - 11)
            love.graphics.setColor(fanCol)
            love.graphics.polygon("fill", fx + 1, yN - hopN - 11, fx + 10, yN - hopN - 9 + fw, fx + 1, yN - hopN - 5)
          end
        end
      end
    end

    -- 4c) End-stand supporters behind BOTH goals (East & West stands)
    if venue == "packed_stadium" then
      for fy = 40, H - 40, 18 do
        local seed = fy * 0.21
        local hop = math.floor(math.abs(math.sin(time * (isHomeCelebrate and 12 or 3.5) + seed)) * (isHomeCelebrate and 3.0 or 0.7))
        love.graphics.setColor(c1)
        love.graphics.rectangle("fill", -52, fy - hop, 3, 4)
        love.graphics.setColor(c2)
        love.graphics.rectangle("fill", W + 49, fy - hop, 3, 4)
      end
    end

    -- 4d) Stadium floodlight beams & camera flashes
    if venue == "packed_stadium" and ident.lights then
      love.graphics.setColor(1, 0.98, 0.88, wDef.kind == "rain" and 0.08 or 0.05)
      love.graphics.polygon("fill", 24, -68, 210, 90, -30, 90)
      love.graphics.polygon("fill", W - 24, -68, W + 30, 90, W - 210, 90)
    end
    local nFlashes = isHomeCelebrate and 18 or ((isAttack or match.phase == "intro") and 8 or 4)
    for i = 1, nFlashes do
      local phase = (time * 2.6 + i * 1.37) % 1.4
      if phase < 0.14 then
        local fx = ((i * 197 + math.floor(time * 1.8) * 83) % (W + 120)) - 60
        local fy = (i % 2 == 0) and (-46 - ((i * 29) % 36)) or (H + 42 + ((i * 23) % 36))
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
  elseif s == "walkoff" then return "run", p.anim * 0.55     -- slow trudge, same run cycle
  elseif s == "skill" and p.skill then return p.skill.def.anim, p.skill.t / p.skill.dur * 0.5 -- 5 frames @10fps
  else return "sad", p.anim end
end

local function viewOf(p)
  local dx, dy = p.dirx, p.diry
  if p.state == "slide" or p.state == "stand_tackle" then dx, dy = p.sdx, p.sdy elseif p.state == "dive" then dx, dy = p.ddx, p.ddy end
  if math.abs(dx) >= math.abs(dy) * 0.95 then return (dx >= 0) and "right" or "left" end
  return (dy > 0) and "front" or "back"
end

---------------------------------------------------------------- stadium-wide multi-emitter home-team confetti
function R.spawnStadiumConfetti(match, big)
  if not match or not match.teams or not match.teams[1] then return 0 end
  local home = match.teams[1]
  local pal = {
    Color.hex(home.home.jersey),
    Color.hex(home.home.jersey2),
    { 1.00, 0.88, 0.16, 1 },
    { 0.98, 0.98, 1.00, 1 },
    { 0.28, 0.90, 1.00, 1 },
  }
  local list = match._confetti or {}
  local W, H = Match.W, Match.H
  local bc = match.broadcast or {}
  local isMajor = big or (bc.compId == "worldcup" and tostring(bc.stage or ""):upper():find("FINAL") ~= nil)
    or (match.phase == "over")
  local count = isMajor and 280 or 168
  -- 6 distinct stadium emitters: North/South stands, East/West end-stands, full-pitch sky canopy & 4 corners!
  for i = 1, count do
    local zone = i % 6
    local x, y, z, vx, vy, vz
    if zone == 0 then
      x = math.random(-30, W + 30)
      y = math.random(-46, -10)
      z = 18 + math.random() * 34
      vx = (math.random() - 0.5) * 85
      vy = 35 + math.random() * 85
      vz = 65 + math.random() * 110
    elseif zone == 1 then
      x = math.random(-30, W + 30)
      y = H + math.random(10, 46)
      z = 18 + math.random() * 34
      vx = (math.random() - 0.5) * 85
      vy = -(35 + math.random() * 85)
      vz = 65 + math.random() * 110
    elseif zone == 2 then
      x = math.random(-48, -10)
      y = math.random(20, H - 20)
      z = 22 + math.random() * 40
      vx = 45 + math.random() * 95
      vy = (math.random() - 0.5) * 80
      vz = 60 + math.random() * 105
    elseif zone == 3 then
      x = W + math.random(10, 48)
      y = math.random(20, H - 20)
      z = 22 + math.random() * 40
      vx = -(45 + math.random() * 95)
      vy = (math.random() - 0.5) * 80
      vz = 60 + math.random() * 105
    elseif zone == 4 then
      x = math.random(40, W - 40)
      y = math.random(35, H - 35)
      z = 60 + math.random() * 75
      vx = (math.random() - 0.5) * 42
      vy = (math.random() - 0.5) * 42
      vz = -(8 + math.random() * 20)
    else
      local corner = (i % 4)
      x = (corner == 0 or corner == 3) and math.random(8, 70) or math.random(W - 70, W - 8)
      y = (corner == 0 or corner == 1) and math.random(8, 60) or math.random(H - 60, H - 8)
      z = 14 + math.random() * 30
      vx = (x < W / 2 and 1 or -1) * (30 + math.random() * 70)
      vy = (y < H / 2 and 1 or -1) * (30 + math.random() * 70)
      vz = 75 + math.random() * 100
    end
    local szW = 2 + (i % 3)
    local szH = (i % 2 == 0) and 2 or 3
    list[#list + 1] = {
      x = x, y = y, z = z,
      vx = vx, vy = vy, vz = vz,
      w = szW, h = szH,
      col = pal[(i % #pal) + 1],
      phase = math.random() * 6.28,
      freq = 4.5 + math.random() * 6.5,
      rotSpd = 6 + math.random() * 10,
      fallTerm = -(24 + math.random() * 22),
      life = (isMajor and 3.8 or 2.9) + math.random() * 1.5,
      age = 0,
      zone = zone,
    }
  end
  match._confetti = list
  return count
end

function R.drawConfetti(match, dt)
  if (match.confettiSeq or 0) > (match._confettiSeq or 0) then
    match._confettiSeq = match.confettiSeq
    R.spawnStadiumConfetti(match, false)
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
        local sway = math.sin(p.age * p.freq + p.phase) * 28
        p.x = p.x + (p.vx + sway) * dt
        p.y = p.y + p.vy * dt
        p.vx = p.vx * math.max(0, 1 - 1.35 * dt)
        p.vy = p.vy * math.max(0, 1 - 1.35 * dt)
        p.vz = math.max(p.fallTerm or -34, p.vz - 115 * dt)
        p.z = math.max(0, p.z + p.vz * dt)
      end
      local alpha = math.min(1, (p.life - p.age) * 1.5)
      local c = p.col
      love.graphics.setColor(c[1], c[2], c[3], alpha)
      local flip = (p.z > 0) and (math.floor(p.age * (p.rotSpd or 10) + p.phase) % 2 == 0)
      local pw, ph = flip and (p.w or 3) or (p.h or 2), flip and 1 or (p.h or 2)
      love.graphics.rectangle("fill", math.floor(p.x), math.floor(p.y - p.z), pw, ph)
    end
  end
  love.graphics.setColor(1, 1, 1, 1)
end

-- Training Ground props (look only; the drills read real match state). Kinds:
--   marker {x,y | follow, r, label, done, hot}  gate {x1,y1,x2,y2, active, done, num}  mannequin {x,y, hitT}
--   zone {x,y,w,h, tone, label}  goal_target {y, z, r, zr, hit, label} (right goal)  lane {a, b} (players)
local TONES = { red = { 0.95, 0.30, 0.30 }, blue = { 0.35, 0.65, 1.0 }, green = { 0.35, 0.95, 0.55 } }
function R.drawTrainingProps(match, time)
  local lg = love.graphics
  local pulse = 0.55 + 0.35 * math.sin((time or 0) * 6.5)
  local function label(text, x, y, col)
    Pix.print(text, math.floor(x) - 60, math.floor(y), 1, col or { 1, 1, 1, 0.95 }, "center", 120, true)
  end
  for _, pr in ipairs(match.trainingProps) do
    local k = pr.k
    if k == "zone" then
      local c = TONES[pr.tone] or TONES.blue
      lg.setColor(c[1], c[2], c[3], 0.12)
      lg.rectangle("fill", math.floor(pr.x), math.floor(pr.y), pr.w, pr.h)
      lg.setColor(c[1], c[2], c[3], 0.55)
      for xx = pr.x, pr.x + pr.w - 4, 8 do
        lg.rectangle("fill", math.floor(xx), math.floor(pr.y), 4, 1)
        lg.rectangle("fill", math.floor(xx), math.floor(pr.y + pr.h - 1), 4, 1)
      end
      for yy = pr.y, pr.y + pr.h - 4, 8 do
        lg.rectangle("fill", math.floor(pr.x), math.floor(yy), 1, 4)
        lg.rectangle("fill", math.floor(pr.x + pr.w - 1), math.floor(yy), 1, 4)
      end
      if pr.label then label(pr.label, pr.x + pr.w / 2, pr.y + 3, { c[1], c[2], c[3], 0.9 }) end
    elseif k == "gate" then
      local c = pr.done and { 0.35, 0.95, 0.55 } or (pr.active and { 1.0, 0.85, 0.25 } or { 0.70, 0.75, 0.85 })
      if pr.active then
        lg.setColor(c[1], c[2], c[3], pulse * 0.5)
        lg.setLineWidth(1)
        lg.line(math.floor(pr.x1) + 0.5, math.floor(pr.y1) + 0.5, math.floor(pr.x2) + 0.5, math.floor(pr.y2) + 0.5)
      end
      for _, pt in ipairs({ { pr.x1, pr.y1 }, { pr.x2, pr.y2 } }) do          -- slalom poles
        local px, py = math.floor(pt[1]), math.floor(pt[2])
        lg.setColor(0, 0, 0, 0.3); lg.ellipse("fill", px, py + 1, 4, 2)
        lg.setColor(c[1], c[2], c[3], 1); lg.rectangle("fill", px - 1, py - 18, 2, 18)
        lg.setColor(1, 1, 1, 0.9); lg.rectangle("fill", px - 1, py - 14, 2, 3); lg.rectangle("fill", px - 1, py - 8, 2, 3)
      end
      if pr.num and pr.active then label(tostring(pr.num), (pr.x1 + pr.x2) / 2, math.min(pr.y1, pr.y2) - 30, { 1, 0.9, 0.3, 1 }) end
    elseif k == "mannequin" then
      local px, py = math.floor(pr.x), math.floor(pr.y)
      local hit = (pr.hitT or 0) > 0
      if hit then pr.hitT = pr.hitT - 1 / 60 end
      lg.setColor(0, 0, 0, 0.3); lg.ellipse("fill", px, py + 1, 7, 3)
      lg.setColor(0.25, 0.27, 0.32, 1); lg.rectangle("fill", px - 1, py - 4, 2, 4)              -- pole
      lg.setColor(hit and 1 or 0.95, hit and 0.35 or 0.55, hit and 0.35 or 0.12, 1)
      lg.rectangle("fill", px - 4, py - 20, 8, 16)                                              -- body
      lg.rectangle("fill", px - 3, py - 25, 6, 5)                                               -- head
      lg.setColor(0.15, 0.15, 0.18, 1); lg.rectangle("fill", px - 4, py - 14, 8, 2)
    elseif k == "goal_target" then
      local gx = Match.W - 1
      local y0, y1 = math.floor(pr.y - pr.r), math.floor(pr.y + pr.r)
      local zTop, zBot = math.floor((pr.z or 12) + (pr.zr or 12)), math.max(0, math.floor((pr.z or 12) - (pr.zr or 12)))
      local c = pr.hit and { 0.35, 1, 0.55 } or { 1, 0.85, 0.25 }
      lg.setColor(c[1], c[2], c[3], 0.22 + (pr.hit and 0.3 or pulse * 0.18))
      lg.polygon("fill", gx, y0 - zTop, gx, y1 - zTop, gx, y1 - zBot, gx, y0 - zBot)
      lg.setColor(c[1], c[2], c[3], 0.95)
      lg.rectangle("line", gx - 0.5, y0 - zTop + 0.5, 1, (y1 - y0))
      lg.line(gx + 0.5, y0 - zTop, gx + 0.5, y1 - zBot)
      if pr.label then label(pr.label, gx - 18, y0 - zTop - 10, { c[1], c[2], c[3], 1 }) end
    elseif k == "lane" and pr.a and pr.b then
      lg.setColor(1, 0.45, 0.4, 0.55)
      local ax, ay, bx, by = pr.a.x, pr.a.y, pr.b.x, pr.b.y
      local d = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
      for t = 0, d - 4, 9 do
        local u = t / d
        lg.rectangle("fill", math.floor(ax + (bx - ax) * u), math.floor(ay + (by - ay) * u), 3, 1)
      end
    else -- marker
      local tx, ty = pr.x, pr.y
      if pr.follow then tx, ty = pr.follow.x, pr.follow.y end
      tx, ty = math.floor(tx or 0), math.floor(ty or 0)
      local r = pr.r or 22
      local c = pr.done and { 0.35, 1, 0.55 } or (pr.hot and { 1, 0.45, 0.35 } or { 0.24, 0.96, 1.0 })
      lg.setColor(c[1], c[2], c[3], pulse * 0.22)
      lg.ellipse("fill", tx, ty, r, r * 0.45)
      lg.setColor(c[1], c[2], c[3], pulse)
      lg.ellipse("line", tx, ty, r, r * 0.45)
      lg.setColor(1.0, 0.90, 0.22, pulse)
      lg.ellipse("line", tx, ty, r + 3, (r + 3) * 0.45)
      if pr.label then label(pr.label, tx, ty - (pr.follow and 34 or r * 0.45 + 12), { c[1], c[2], c[3], 1 }) end
    end
  end
end

function R.drawWorld(match, actors, time, camX, camY, vw, vh)
  local dt = match._lastRenderT and math.max(0, time - match._lastRenderT) or 0
  match._lastRenderT = time

  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(match.static, -OX, -OY)
  drawSurfaceFX(match, dt, time)
  -- Layer 1 & 2: 2.5D Stadium Architecture (grandstands, tunnels, LEDs, towers, end-stands) & Living Crowd!
  if match.stadiumArt then
    StadiumArt.drawBack(match, time, camX, camY, vw, vh, Stadium25D.mood(match))
  else
    Stadium25D.drawBackAndCrowd(match, time, camX, camY, vw, vh)
  end
  local venueDef = Env.getVenue(match.venue)
  local highVisBall = Env.getWeather(match.weather).highVisBall
  if venueDef.hasTunnel and not match.stadiumArt then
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
  -- Freeze Field pulse: an expanding ice ring on the turf around the defence specialist
  local ff = match.freezeFieldFx
  if ff then
    local u = math.min(1, ff.t / 0.45)
    local fade = 1 - math.max(0, (ff.t - ff.dur + 0.6) / 0.6)
    love.graphics.setColor(0.55, 0.88, 1.0, 0.16 * fade)
    love.graphics.ellipse("fill", math.floor(ff.x), math.floor(ff.y), math.floor(ff.r * u), math.floor(ff.r * u * 0.42))
    love.graphics.setColor(0.86, 0.97, 1.0, 0.75 * fade)
    love.graphics.ellipse("line", math.floor(ff.x), math.floor(ff.y), math.floor(ff.r * u), math.floor(ff.r * u * 0.42))
  end

  -- Training Ground: practice cones & interactive tutorial target zone
  if match.trainingCones then
    for _, c in ipairs(match.trainingCones) do
      local cx, cy = math.floor(c.x), math.floor(c.y)
      love.graphics.setColor(0, 0, 0, 0.28)
      love.graphics.ellipse("fill", cx, cy + 1, 6, 3)
      love.graphics.setColor(0.98, 0.44, 0.08, 1)
      love.graphics.rectangle("fill", cx - 4, cy - 2, 8, 3)
      love.graphics.polygon("fill", cx - 3, cy - 2, cx + 3, cy - 2, cx, cy - 10)
      love.graphics.setColor(1, 1, 1, 0.92)
      love.graphics.rectangle("fill", cx - 2, cy - 6, 4, 2)
    end
  end
  if match.trainingProps then R.drawTrainingProps(match, time) end

  local highBall = (match.ball.z or 0) >= Match.GOAL_H
  local list = {}
  if not highBall then
    local held = match.ball.owner and match.ball.owner.role == "GK" and match.ball.owner.keeperHands
    list[#list+1] = { y = match.ball.y + (held and 1 or 0), ball = true }
  end
  for _, p in ipairs(match.players) do
    if not p.trainingParked and not p.offPitch then list[#list+1] = { y = p.y, p = p } end
  end
  table.sort(list, function(a, b) return a.y < b.y end)
  for _, p in ipairs(match.players) do
    if not p.trainingParked and not p.offPitch then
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
    -- (frozen players: ice shells are drawn by the power-up cinematic module, Cine.drawPersistent)
    -- Freeze Field: slowed players get a frosty ground ring that shrinks as the slow wears off
    if p.slowT and p.slowT > 0 then
      local k = math.min(1, p.slowT / 2)
      love.graphics.setColor(0.62, 0.92, 1.0, 0.35 + 0.45 * k)
      love.graphics.ellipse("line", math.floor(p.x), math.floor(p.y), math.floor(8 + 6 * k), math.floor(3 + 2 * k))
      love.graphics.setColor(0.90, 0.98, 1.0, 0.8 * k)
      love.graphics.rectangle("fill", math.floor(p.x) - 1, math.floor(p.y) - 1, 2, 2)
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
      local view = viewOf(p)
      local pose = match._pose   -- power-up cinematic pose (presentation only; sim is held meanwhile)
      if pose and pose.p == p then anim, t, view = pose.anim, pose.t, pose.view end
      love.graphics.setColor(1, 1, 1, 1)
      actors[p.team][p.actorSlot or p.slot]:draw(anim, t, math.floor(p.x + 0.5), math.floor(p.y + 0.5), 1, view)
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
        if p.skill then   -- skill move feedback (fades out with the move)
          local fade = 1 - p.skill.t / p.skill.dur
          Pix.print(p.skill.def.label, ax - 40, ay - 12, 1, p.skill.failed and { 1, 0.45, 0.4, fade } or { 1, 0.92, 0.35, fade }, "center", 80, true)
        end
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
  if venueDef.hasTunnel and not match.stadiumArt then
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
  -- Layer 4: 2.5D Foreground Roof Canopies, Parallax Trusses & Volumetric Floodlights!
  if match.stadiumArt then
    StadiumArt.drawFront(match, time, camX, camY, vw, vh, Env.getWeather(match.weather).kind)
  else
    Stadium25D.drawForeground(match, time, camX, camY, vw, vh)
  end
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
