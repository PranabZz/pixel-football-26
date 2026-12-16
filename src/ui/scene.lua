-- scene.lua — Layered, animated pixel-art backdrops: one world per mode (menus only, never the match).
-- Each scene = a STATIC layer baked once into a canvas (sky, stadium, crowd, scenery, pixel props) +
-- a few cheap ANIMATED layers drawn per frame (floodlights, beams, camera flashes, flags, particles).
-- Coordinates are the 1280x720 menu units (2 units = 1 canvas pixel); the backdrop overscans so wide
-- and tall screens are covered. Pure presentation: reads nothing from gameplay.
local Scene = {}
local lg = love and love.graphics

local X0, Y0, BW, BH = -400, -240, 2080, 1200      -- overscan box in menu units
local baked = {}                                    -- kind -> canvas
local function snap(v) return math.floor(v / 2 + 0.5) * 2 end
local function R(x, y, w, h) lg.rectangle("fill", snap(x), snap(y), math.max(2, snap(w)), math.max(2, snap(h))) end
local function C(c, a) lg.setColor(c[1], c[2], c[3], (a or 1) * (c[4] or 1)) end
local function hex(h) return { tonumber(h:sub(2, 3), 16) / 255, tonumber(h:sub(4, 5), 16) / 255, tonumber(h:sub(6, 7), 16) / 255, 1 } end
local function mix(a, b, k) return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k, 1 } end
local function hash(i) local v = math.sin(i * 12.9898 + 78.233) * 43758.5453; return v - math.floor(v) end

local WHITE, LIME, GOLD = hex("#FFFFFF"), hex("#C6F432"), hex("#FFC94A")
local CROWD = { hex("#C43A4A"), hex("#3D6BD6"), hex("#E6EAF4"), hex("#E8B53A"), hex("#2E9A58"), hex("#7A4BC4") }

---------------------------------------------------------------- shared static pieces
-- Stepped sky: n flat bands with a 1-pixel checker dither at every seam (classic 16-bit gradient).
local function sky(top, bot, y0, y1, n)
  local bh = (y1 - y0) / n
  for i = 0, n - 1 do
    C(mix(top, bot, i / (n - 1))); R(X0, y0 + i * bh, BW, bh + 2)
  end
  for i = 1, n - 1 do
    C(mix(top, bot, i / (n - 1)))
    local y = snap(y0 + i * bh) - 2
    for x = X0, X0 + BW, 4 do R(x + ((x / 4) % 2) * 2, y, 2, 2) end
  end
end

local function stars(y1, count, seed)
  for i = 1, count do
    local x, y = X0 + hash(i * 3 + seed) * BW, Y0 + hash(i * 7 + seed) * (y1 - Y0)
    lg.setColor(1, 1, 1, 0.25 + hash(i + seed) * 0.5); R(x, y, 2, 2)
  end
end

-- Stadium bowl: stepped tiers filled with 2x2-pixel crowd heads, a roof line and an ad-board strip.
local function stadium(y0, y1, tierCol, crowdDim, boardA, boardB)
  local tiers = 3
  local th = (y1 - y0) / tiers
  for t = 0, tiers - 1 do
    local ty = y0 + t * th
    C(mix(tierCol, WHITE, t * 0.04)); R(X0, ty, BW, th)
    C(mix(tierCol, hex("#000000"), 0.35)); R(X0, ty, BW, 2)
    local n = 0
    for y = ty + 6, ty + th - 6, 8 do
      for x = X0 + ((y / 8) % 2) * 4, X0 + BW, 8 do
        n = n + 1
        local c = CROWD[1 + math.floor(hash(n + t * 999) * #CROWD)]
        C(mix(c, tierCol, crowdDim)); R(x, y, 4, 4)
      end
    end
  end
  C(mix(tierCol, hex("#000000"), 0.5)); R(X0, y0 - 10, BW, 10)            -- roof edge
  for i = 0, BW / 64 do                                                     -- ad boards
    C((i % 2 == 0) and boardA or boardB); R(X0 + i * 64, y1, 64, 14)
    lg.setColor(1, 1, 1, 0.25); R(X0 + i * 64 + 12, y1 + 6, 30, 2)
  end
end

-- Perspective pitch: mowing bands that grow towards the viewer + a touchline and a centre arc.
local function pitch(y0, dark, light, lines)
  local y, h, i = y0, 8, 0
  while y < Y0 + BH do
    C((i % 2 == 0) and dark or light); R(X0, y, BW, h)
    y, h, i = y + h, h * 1.28, i + 1
  end
  if lines then
    lg.setColor(1, 1, 1, 0.55); R(X0, y0 + 4, BW, 2)
    lg.setColor(1, 1, 1, 0.35)
    for a = 0, 40 do                                                        -- centre arc (pixel dots)
      local ang = math.pi * a / 40
      R(640 + math.cos(ang) * 300, y0 + 4 + math.sin(ang) * 110, 4, 2)
    end
  end
end

local function tower(x, top, base, col)
  C(col); R(x - 2, top + 30, 4, base - top - 30)
  for y = top + 40, base - 10, 24 do R(x - 8, y, 16, 2) end
  C(mix(col, WHITE, 0.15)); R(x - 30, top, 60, 30)
  lg.setColor(0.95, 0.95, 0.85, 1)
  for r = 0, 1 do for c = 0, 3 do R(x - 26 + c * 14, top + 4 + r * 12, 10, 8) end end
end

local function halftone(y0, y1, col, a)
  C(col, a)
  for y = y0, y1, 12 do
    local s = 2 + math.floor((y - y0) / (y1 - y0) * 3) * 2
    for x = X0 + ((y / 12) % 2) * 6, X0 + BW, 12 do R(x, y, s, s) end
  end
end

-- Generic cup (pixel art built in code): bowl, handles, stem, two-band plinth.
local function trophy(cx, top, S)
  local gold, hi, sh = GOLD, hex("#FFF0A0"), hex("#B07A1E")
  for r = 0, 11 do
    local hw = 9 - math.floor(r * r / 18)
    for c = -hw, hw do
      C((c < -hw + 3) and hi or ((c > hw - 2) and sh or gold)); R(cx + c * S, top + r * S, S, S)
    end
  end
  C(gold)
  for r = 1, 6 do R(cx - 12 * S, top + r * S, S, S); R(cx + 12 * S, top + r * S, S, S) end
  for c = 10, 12 do R(cx - c * S, top + S, S, S); R(cx + c * S, top + S, S, S); R(cx - c * S, top + 6 * S, S, S); R(cx + c * S, top + 6 * S, S, S) end
  C(sh); for r = 12, 16 do R(cx - S, top + r * S, 3 * S, S) end
  C(gold); R(cx - 2 * S, top + 14 * S, 5 * S, S)
  C(hex("#1F6B3A")); R(cx - 6 * S, top + 17 * S, 13 * S, 2 * S)
  C(gold); R(cx - 7 * S, top + 19 * S, 15 * S, S)
  C(hex("#174F2B")); R(cx - 7 * S, top + 20 * S, 15 * S, 3 * S)
end

local function building(x, y, w, h, wall, win)
  C(wall); R(x, y, w, h)
  C(mix(wall, hex("#000000"), 0.4)); R(x, y, w, 6)
  for wy = y + 22, y + h - 30, 28 do
    for wx = x + 18, x + w - 30, 34 do
      C(hash(wx * 7 + wy) > 0.45 and win or mix(wall, hex("#000000"), 0.3)); R(wx, wy, 18, 14)
    end
  end
end

---------------------------------------------------------------- per-mode static layers
local STATIC = {}

STATIC.title = function()
  sky(hex("#03050E"), hex("#18215A"), Y0, 300, 9)
  stars(200, 70, 1)
  for _, x in ipairs({ -160, 640, 1460 }) do tower(x, 60, 230, hex("#1A2140")) end
  stadium(220, 420, hex("#121A3E"), 0.68, hex("#1E2F6E"), hex("#2A1E55"))
  pitch(434, hex("#16582C"), hex("#1B6633"), true)
  halftone(560, 960, hex("#000000"), 0.18)
end

STATIC.worldcup = function()
  sky(hex("#0A0618"), hex("#3B1340"), Y0, 320, 9)
  stars(220, 50, 2)
  stadium(250, 440, hex("#1E1030"), 0.5, hex("#6B4A12"), hex("#3B1340"))
  pitch(454, hex("#155128"), hex("#1A5F30"), false)
  C(GOLD, 0.10)
  for i = 0, 14 do local r = 160 + i * 6; R(1040 - r / 2, 260 - r / 2 + 40, r, 2) end
  trophy(1040, 170, 8)
end

STATIC.league = function()
  sky(hex("#0E2457"), hex("#3A6BC4"), Y0, 300, 8)
  stadium(200, 430, hex("#1A2B57"), 0.35, hex("#3D7BFF"), hex("#E6EAF4"))
  pitch(444, hex("#1E6E36"), hex("#248040"), true)
  C(hex("#0B1122")); R(980, 70, 260, 120)                                -- scoreboard on the roof
  C(hex("#24324F")); R(986, 76, 248, 108)
  lg.setColor(1, 0.8, 0.3, 0.8); for i = 0, 5 do R(1006 + i * 36, 110, 24, 34) end
  halftone(600, 960, hex("#000000"), 0.14)
end

STATIC.career = function()
  sky(hex("#2A0F2E"), hex("#E0703A"), Y0, 360, 10)
  C(hex("#FFC27A")); for r = 0, 9 do local hw = math.floor(math.sqrt(100 - (r - 9.5) ^ 2) * 9); R(300 - hw, 250 + r * 9, hw * 2, 10) end
  C(hex("#3A1A2C")); for i = 0, 20 do local hgt = 40 + hash(i) * 60; R(X0 + i * 110, 360 - hgt, 112, hgt) end
  building(760, 150, 420, 230, hex("#2B1830"), hex("#FFD27A"))           -- club headquarters
  C(hex("#2B1830")); R(700, 220, 70, 160)
  pitch(380, hex("#1F5A2C"), hex("#256A34"), false)
  lg.setColor(1, 1, 1, 0.8); R(140, 430, 4, 70); R(320, 430, 4, 70); R(140, 430, 184, 4)  -- training goal
  for i = 0, 6 do C(hex("#FF7A45")); R(420 + i * 70, 560 + (i % 2) * 20, 12, 10) end     -- cones
end

STATIC.pvp = function()
  C(hex("#0A1E52")); R(X0, Y0, BW, BH)
  C(hex("#4A0C1C"))
  for y = Y0, Y0 + BH, 2 do local cut = 640 + (y - 360) * 0.35; R(cut, y, X0 + BW - cut, 2) end
  -- perspective floor grid
  lg.setColor(0.4, 0.9, 1, 0.18)
  for i = -12, 12 do
    for s = 0, 40 do local k = s / 40; R(640 + i * 30 * (1 + k * 8), 470 + k * 400, 2, 2) end
  end
  halftone(Y0, 960, hex("#000000"), 0.12)
end

STATIC.lab = function()
  sky(hex("#020B10"), hex("#07323C"), Y0, 480, 9)
  lg.setColor(0.25, 0.95, 1, 0.16)
  for i = 0, 14 do local y = 480 + i * i * 2.4; R(X0, y, BW, 2) end
  for i = -14, 14 do for s = 0, 30 do local k = s / 30; R(640 + i * 24 * (1 + k * 9), 480 + k * 520, 2, 2) end end
  for _, x in ipairs({ 90, 1190 }) do                                       -- glass tubes
    lg.setColor(0.3, 0.9, 1, 0.10); R(x - 30, 120, 60, 380)
    lg.setColor(0.3, 0.9, 1, 0.45); R(x - 32, 116, 64, 4); R(x - 32, 500, 64, 6); R(x - 32, 120, 2, 380); R(x + 30, 120, 2, 380)
  end
end

STATIC.progression = function()
  sky(hex("#06081A"), hex("#1C2A5C"), Y0, 720, 10)
  stars(600, 60, 5)
  local base = 640
  local function block(x, w, h, col, n)
    C(col); R(x, base - h, w, h); C(mix(col, WHITE, 0.3)); R(x, base - h, w, 6)
    lg.setColor(0, 0, 0, 0.35); R(x + w / 2 - 6, base - h + 24, 12, 24)
  end
  block(450, 130, 110, hex("#A8B2C8"), 2); block(580, 130, 160, GOLD, 1); block(710, 130, 80, hex("#C07A40"), 3)
  C(hex("#0B1122")); R(X0, base, BW, 400)
end

STATIC.setup = function()
  sky(hex("#05070F"), hex("#141B34"), Y0, 520, 8)
  C(hex("#0A0E1C"))                                                        -- tunnel mouth
  for r = 0, 30 do local hw = math.floor(math.sqrt(math.max(0, 900 - r * r)) * 12); R(640 - hw, 160 + r * 8, hw * 2, 8) end
  pitch(520, hex("#123F22"), hex("#164A28"), false)
  halftone(520, 960, hex("#000000"), 0.2)
end

STATIC.squad = function()
  C(hex("#0E3A22")); R(X0, Y0, BW, BH)
  lg.setColor(1, 1, 1, 0.10)
  for i = 0, 20 do R(X0 + i * 110, Y0, 54, BH) end
  lg.setColor(1, 1, 1, 0.30)
  R(80, 80, 1120, 4); R(80, 636, 1120, 4); R(80, 80, 4, 560); R(1196, 80, 4, 560); R(638, 80, 4, 560)
  R(80, 220, 160, 4); R(80, 496, 160, 4); R(236, 220, 4, 280); R(1040, 220, 160, 4); R(1040, 496, 160, 4); R(1040, 220, 4, 280)
  for a = 0, 48 do local ang = 2 * math.pi * a / 48; R(640 + math.cos(ang) * 90, 358 + math.sin(ang) * 90, 4, 4) end
  lg.setColor(1, 1, 1, 0.10)                                               -- chalk X / O marks
  for i = 1, 9 do
    local x, y = 160 + hash(i) * 960, 120 + hash(i + 40) * 480
    if i % 2 == 0 then for d = -8, 8, 2 do R(x + d, y + d, 4, 4); R(x + d, y - d, 4, 4) end
    else for a = 0, 16 do local ang = 2 * math.pi * a / 16; R(x + math.cos(ang) * 12, y + math.sin(ang) * 12, 4, 4) end end
  end
end

STATIC.settings = function()
  sky(hex("#070B18"), hex("#101A33"), Y0, 960, 6)
  lg.setColor(1, 1, 1, 0.035)
  for y = Y0, Y0 + BH, 40 do for x = X0, X0 + BW, 40 do R(x, y, 2, 2) end end
end

---------------------------------------------------------------- per-mode animated layers
local ANIM = {}

local function floodGlow(t, xs, top, col)
  for i, x in ipairs(xs) do
    local p = 0.75 + 0.25 * math.sin(t * 1.3 + i * 1.7)
    lg.setColor(col[1], col[2], col[3], 0.10 * p); R(x - 70, top - 30, 140, 90)
    lg.setColor(col[1], col[2], col[3], 0.05 * p)
    local sway = math.sin(t * 0.35 + i) * 60
    lg.polygon("fill", x - 24, top + 30, x + 24, top + 30, x + 180 + sway, 560, x - 120 + sway, 560)
  end
end

local function flashes(t, y0, y1, n, rate)
  local f = math.floor(t * (rate or 7))
  for i = 1, n do
    local h = hash(f * 31 + i)
    if h > 0.55 then
      lg.setColor(1, 1, 1, (h - 0.55) * 2)
      R(X0 + 400 + hash(f * 17 + i * 5) * 1280, y0 + hash(f * 13 + i * 3) * (y1 - y0), 4, 4)
    end
  end
end

-- Big translucent angled slabs that drift across: the arcade "energy" layer.
local function slabs(t, col, a)
  for i = 0, 2 do
    local x = ((t * (14 + i * 9) + i * 520) % 1900) - 400
    local y = 120 + i * 170
    lg.setColor(col[1], col[2], col[3], a * (1 - i * 0.25))
    lg.polygon("fill", x, y, x + 260, y, x + 160, y + 90, x - 100, y + 90)
  end
end

local function motes(t, col, n, a)
  for i = 1, n do
    local x = (hash(i) * 1600 + t * (6 + hash(i + 9) * 14)) % 1600 - 160
    local y = (hash(i + 3) * 900 - t * (8 + hash(i + 5) * 12)) % 900 - 90
    lg.setColor(col[1], col[2], col[3], a * (0.4 + 0.6 * math.abs(math.sin(t + i))))
    R(x, y, 2 + (i % 2) * 2, 2 + (i % 2) * 2)
  end
end

ANIM.title = function(t, acc)
  floodGlow(t, { -160, 640, 1460 }, 60, { 1, 0.97, 0.8 })
  flashes(t, 230, 410, 26)
  slabs(t, acc, 0.07)
  motes(t, { 1, 1, 1 }, 18, 0.35)
end

ANIM.worldcup = function(t)
  local p = 0.6 + 0.4 * math.sin(t * 1.6)
  lg.setColor(1, 0.85, 0.3, 0.08 * p)                                       -- trophy glow pulse
  for i = 1, 4 do local r = 120 + i * 40; R(1040 - r, 260 - r * 0.6, r * 2, r * 1.2) end
  for i = 0, 1 do                                                           -- sweeping gold beams
    local sw = math.sin(t * 0.4 + i * 2) * 260
    lg.setColor(1, 0.85, 0.35, 0.05)
    lg.polygon("fill", 200 + i * 880, -40, 260 + i * 880, -40, 640 + sw + 80, 720, 640 + sw - 120, 720)
  end
  for row = 0, 1 do                                                         -- waving bunting
    for i = 0, 26 do
      local x, y = X0 + 300 + i * 56, 26 + row * 46 + math.sin(t * 2.4 + i * 0.6 + row) * 4
      C(CROWD[1 + (i + row) % #CROWD], 0.85)
      lg.polygon("fill", snap(x), snap(y), snap(x + 28), snap(y), snap(x + 14), snap(y + 22))
    end
  end
  flashes(t, 260, 430, 18)
  for i = 1, 28 do                                                          -- confetti
    local x = (hash(i) * 1500 + math.sin(t + i) * 30) % 1500 - 110
    local y = (hash(i + 7) * 820 + t * (40 + hash(i + 2) * 40)) % 820 - 50
    C(i % 3 == 0 and WHITE or GOLD, 0.6); R(x, y, 4, 4)
  end
end

ANIM.league = function(t, acc)
  floodGlow(t, { 120, 1160 }, 40, { 1, 1, 1 })
  slabs(t, acc, 0.08)
  flashes(t, 210, 420, 12, 4)
end

ANIM.career = function(t, acc)
  local wave = function(i) return math.sin(t * 3 + i * 0.5) * 5 end      -- club banner on the pole
  lg.setColor(0.85, 0.85, 0.9, 1); R(1196, 40, 4, 120)
  for i = 0, 16 do C(acc); R(1200 + i * 6, 46 + wave(i), 6, 52) end
  lg.setColor(1, 1, 1, 0.9); for i = 3, 12 do R(1200 + i * 6, 66 + wave(i), 6, 6) end
  for i = 1, 6 do                                                           -- windows switching on/off
    local h = hash(math.floor(t * 0.5) * 9 + i)
    lg.setColor(1, 0.85, 0.5, h > 0.5 and 0.9 or 0)
    R(778 + (i * 5 % 12) * 34, 172 + (i % 3) * 28 * 2, 18, 14)
  end
  motes(t, { 1, 0.8, 0.5 }, 14, 0.3)
end

ANIM.pvp = function(t)
  local off = (t * 60) % 24                                                 -- lightning seam scrolls
  lg.setColor(0.78, 0.96, 0.2, 0.9)
  for y = -240, 960, 24 do
    local cut = 640 + (y + off - 360) * 0.35
    R(cut - 4 + ((math.floor((y + off) / 24) % 2) * 8), y + off, 8, 24)
  end
  lg.setColor(0.4, 0.9, 1, 0.25)                                            -- floor lines rushing in
  for i = 0, 8 do local k = ((i + t * 0.8) % 9) / 9; R(X0, 470 + k * k * 400, BW, 2) end
  Scene.drawHero(150, 290, t, 1)
  Scene.drawHero(1130, 290, t + 0.7, -1, { 1, 0.55, 0.55 })
end

ANIM.lab = function(t, acc)
  local cx, cy = 980, 300
  for i = 6, 1, -1 do                                                       -- pulsing energy core
    local r = i * 18 + math.sin(t * 2 + i) * 4
    lg.setColor(acc[1], acc[2], acc[3], 0.05 + (6 - i) * 0.03); R(cx - r, cy - r, r * 2, r * 2)
  end
  lg.setColor(1, 1, 1, 0.8); R(cx - 10, cy - 10, 20, 20)
  local cats = { hex("#FF7A45"), hex("#3D7BFF"), LIME, GOLD }
  for i = 0, 7 do                                                           -- orbiting ability sparks
    local a = t * 0.9 + i * math.pi / 4
    C(cats[i % 4 + 1]); R(cx + math.cos(a) * 150, cy + math.sin(a) * 60, 8, 8)
  end
  for _, x in ipairs({ 90, 1190 }) do                                       -- bubbles in the tubes
    for b = 0, 5 do
      local y = 490 - ((t * 50 + b * 64) % 360)
      lg.setColor(0.5, 1, 1, 0.5); R(x - 10 + (b % 3) * 8, y, 6, 6)
    end
  end
end

ANIM.progression = function(t, acc)
  for i = 0, 11 do                                                          -- slowly turning sun rays
    local a = t * 0.08 + i * math.pi / 6
    lg.setColor(acc[1], acc[2], acc[3], 0.05)
    lg.polygon("fill", 645, 470, 645 + math.cos(a) * 1300, 470 + math.sin(a) * 1300,
      645 + math.cos(a + 0.18) * 1300, 470 + math.sin(a + 0.18) * 1300)
  end
  for i = 1, 16 do                                                          -- twinkling stars
    local p = math.max(0, math.sin(t * 2 + i * 1.3))
    local x, y = 80 + hash(i + 50) * 1120, 40 + hash(i + 70) * 360
    lg.setColor(1, 0.95, 0.6, p); R(x, y, 4, 4); R(x - 4, y, 12, 4 * p); R(x, y - 4, 4, 12 * p)
  end
end

ANIM.setup = function(t, acc)
  for i = 0, 1 do                                                           -- crossing spotlights
    local sw = math.sin(t * 0.5 + i * 2.2) * 220
    local x = i == 0 and 80 or 1200
    lg.setColor(1, 1, 1, 0.045)
    lg.polygon("fill", x - 20, -60, x + 20, -60, 640 + sw + 140, 720, 640 + sw - 140, 720)
  end
  for i = 0, 3 do                                                           -- low haze drifting
    lg.setColor(1, 1, 1, 0.025)
    R(((t * (10 + i * 6) + i * 400) % 1800) - 400, 500 + i * 30, 500, 14)
  end
  lg.setColor(acc[1], acc[2], acc[3], 0.5); R(X0, 700, BW, 4)
end

ANIM.squad = function(t)
  lg.setColor(1, 1, 1, 0.12)                                                -- chalk arrow being drawn
  local k = (t * 0.4) % 1
  for s = 0, math.floor(k * 30) do R(300 + s * 14, 500 - math.sin(s / 30 * math.pi) * 120, 4, 4) end
end

ANIM.settings = function(t, acc)
  for i = 0, 5 do
    local x = ((t * 12 + i * 320) % 2000) - 400
    lg.setColor(acc[1], acc[2], acc[3], 0.04)
    lg.polygon("fill", x, -240, x + 60, -240, x + 60 - 700, 960, x - 700, 960)
  end
end

STATIC.training = function()
  sky(hex("#1B4A8A"), hex("#7FB6E8"), Y0, 300, 8)
  C(hex("#2C5E3A")); for i = 0, 26 do local h = 30 + hash(i + 3) * 50; R(X0 + i * 80, 300 - h, 84, h) end   -- tree line
  pitch(300, hex("#2A8A44"), hex("#31994C"), false)
  lg.setColor(1, 1, 1, 0.5); R(X0, 304, BW, 2)
  for i = 0, 7 do                                                            -- slalom poles + cones
    lg.setColor(1, 0.85, 0.2, 1); R(300 + i * 90, 420 + (i % 2) * 40, 4, 60)
    C(hex("#FF7A45")); R(290 + i * 90, 600 - (i % 2) * 30, 20, 12)
  end
  lg.setColor(1, 1, 1, 0.9); R(1010, 380, 4, 90); R(1180, 380, 4, 90); R(1010, 380, 174, 4)   -- mini goal
  lg.setColor(1, 1, 1, 0.25); for x = 1016, 1178, 10 do R(x, 386, 2, 84) end
end

ANIM.training = function(t)
  local k = (t * 0.35) % 1                                                  -- a ball rolling through the slalom
  local x = 260 + k * 760
  lg.setColor(0, 0, 0, 0.3); R(x - 2, 552, 16, 4)
  lg.setColor(1, 1, 1, 1); R(x, 540, 12, 12)
  lg.setColor(0.1, 0.1, 0.1, 1); R(x + 4 + (math.floor(t * 10) % 2) * 2, 544, 4, 4)
  motes(t, { 1, 1, 0.8 }, 10, 0.3)
end

ANIM.profile = ANIM.setup
STATIC.profile = STATIC.setup

---------------------------------------------------------------- public API
-- Hero sprite (assets/ui/hero_kick*.png, 1 px = 1 art pixel). dir -1 mirrors it; tint colours it.
local art
function Scene.heroArt()
  if art == nil then
    art = false
    if lg and love.filesystem.getInfo("assets/ui/hero_kick.png") then
      art = { body = lg.newImage("assets/ui/hero_kick.png"), ball = lg.newImage("assets/ui/hero_kick_ball.png") }
      art.body:setFilter("nearest", "nearest"); art.ball:setFilter("nearest", "nearest")
    end
  end
  return art or nil
end

-- (x, y) = top-left of the 51x56 art box (top-right when mirrored). S = units per art pixel.
function Scene.drawHero(x, y, t, dir, tint, S)
  local a = Scene.heroArt()
  if not a then return end
  dir, S = dir or 1, S or 4
  local bob = math.floor(math.sin(t * 2.2) * 1 + 0.5) * S                -- idle breathing, whole pixels
  local tc = tint or { 1, 1, 1 }
  lg.setColor(0, 0, 0, 0.35)                                               -- ground shadow
  lg.rectangle("fill", snap(x + dir * 6 * S - (dir < 0 and 40 * S or 0)), snap(y + 54 * S), snap(40 * S), snap(3 * S))
  lg.setColor(tc[1], tc[2], tc[3], 1)
  lg.draw(a.body, snap(x), snap(y + bob), 0, S * dir, S)
  local bb = math.floor(math.sin(t * 3) * 1.5 + 0.5) * S
  lg.draw(a.ball, snap(x + dir * 30 * S), snap(y - 4 * S - 8 + bb), 0, S * dir, S)
end

local ALIAS = { main_menu = "title", worldcup_final = "worldcup", friendly = "setup", dark = "settings" }
function Scene.kindOf(kind) kind = ALIAS[kind] or kind; return STATIC[kind] and kind or "setup" end

local function bake(kind)
  local c = lg.newCanvas(BW / 2, BH / 2)
  c:setFilter("nearest", "nearest")
  lg.push("all")
  lg.setCanvas(c)
  lg.origin()
  lg.clear(0, 0, 0, 1)
  lg.scale(0.5, 0.5)
  lg.translate(-X0, -Y0)
  STATIC[kind]()
  lg.pop()
  return c
end

-- Full backdrop for `kind` (title, worldcup, league, career, pvp, lab, progression, setup, squad,
-- settings, profile). accent tints the moving layers. Gentle parallax: the static layer sways a pixel.
function Scene.draw(kind, accent, t)
  if not lg then return end
  kind = Scene.kindOf(kind)
  t = t or (love.timer and love.timer.getTime()) or 0
  if not baked[kind] then baked[kind] = bake(kind) end
  local sway = math.floor(math.sin(t * 0.12) * 4) * 2
  lg.setColor(1, 1, 1, 1)
  lg.draw(baked[kind], X0 + sway, Y0, 0, 2, 2)
  ANIM[kind](t, accent or LIME)
  -- stepped vignette keeps the edges quiet so content reads
  for i = 0, 3 do
    lg.setColor(0, 0, 0, 0.09)
    R(X0, Y0, BW, 240 + i * 22); R(X0, 720 - i * 22, BW, 480 + i * 22)
  end
  lg.setColor(1, 1, 1, 1)
end

function Scene.invalidate() for k, c in pairs(baked) do c:release(); baked[k] = nil end end

return Scene
