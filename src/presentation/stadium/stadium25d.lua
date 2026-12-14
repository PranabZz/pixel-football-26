-- game/stadium25d.lua — Layered 2.5D Football Stadium Rendering Engine.
-- Preserves 100% of the 2D gameplay coordinate system (Match.W x Match.H) while adding:
--   * Multi-tier 2.5D grandstands (lower & upper tiers, concrete risers, stairs, vomitories, railings)
--   * Enclosed perspective corner wings & depth behind both goals (barriers, photographer pits, end-stands)
--   * Stadium-specific roof overhangs, steel trusses & subtle camera-parallax foreground canopies
--   * 4-corner floodlight towers & volumetric light beams
--   * Camera-culled, quality-scaled living 2.5D crowd (individualized idle, clap, attack wave, goal jump, slump)
--   * 7 genuinely distinct reusable stadium architecture configurations + venue-aware modes
local Match = require("src.gameplay.match.match")
local Color = require("engine.color")
local Env   = require("src.data.environment")

local S25 = {
  quality = "high", -- "high" | "medium" | "low" (auto-scales on mobile / low-end devices)
}

local W, H = Match.W, Match.H

-- 7 Distinct Reusable 2.5D Stadium Architecture Configurations
S25.CONFIGS = {
  euro_arena = {
    id = "euro_arena", name = "ALPINE GRAND ARENA", archType = "enclosed_bowl",
    tiers = 2, standDepth = 76, roofStyle = "cantilever_truss", roofOverhang = 22,
    lights = true, lightTowers = 4, crowdDensity = 0.92,
    concrete = { 0.16, 0.20, 0.27 }, riser = { 0.11, 0.14, 0.20 }, roofCol = { 0.09, 0.13, 0.22 },
    trimCol = { 0.22, 0.56, 0.96 }, led = { {0.10,0.48,0.92}, {0.96,0.84,0.20} },
    hasUpperDeck = true, hasPressBox = true, hasEndStands = true,
  },
  sa_cauldron = {
    id = "sa_cauldron", name = "ESTADIO SOL DEL SUR", archType = "steep_cauldron",
    tiers = 3, standDepth = 86, roofStyle = "open_sun", roofOverhang = 8,
    lights = false, lightTowers = 4, crowdDensity = 0.96,
    concrete = { 0.24, 0.18, 0.17 }, riser = { 0.17, 0.12, 0.12 }, roofCol = { 0.18, 0.11, 0.12 },
    trimCol = { 0.98, 0.80, 0.16 }, led = { {0.96,0.76,0.14}, {0.14,0.74,0.34} },
    hasUpperDeck = true, hasPressBox = false, hasEndStands = true,
  },
  asia_dome = {
    id = "asia_dome", name = "HIMALAYA NATIONAL BOWL", archType = "arched_dome",
    tiers = 2, standDepth = 78, roofStyle = "sweeping_arch", roofOverhang = 26,
    lights = true, lightTowers = 4, crowdDensity = 0.90,
    concrete = { 0.14, 0.18, 0.26 }, riser = { 0.09, 0.12, 0.19 }, roofCol = { 0.08, 0.12, 0.20 },
    trimCol = { 0.90, 0.18, 0.28 }, led = { {0.88,0.16,0.26}, {0.16,0.78,0.96} },
    hasUpperDeck = true, hasPressBox = true, hasEndStands = true,
  },
  africa_fortress = {
    id = "africa_fortress", name = "SAVANNA UNITY STADIUM", archType = "scalloped_bowl",
    tiers = 2, standDepth = 70, roofStyle = "scalloped_shade", roofOverhang = 18,
    lights = false, lightTowers = 4, crowdDensity = 0.88,
    concrete = { 0.26, 0.19, 0.15 }, riser = { 0.19, 0.13, 0.10 }, roofCol = { 0.20, 0.14, 0.11 },
    trimCol = { 0.96, 0.56, 0.14 }, led = { {0.96,0.54,0.12}, {0.16,0.72,0.32} },
    hasUpperDeck = false, hasPressBox = false, hasEndStands = true,
  },
  na_coliseum = {
    id = "na_coliseum", name = "LIBERTY METRO PARK", archType = "modern_deck",
    tiers = 2, standDepth = 80, roofStyle = "modern_glass", roofOverhang = 20,
    lights = true, lightTowers = 4, crowdDensity = 0.90,
    concrete = { 0.15, 0.19, 0.26 }, riser = { 0.10, 0.13, 0.19 }, roofCol = { 0.10, 0.14, 0.22 },
    trimCol = { 0.20, 0.76, 0.98 }, led = { {0.18,0.74,0.98}, {0.92,0.20,0.28} },
    hasUpperDeck = true, hasPressBox = true, hasEndStands = true,
  },
  oceania_park = {
    id = "oceania_park", name = "HARBOUR BREEZE OVAL", archType = "coastal_grandstand",
    tiers = 1, standDepth = 58, roofStyle = "timber_canopy", roofOverhang = 16,
    lights = false, lightTowers = 2, crowdDensity = 0.72,
    concrete = { 0.18, 0.24, 0.28 }, riser = { 0.13, 0.18, 0.22 }, roofCol = { 0.22, 0.18, 0.14 },
    trimCol = { 0.14, 0.78, 0.70 }, led = { {0.12,0.76,0.68}, {0.96,0.92,0.30} },
    hasUpperDeck = false, hasPressBox = false, hasEndStands = false,
  },
  global_crown = {
    id = "global_crown", name = "WORLD CROWN ARENA", archType = "mega_crown",
    tiers = 3, standDepth = 90, roofStyle = "crown_ring", roofOverhang = 28,
    lights = true, lightTowers = 4, crowdDensity = 0.98,
    concrete = { 0.12, 0.15, 0.24 }, riser = { 0.08, 0.10, 0.17 }, roofCol = { 0.06, 0.09, 0.17 },
    trimCol = { 1.00, 0.84, 0.20 }, led = { {1.00,0.84,0.20}, {0.20,0.82,0.98} },
    hasUpperDeck = true, hasPressBox = true, hasEndStands = true,
  },
}

function S25.getConfig(stadiumId)
  return S25.CONFIGS[stadiumId or "global_crown"] or S25.CONFIGS.global_crown
end

function S25.setQuality(q)
  if q == "high" or q == "medium" or q == "low" then S25.quality = q end
end

function S25.autoQuality()
  if love and love.system and love.system.getOS then
    local osName = love.system.getOS()
    if osName == "Android" or osName == "iOS" then
      S25.quality = "medium"
      return S25.quality
    end
  end
  S25.quality = "high"
  return S25.quality
end

function S25.qualityParams()
  if S25.quality == "low" then
    return { seatStep = 16, maxTiers = 1, drawParallax = false, drawBeams = false, drawEndCrowd = false }
  elseif S25.quality == "medium" then
    return { seatStep = 12, maxTiers = 2, drawParallax = true, drawBeams = true, drawEndCrowd = true }
  end
  return { seatStep = 9, maxTiers = 3, drawParallax = true, drawBeams = true, drawEndCrowd = true }
end

-- Pure-Lua stadium mood classifier (shared with render & tests)
function S25.mood(match)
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
    local atkX = match.oppGoalX and match:oppGoalX(1) or W
    local d = math.abs(atkX - match.ball.x)
    local homePoss = (match.ball.owner and match.ball.owner.team == 1)
      or (not match.ball.owner and match.ball.lastTouch and match.ball.lastTouch.team == 1)
    if homePoss and d < W * 0.34 then return "home_attack" end
  end
  return "normal"
end

-- Compute subtle camera-linked 2.5D parallax offset (never shifts pitch gameplay coordinates!)
function S25.parallaxOffset(camX, camY, vw, vh)
  local cx = (camX or 0) + (vw or 426) * 0.5
  local cy = (camY or 0) + (vh or 240) * 0.5
  local px = ((cx - W * 0.5) / (W * 0.5)) * 18
  local py = ((cy - H * 0.5) / (H * 0.5)) * 8
  return px, py
end

-- Compute visible X bounds for camera frustum culling on mobile
local function visibleXRange(camX, vw)
  if not camX or not vw then return -90, W + 90 end
  return math.max(-90, math.floor(camX - 48)), math.min(W + 90, math.ceil(camX + vw + 48))
end

-- Draw 2.5D stepped grandstand structure (back wall + stepped risers + aisles + vomitories + safety rail)
local function drawSteppedStandNorth(cfg, x0, x1, yFront, tiers, hasTunnel)
  local totalH = tiers * 26 + 18
  -- Outer stadium concrete wall extending past screen edge
  love.graphics.setColor(cfg.concrete[1], cfg.concrete[2], cfg.concrete[3], 1)
  love.graphics.rectangle("fill", x0, yFront - totalH, x1 - x0, totalH)

  -- Tiered 2.5D stepped risers (alternating vertical riser face + horizontal terrace step)
  for t = 0, tiers - 1 do
    local tierY = yFront - 6 - t * 26
    -- Concrete tier fascia divider (between lower & upper decks!)
    if t > 0 then
      love.graphics.setColor(cfg.trimCol[1] * 0.85, cfg.trimCol[2] * 0.85, cfg.trimCol[3] * 0.85, 0.92)
      love.graphics.rectangle("fill", x0, tierY + 2, x1 - x0, 4)
      love.graphics.setColor(0, 0, 0, 0.45)
      love.graphics.rectangle("fill", x0, tierY + 6, x1 - x0, 3) -- cast shadow of upper overhang!
    end
    for r = 0, 2 do
      local ry = tierY - r * 7
      -- Vertical concrete riser wall (darker -> gives real 2.5D height!)
      love.graphics.setColor(cfg.riser[1], cfg.riser[2], cfg.riser[3], 1)
      love.graphics.rectangle("fill", x0, ry - 3, x1 - x0, 3)
      -- Horizontal seating terrace
      love.graphics.setColor(cfg.concrete[1] * 1.12, cfg.concrete[2] * 1.12, cfg.concrete[3] * 1.12, 1)
      love.graphics.rectangle("fill", x0, ry - 7, x1 - x0, 4)
    end
  end

  -- Stair aisles & dark vomitory entrance portals every 110px
  for ax = -40, W + 40, 110 do
    if ax >= x0 - 16 and ax <= x1 + 16 then
      love.graphics.setColor(0.55, 0.60, 0.68, 0.28)
      love.graphics.rectangle("fill", ax, yFront - totalH + 10, 7, totalH - 14)
      -- Vomitory tunnel portal on lower tier
      love.graphics.setColor(0.04, 0.06, 0.10, 0.92)
      love.graphics.rectangle("fill", ax - 3, yFront - 28, 13, 10)
      love.graphics.setColor(cfg.trimCol[1], cfg.trimCol[2], cfg.trimCol[3], 0.7)
      love.graphics.rectangle("fill", ax - 4, yFront - 29, 15, 2)
    end
  end

  -- Glass press-box / VIP skyboxes on upper deck for modern stadiums
  if cfg.hasPressBox and tiers >= 2 then
    local py = yFront - totalH + 3
    for bx = 120, W - 200, 180 do
      if bx + 90 >= x0 and bx <= x1 then
        love.graphics.setColor(0.08, 0.13, 0.22, 0.95)
        love.graphics.rectangle("fill", bx, py, 92, 11)
        love.graphics.setColor(0.55, 0.85, 1.0, 0.45)
        love.graphics.rectangle("fill", bx + 3, py + 2, 86, 6)
        love.graphics.setColor(cfg.trimCol[1], cfg.trimCol[2], cfg.trimCol[3], 0.8)
        love.graphics.rectangle("line", bx, py, 92, 11)
      end
    end
  end

  -- Front pitch-side retaining wall + metallic safety railing
  love.graphics.setColor(0.10, 0.13, 0.19, 1)
  love.graphics.rectangle("fill", x0, yFront - 5, x1 - x0, 5)
  love.graphics.setColor(0.75, 0.82, 0.90, 0.65)
  love.graphics.rectangle("fill", x0, yFront - 6, x1 - x0, 1)

  -- 2.5D Central Players' Entrance Tunnel with recessed shadow & illuminated hood
  if hasTunnel then
    local tx = math.floor(W * 0.5)
    love.graphics.setColor(0.03, 0.04, 0.08, 1)
    love.graphics.rectangle("fill", tx - 26, yFront - 24, 52, 24)
    -- Recessed perspective tunnel walls
    love.graphics.setColor(0.14, 0.18, 0.26, 1)
    love.graphics.polygon("fill", tx - 32, yFront - 28, tx - 26, yFront - 24, tx - 26, yFront, tx - 32, yFront)
    love.graphics.polygon("fill", tx + 32, yFront - 28, tx + 26, yFront - 24, tx + 26, yFront, tx + 32, yFront)
    -- Tunnel roof hood & glowing warm interior light
    love.graphics.setColor(cfg.roofCol[1] * 1.4, cfg.roofCol[2] * 1.4, cfg.roofCol[3] * 1.4, 1)
    love.graphics.rectangle("fill", tx - 34, yFront - 32, 68, 6)
    love.graphics.setColor(cfg.trimCol[1], cfg.trimCol[2], cfg.trimCol[3], 0.95)
    love.graphics.rectangle("fill", tx - 34, yFront - 27, 68, 2)
    love.graphics.setColor(1, 0.94, 0.72, 0.22)
    love.graphics.rectangle("fill", tx - 22, yFront - 18, 44, 16)
  end
end

-- Draw 2.5D depth behind BOTH goals (East & West end-stands + photographer pits + barriers)
local function drawEndStands25D(cfg, isEmpty)
  -- Pitch-side safety barriers & photographer pits behind both goal lines
  love.graphics.setColor(0.09, 0.12, 0.18, 0.92)
  love.graphics.rectangle("fill", -36, 10, 6, H - 20)
  love.graphics.rectangle("fill", W + 30, 10, 6, H - 20)
  love.graphics.setColor(cfg.trimCol[1], cfg.trimCol[2], cfg.trimCol[3], 0.75)
  love.graphics.rectangle("fill", -31, 10, 2, H - 20)
  love.graphics.rectangle("fill", W + 29, 10, 2, H - 20)

  if not cfg.hasEndStands then return end
  -- Stepped 2.5D East & West grandstands behind each goal
  for tier = 0, 2 do
    local xL = -46 - tier * 14
    local xR = W + 40 + tier * 14
    love.graphics.setColor(cfg.concrete[1] * (1 - tier * 0.08), cfg.concrete[2] * (1 - tier * 0.08), cfg.concrete[3] * (1 - tier * 0.08), 1)
    love.graphics.rectangle("fill", xL - 12, -24, 12, H + 48)
    love.graphics.rectangle("fill", xR, -24, 12, H + 48)
    love.graphics.setColor(cfg.riser[1], cfg.riser[2], cfg.riser[3], 1)
    love.graphics.rectangle("fill", xL, -24, 2, H + 48)
    love.graphics.rectangle("fill", xR - 2, -24, 2, H + 48)
  end
  -- Perspective angled corner bowl wings connecting North/South to East/West!
  love.graphics.setColor(cfg.riser[1] * 1.1, cfg.riser[2] * 1.1, cfg.riser[3] * 1.1, 0.96)
  love.graphics.polygon("fill", -96, -110, -18, -32, -96, -32)
  love.graphics.polygon("fill", W + 96, -110, W + 18, -32, W + 96, -32)
  love.graphics.polygon("fill", -96, H + 110, -18, H + 32, -96, H + 32)
  love.graphics.polygon("fill", W + 96, H + 110, W + 18, H + 32, W + 96, H + 32)
  if isEmpty then return end
end

-- Draw 3D-extruded LED advertising boards around the pitch
local function drawLedBoards25D(cfg, match, time, mood, x0, x1)
  local c1 = Color.hex(match.teams[1].home.jersey)
  local isHomeCele = (mood == "home_goal" or mood == "victory")
  local isHostile = (mood == "opp_penalty")
  local isOppGoal = (mood == "opp_goal")
  local goalFlash = isHomeCele and (math.floor(time * 8) % 2 == 0)
  local shift = math.floor(time * (isHomeCele and 96 or (isHostile and 62 or 30)))

  -- Ground shadow + 3D top bevel on North & South boards
  love.graphics.setColor(0, 0, 0, 0.32)
  love.graphics.rectangle("fill", x0, -21, x1 - x0, 3)
  love.graphics.rectangle("fill", x0, H + 26, x1 - x0, 3)
  love.graphics.setColor(0.08, 0.11, 0.17, 1)
  love.graphics.rectangle("fill", x0, -27, x1 - x0, 6)
  love.graphics.rectangle("fill", x0, H + 21, x1 - x0, 6)

  for bx = math.floor(x0 / 34) * 34, x1, 34 do
    local onTopGap = (bx + 34 >= W * 0.5 - 38 and bx <= W * 0.5 + 38)
    local seg = ((math.floor((bx + shift) / 34)) % 3)
    local col
    if goalFlash then
      col = { 1.00, 0.88, 0.20, 0.95 }
    elseif isHostile then
      col = (seg == 0) and { 0.96, 0.22, 0.18, 0.88 } or { 0.98, 0.62, 0.14, 0.78 }
    elseif isOppGoal then
      col = { 0.14, 0.18, 0.28, 0.70 }
    else
      local lc = cfg.led[(seg % #cfg.led) + 1]
      col = (seg == 2) and { c1[1], c1[2], c1[3], 0.85 } or { lc[1], lc[2], lc[3], 0.85 }
    end
    love.graphics.setColor(col)
    love.graphics.rectangle("fill", bx + 2, H + 22, 28, 4)
    if not onTopGap then love.graphics.rectangle("fill", bx + 2, -26, 28, 4) end
  end
end

-- Draw 4-corner 2.5D Floodlight Towers (lattice pylons + halogen lamp arrays)
local function drawFloodlightTowers(cfg, time, mood)
  local corners = (cfg.lightTowers == 2)
    and { { -62, -74 }, { W + 62, -74 } }
    or  { { -68, -78 }, { W + 68, -78 }, { -68, H + 74 }, { W + 68, H + 74 } }
  local glow = cfg.lights and 1.0 or 0.35
  if mood == "home_goal" or mood == "victory" then
    glow = 0.85 + 0.15 * math.sin(time * 18)
  end
  for _, pt in ipairs(corners) do
    local tx, ty = pt[1], pt[2]
    -- 2.5D steel lattice tower shaft
    love.graphics.setColor(0.24, 0.28, 0.36, 1)
    love.graphics.rectangle("fill", tx - 4, ty - 18, 8, 28)
    love.graphics.setColor(0.36, 0.42, 0.52, 1)
    love.graphics.rectangle("line", tx - 4, ty - 18, 8, 28)
    -- Angled lamp head housing
    love.graphics.setColor(0.14, 0.17, 0.24, 1)
    love.graphics.rectangle("fill", tx - 14, ty - 26, 28, 10)
    -- Glowing halogen bulb grid
    love.graphics.setColor(1.0, 0.97, 0.84, glow)
    for lx = -11, 8, 6 do
      love.graphics.rectangle("fill", tx + lx, ty - 24, 4, 3)
      love.graphics.rectangle("fill", tx + lx, ty - 19, 4, 3)
    end
  end
end

-- LAYER 1 + 2: Back 2.5D Stadium Architecture & Living Camera-Culled Spectators
function S25.drawBackAndCrowd(match, time, camX, camY, vw, vh)
  local venue = match.venue or "packed_stadium"
  local weather = match.weather or "sunny"
  local wDef = Env.getWeather(weather)
  local cfg = S25.getConfig(match.stadiumId)
  local qp = S25.qualityParams()
  local mood = S25.mood(match)
  local x0, x1 = visibleXRange(camX, vw)
  local windSpd = (wDef.kind == "rain") and 11 or ((wDef.kind == "snow") and 8 or 5)

  -- Always draw animated fluttering corner flags (all venues!)
  local corners = { {0, 0}, {W, 0}, {W, H}, {0, H} }
  for i, cp in ipairs(corners) do
    local wave = math.sin(time * windSpd + i * 1.7) * 2.2
    love.graphics.setColor(0.96, 0.22, 0.18, 1)
    love.graphics.polygon("fill", cp[1], cp[2] - 12, cp[1] + 6, cp[2] - 10 + wave, cp[1], cp[2] - 8)
  end

  -- Mountain Ground: rippling alpine prayer flags
  if venue == "mountain" then
    local pCols = { {0.18,0.45,0.92,1}, {0.96,0.96,0.96,1}, {0.86,0.16,0.20,1}, {0.14,0.68,0.28,1}, {0.96,0.82,0.16,1} }
    for fx = math.max(-20, x0), math.min(W + 16, x1), 14 do
      local sag = math.floor(math.sin((fx % 140) / 140 * math.pi) * 4)
      local flutter = math.floor(math.sin(time * (windSpd + 2) + fx * 0.08) * 1.8)
      love.graphics.setColor(pCols[(math.floor(fx / 14) % #pCols) + 1])
      love.graphics.rectangle("fill", fx, -44 + sag + flutter, 9, 6)
    end
    love.graphics.setColor(1, 1, 1, 1)
    return
  end

  -- Non-stadium informal venues (street / backyard) keep their bespoke venue art cleanly
  if venue == "basantapur" or venue == "backyard" then
    love.graphics.setColor(1, 1, 1, 1)
    return
  end

  -- 2.5D Stepped Grandstands (Packed Stadium, Empty Stadium, Community Pitch)
  local tiers = (venue == "community") and 1 or math.min(cfg.tiers, qp.maxTiers)
  local isEmpty = (venue == "empty_stadium")
  local hasTunnel = (venue == "packed_stadium" or venue == "empty_stadium")

  drawSteppedStandNorth(cfg, x0, x1, -30, tiers, hasTunnel)
  if venue ~= "community" then
    drawEndStands25D(cfg, isEmpty)
    drawLedBoards25D(cfg, match, time, mood, x0, x1)
    drawFloodlightTowers(cfg, time, mood)
  end

  if isEmpty then
    love.graphics.setColor(1, 1, 1, 1)
    return
  end

  -- LIVING 2.5D CROWD (camera-culled, multi-tier, individualized, non-synchronized!)
  local c1 = Color.hex(match.teams[1].home.jersey)
  local c2 = Color.hex(match.teams[2].home.jersey)
  local isHomeCele = (mood == "home_goal" or mood == "victory")
  local isOppGoal = (mood == "opp_goal")
  local isHostile = (mood == "opp_penalty")
  local isAttack = (mood == "home_attack")
  local isMiss = (mood == "close_miss")
  local step = (venue == "community") and (qp.seatStep + 6) or qp.seatStep
  local neutralCols = { {0.86,0.88,0.92,1}, {0.28,0.36,0.50,1}, {0.94,0.82,0.28,1}, {0.74,0.24,0.28,1} }
  local skinCols = { {0.94,0.78,0.64,1}, {0.78,0.56,0.40,1}, {0.54,0.34,0.20,1} }

  local sx0 = math.floor(x0 / step) * step
  for t = 0, tiers - 1 do
    local tierY = -36 - t * 26
    for r = 0, 2 do
      local yN = tierY - r * 7
      local yS = H + 34 + t * 22 + r * 7
      for fx = sx0, x1, step do
        -- Leave stair aisles & central player tunnel clear
        local aisle = ((fx + 40) % 110) < 9
        local inTunnel = hasTunnel and t == 0 and math.abs(fx - W * 0.5) < 34
        if not aisle and not inTunnel then
          local seed = fx * 0.19 + t * 5.7 + r * 2.3
          local hash = math.abs(math.sin(seed * 12.9898) * 43758.5453) % 1
          if hash < cfg.crowdDensity then
            local secDelay = (fx / W) * 0.72 -- staggered stadium wave!
            local isHomeSec = (fx < W * 0.68)
            local fanCol = (hash > 0.72)
              and neutralCols[(math.floor(hash * 40) % #neutralCols) + 1]
              or (isHomeSec and c1 or c2)
            local skin = skinCols[(math.floor(hash * 30) % #skinCols) + 1]

            local freq = isHomeCele and (11 + (seed % 5))
              or (isHostile and (9 + (seed % 4))
              or (isAttack and (6.5 + (seed % 3.5))
              or (2.0 + (seed % 2.4))))
            local amp = isHomeCele and (isHomeSec and 3.6 or 1.4)
              or (isOppGoal and (isHomeSec and 0.1 or 2.8)
              or (isHostile and 2.2
              or (isAttack and (isHomeSec and 2.0 or 0.7)
              or (isMiss and 1.3 or 0.5))))
            local slump = (isOppGoal and isHomeSec) and 2 or 0
            local hopN = math.floor(math.abs(math.sin((time - secDelay) * freq + seed)) * amp)
            local hopS = math.floor(math.abs(math.sin((time - secDelay) * freq + seed + 1.4)) * amp)

            -- 2.5D Spectator sprite: torso + head + seat shadow
            love.graphics.setColor(0, 0, 0, 0.32)
            love.graphics.rectangle("fill", fx, yN + 2, 3, 1)
            love.graphics.setColor(fanCol)
            love.graphics.rectangle("fill", fx, yN - 2 - hopN + slump, 3, 3)
            love.graphics.setColor(skin)
            love.graphics.rectangle("fill", fx + 1, yN - 4 - hopN + slump, 2, 2)

            -- South stand mirror (lower tier)
            if t == 0 and venue ~= "community" then
              love.graphics.setColor(fanCol)
              love.graphics.rectangle("fill", fx + 3, yS - hopS + slump, 3, 3)
              love.graphics.setColor(skin)
              love.graphics.rectangle("fill", fx + 4, yS - 2 - hopS + slump, 2, 2)
            end

            -- Raised arms / cheering / clapping / hands-on-head
            local armsUp = (isHomeCele and isHomeSec)
              or (isHostile and isHomeSec and ((math.floor(time * 6 + seed) % 2) == 0))
              or (isAttack and isHomeSec and (hash < 0.36) and hopN >= 1)
              or (isMiss and (hash < 0.48))
              or (mood == "normal" and (math.sin(time * 1.5 + seed * 2.3) > 0.88))
            if armsUp and not (isOppGoal and isHomeSec) then
              love.graphics.setColor(skin)
              love.graphics.rectangle("fill", fx - 1, yN - 4 - hopN, 1, 2)
              love.graphics.rectangle("fill", fx + 3, yN - 4 - hopN, 1, 2)
            end

            -- Waving supporter flags & scarves on front row of each tier!
            if r == 0 and ((fx % 72) < step) then
              local showFlag = isHomeCele or isHostile or isAttack or match.phase == "intro" or (t == 0 and (fx % 144) < step)
              if showFlag and not (isOppGoal and isHomeSec) then
                local wSpd = isHomeCele and 14 or (isHostile and 12 or (isAttack and 9 or 4.5))
                local fw = math.sin(time * wSpd + fx * 0.1) * (isHomeCele and 3.8 or 2.2)
                love.graphics.setColor(1, 1, 1, 0.85)
                love.graphics.line(fx + 1, yN - 3 - hopN, fx + 1, yN - 13 - hopN)
                love.graphics.setColor(fanCol)
                love.graphics.polygon("fill", fx + 1, yN - 13 - hopN, fx + 10, yN - 11 - hopN + fw, fx + 1, yN - 7 - hopN)
              end
            end
          end
        end
      end
    end
  end

  -- End-stand supporters behind BOTH goals (visible on goal/penalty/corner cameras!)
  if qp.drawEndCrowd and cfg.hasEndStands and venue == "packed_stadium" then
    for tier = 0, 1 do
      local xL = -52 - tier * 14
      local xR = W + 46 + tier * 14
      for fy = 26, H - 26, step + 3 do
        local seed = fy * 0.23 + tier * 4.1
        local hop = math.floor(math.abs(math.sin(time * (isHomeCele and 12 or 3.5) + seed)) * (isHomeCele and 3.2 or 0.7))
        love.graphics.setColor(c1)
        love.graphics.rectangle("fill", xL, fy - hop, 3, 4)
        love.graphics.setColor(c2)
        love.graphics.rectangle("fill", xR, fy - hop, 3, 4)
      end
    end
  end

  -- Twinkling stadium camera flashes across the stands
  local nFlashes = isHomeCele and 18 or ((isAttack or match.phase == "intro") and 8 or 4)
  for i = 1, nFlashes do
    local phase = (time * 2.6 + i * 1.37) % 1.4
    if phase < 0.14 then
      local fx = ((i * 197 + math.floor(time * 1.8) * 83) % (W + 120)) - 60
      if fx >= x0 and fx <= x1 then
        local fy = (i % 2 == 0) and (-44 - ((i * 29) % 44)) or (H + 40 + ((i * 23) % 30))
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

-- LAYER 4: 2.5D Foreground Roof Canopies, Parallax Trusses, Volumetric Floodlights & Weather Depth
function S25.drawForeground(match, time, camX, camY, vw, vh)
  local venue = match.venue or "packed_stadium"
  if venue ~= "packed_stadium" and venue ~= "empty_stadium" then return end
  local cfg = S25.getConfig(match.stadiumId)
  local qp = S25.qualityParams()
  local wDef = Env.getWeather(match.weather)
  local mood = S25.mood(match)
  local px, _ = qp.drawParallax and S25.parallaxOffset(camX, camY, vw, vh) or 0, 0
  local tiers = math.min(cfg.tiers, qp.maxTiers)
  local roofY = -30 - tiers * 26 - 18

  -- 1. North Roof Canopy Overhang + Architectural Truss Beams (subtle 2.5D parallax!)
  if cfg.roofStyle ~= "open_sun" then
    local oh = cfg.roofOverhang or 20
    -- Soft shadow cast by roof onto upper stands
    love.graphics.setColor(0, 0, 0, 0.28)
    love.graphics.rectangle("fill", -130, roofY + oh, W + 260, 12)
    -- Main roof canopy deck shifted slightly by parallax
    love.graphics.setColor(cfg.roofCol[1], cfg.roofCol[2], cfg.roofCol[3], 0.96)
    love.graphics.rectangle("fill", -140 + px, roofY - 18, W + 280, oh + 18)
    -- Architectural trim edge (gold crown ring, arched cyan beam, timber edge, etc.)
    love.graphics.setColor(cfg.trimCol[1], cfg.trimCol[2], cfg.trimCol[3], 0.90)
    love.graphics.rectangle("fill", -140 + px, roofY + oh - 3, W + 280, 3)
    -- Structural steel roof support trusses spaced along the canopy
    love.graphics.setColor(0.32, 0.38, 0.48, 0.55)
    for rx = -100, W + 100, 96 do
      love.graphics.rectangle("fill", rx + px, roofY - 16, 4, oh + 14)
    end
  end

  -- 2. Volumetric Floodlight Beams & Goal Celebration Lighting!
  if qp.drawBeams and cfg.lights then
    local beamA = (wDef.kind == "rain") and 0.085 or ((mood == "home_goal" or mood == "victory") and 0.095 or 0.05)
    local bCol = (mood == "home_goal" or mood == "victory") and { 1.0, 0.94, 0.64 } or { 1.0, 0.98, 0.88 }
    love.graphics.setColor(bCol[1], bCol[2], bCol[3], beamA)
    love.graphics.polygon("fill", -64 + px * 0.5, -92, 230, 130, -30, 130)
    love.graphics.polygon("fill", W + 64 + px * 0.5, -92, W + 30, 130, W - 230, 130)
  end

  -- 3. Sunny warm stadium sunlight shafts / Rainy wet-pitch subtle sheen
  if wDef.kind == "sunny" and not cfg.lights then
    love.graphics.setColor(1.0, 0.96, 0.78, 0.035)
    love.graphics.polygon("fill", 80 + px * 0.3, -120, 420, H + 40, 260, H + 40)
    love.graphics.polygon("fill", 640 + px * 0.3, -120, 980, H + 40, 820, H + 40)
  elseif wDef.kind == "rain" then
    love.graphics.setColor(0.62, 0.76, 0.96, 0.045)
    love.graphics.rectangle("fill", 0, 0, W, H)
  end

  love.graphics.setColor(1, 1, 1, 1)
end

return S25
