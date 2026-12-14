-- STADIUM: everything you SEE around/under the match (grass, lines, crowd, boards, banners, benches, goals, lights).
-- Static: built once per match into one canvas (cheap to draw). No gameplay logic in here.
-- To add a stadium look: append a theme to S.themes. Home team (side 1) picks the theme.
local Match = require("src.gameplay.match.match")
local Env   = require("src.data.environment")
local W, H, GOAL_HALF, GOAL_H, GOAL_D = Match.W, Match.H, Match.GOAL_HALF, Match.GOAL_H, Match.GOAL_D
local S = { OX = 150, OY = 150 }          -- world (0,0) sits at (OX,OY) inside the static canvas
local OX, OY = S.OX, S.OY
local backdropCache = {}

local function getVenueBackdrop(venueId)
  if backdropCache[venueId] ~= nil then return backdropCache[venueId] or nil end
  local path = "assets/venues/" .. tostring(venueId) .. ".png"
  if love and love.filesystem and love.filesystem.getInfo and love.filesystem.getInfo(path) then
    local ok, img = pcall(love.graphics.newImage, path)
    if ok and img then
      img:setFilter("nearest", "nearest")
      backdropCache[venueId] = img
      return img
    end
  end
  backdropCache[venueId] = false
  return nil
end

-- Draw the upper scenery/architecture half of the generated 16-bit venue art across the North panoramic horizon
local function drawNorthPanorama(venueId, weather)
  local img = getVenueBackdrop(venueId)
  if not img then return false end
  local iw, ih = img:getDimensions()
  -- Crop top 56% of the illustration (sky + mountains / pagodas / house / stadium stands, excluding foreground pitch)
  local cropH = math.floor(ih * 0.56)
  local quad = love.graphics.newQuad(0, 0, iw, cropH, iw, ih)
  local bandH = (venueId == "packed_stadium" or venueId == "empty_stadium") and 112 or 116
  local yTop = -OY
  local tileW = math.floor(iw * (bandH / cropH))
  if weather == "rainy" then love.graphics.setColor(0.68, 0.76, 0.88, 1)
  elseif weather == "snow" then love.graphics.setColor(0.92, 0.96, 1.00, 1)
  else love.graphics.setColor(1, 1, 1, 1) end
  -- Tile horizontally (mirroring alternate tiles for seamless wide stadium/mountain panorama!)
  local idx = 0
  for tx = -OX, W + OX, tileW do
    local sx = bandH / cropH
    if idx % 2 == 1 then
      love.graphics.draw(img, quad, tx + tileW, yTop, 0, -sx, sx)
    else
      love.graphics.draw(img, quad, tx, yTop, 0, sx, sx)
    end
    idx = idx + 1
  end
  -- Crisp grounding divider line where panorama meets touchline apron
  love.graphics.setColor(0, 0, 0, 0.35)
  love.graphics.rectangle("fill", -OX, yTop + bandH - 2, W + 2*OX, 3)
  love.graphics.setColor(1, 1, 1, 1)
  return true
end

S.themes = {
  { name = "Classic Day",
    bg = "#121724", concrete = "#2a303c", tierA = "#232834", tierB = "#1c212c", roof = "#141822",
    grassA = "#3e9a45", grassB = "#368c3d", stripe = 45, line = "#eef5e6",
    crowd = { "#d62828","#2b5fd9","#f5c518","#f2f2f2","#16a34a","#ff7f11","#7a3fd1","#e8b08a","#8d5524","#111827" },
    boards = { "#2b5fd9","#f5c518","#d62828","#16a34a","#f2f2f2","#7a3fd1" }, lights = false },
  { name = "Night Lights",
    bg = "#080b14", concrete = "#1c2230", tierA = "#161b28", tierB = "#111622", roof = "#0a0e18",
    grassA = "#2f7a3a", grassB = "#286e33", stripe = 45, line = "#e8f0ff",
    crowd = { "#5ec8f2","#f2f2f2","#1d3557","#f5c518","#7a3fd1","#e8b08a","#111827" },
    boards = { "#00c2ff","#f2f2f2","#7a3fd1","#00c2ff" }, lights = true },
  { name = "Desert Sunset",
    bg = "#2a1620", concrete = "#3e2a30", tierA = "#342228", tierB = "#2b1c22", roof = "#1d1118",
    grassA = "#7f9a3c", grassB = "#748f35", stripe = 60, line = "#fff4dc",
    crowd = { "#ff7f11","#f5c518","#d62828","#e8b08a","#8d5524","#f2f2f2" },
    boards = { "#ff7f11","#f5c518","#d62828","#111827" }, lights = false },
}

function S.themeFor(team) return (team.id % #S.themes) + 1 end

local function c(hex, a)
  hex = hex:gsub("#", "")
  return { tonumber(hex:sub(1,2),16)/255, tonumber(hex:sub(3,4),16)/255, tonumber(hex:sub(5,6),16)/255, a or 1 }
end

local function drawSpectator(x, y, shirtCol)
  -- torso
  love.graphics.setColor(shirtCol)
  love.graphics.rectangle("fill", x, y + 1, 3, 2)
  -- head
  local skin = (math.random() < 0.5) and { 0.92, 0.72, 0.56, 1 } or { 0.55, 0.34, 0.18, 1 }
  love.graphics.setColor(skin)
  love.graphics.rectangle("fill", x + 1, y, 2, 1)
  -- seat shadow
  love.graphics.setColor(0, 0, 0, 0.3)
  love.graphics.rectangle("fill", x, y + 3, 3, 1)
end

-- Compact tiered stand with concrete rows, stair aisles, and fans biased to a team color
local function standH(th, x0, y0, x1, y1, teamHex)
  local row = 0
  for y = y0, y1 - 4, 5 do
    row = row + 1
    love.graphics.setColor(c((row % 2 == 0) and th.tierA or th.tierB))
    love.graphics.rectangle("fill", x0, y, x1 - x0, 5)
    for x = x0 + 2, x1 - 4, 4 do
      local aisle = ((x - x0) % 92) < 7
      if aisle then
        love.graphics.setColor(0.55, 0.58, 0.64, 0.32)
        love.graphics.rectangle("fill", x, y + 1, 3, 3)
      elseif math.random() < 0.88 then
        local hex = (teamHex and math.random() < 0.42) and teamHex or th.crowd[math.random(#th.crowd)]
        drawSpectator(x + math.random(0, 1), y + 1, c(hex))
        -- Occasional bright camera flash sparkle in the stands!
        if math.random() < 0.012 then
          love.graphics.setColor(1, 1, 0.92, 0.9)
          love.graphics.rectangle("fill", x + 1, y, 2, 2)
          love.graphics.setColor(1, 1, 0.9, 0.35)
          love.graphics.rectangle("fill", x - 1, y + 1, 6, 1)
          love.graphics.rectangle("fill", x + 1, y - 2, 1, 6)
        end
      end
    end
  end
end

local function standV(th, x0, y0, x1, y1, teamHex)
  local col = 0
  for x = x0, x1 - 4, 5 do
    col = col + 1
    love.graphics.setColor(c((col % 2 == 0) and th.tierA or th.tierB))
    love.graphics.rectangle("fill", x, y0, 5, y1 - y0)
    for y = y0 + 2, y1 - 4, 4 do
      local aisle = ((y - y0) % 84) < 7
      if aisle then
        love.graphics.setColor(0.55, 0.58, 0.64, 0.32)
        love.graphics.rectangle("fill", x + 1, y, 3, 3)
      elseif math.random() < 0.88 then
        local hex = (teamHex and math.random() < 0.48) and teamHex or th.crowd[math.random(#th.crowd)]
        drawSpectator(x + 1, y + math.random(0, 1), c(hex))
      end
    end
  end
end

-- Supporter banners draped along the front wall of the stands
local function bannerH(x, y, w, h, bgHex, accentHex)
  love.graphics.setColor(0, 0, 0, 0.45)
  love.graphics.rectangle("fill", x, y + h, w, 1)
  love.graphics.setColor(c(bgHex))
  love.graphics.rectangle("fill", x, y, w, h)
  love.graphics.setColor(c(accentHex))
  love.graphics.rectangle("fill", x, y, w, 1)
  love.graphics.rectangle("fill", x, y + h - 1, w, 1)
  -- crisp pixel "text / crest" marks
  love.graphics.setColor(1, 1, 1, 0.85)
  for px = x + 4, x + w - 6, 5 do
    love.graphics.rectangle("fill", px, y + 2, 3, math.max(1, h - 4))
  end
end

local function bannerV(x, y, w, h, bgHex, accentHex)
  love.graphics.setColor(c(bgHex))
  love.graphics.rectangle("fill", x, y, w, h)
  love.graphics.setColor(c(accentHex))
  love.graphics.rectangle("fill", x, y, 1, h)
  love.graphics.rectangle("fill", x + w - 1, y, 1, h)
  love.graphics.setColor(1, 1, 1, 0.85)
  for py = y + 4, y + h - 6, 5 do
    love.graphics.rectangle("fill", x + 2, py, math.max(1, w - 4), 3)
  end
end

-- LED / sponsor advertising board segment
local function adBoardH(x, y, w, h, bgHex)
  love.graphics.setColor(c(bgHex))
  love.graphics.rectangle("fill", x, y, w, h)
  love.graphics.setColor(0, 0, 0, 0.35)
  love.graphics.rectangle("fill", x, y + h - 2, w, 2)
  love.graphics.rectangle("fill", x + w - 1, y, 1, h)
  -- sponsor logo bars
  love.graphics.setColor(1, 1, 1, 0.75)
  love.graphics.rectangle("fill", x + 4, y + 2, 6, 2)
  love.graphics.rectangle("fill", x + 13, y + 2, w - 18, 2)
end

local function adBoardV(x, y, w, h, bgHex)
  love.graphics.setColor(c(bgHex))
  love.graphics.rectangle("fill", x, y, w, h)
  love.graphics.setColor(0, 0, 0, 0.35)
  love.graphics.rectangle("fill", x + w - 2, y, 2, h)
  love.graphics.rectangle("fill", x, y + h - 1, w, 1)
  love.graphics.setColor(1, 1, 1, 0.7)
  love.graphics.rectangle("fill", x + 2, y + 5, 2, h - 10)
end

-- Team dugout / bench along the top touchline
local function drawBench(x, y, w, h, team, th)
  -- technical area painted on the grass apron in front of bench
  love.graphics.setColor(c(th.line, 0.75))
  love.graphics.rectangle("line", x + 2, -16, w - 4, 12)
  -- dugout base & shadow
  love.graphics.setColor(0, 0, 0, 0.5)
  love.graphics.rectangle("fill", x - 1, y + h, w + 2, 2)
  love.graphics.setColor(0.16, 0.19, 0.24, 1)
  love.graphics.rectangle("fill", x, y, w, h)
  -- bench plank
  love.graphics.setColor(0.32, 0.36, 0.42, 1)
  love.graphics.rectangle("fill", x + 3, y + h - 5, w - 6, 3)
  -- seated substitutes wearing the team's kit + coach
  local kitCol = c(team.home.jersey)
  local shortsCol = c(team.home.shorts)
  for i = 0, 4 do
    local sx = x + 8 + i * 14
    local sy = y + h - 9
    love.graphics.setColor(shortsCol)
    love.graphics.rectangle("fill", sx, sy + 5, 5, 2)
    love.graphics.setColor(i == 4 and { 0.12, 0.14, 0.18, 1 } or kitCol) -- coach in dark jacket at end
    love.graphics.rectangle("fill", sx, sy + 2, 5, 3)
    love.graphics.setColor(0.9, 0.72, 0.56, 1)
    love.graphics.rectangle("fill", sx + 1, sy, 3, 2)
  end
  -- team-colored back trim & shelter canopy
  love.graphics.setColor(kitCol)
  love.graphics.rectangle("fill", x, y, w, 2)
  love.graphics.setColor(0.75, 0.88, 1, 0.18)
  love.graphics.rectangle("fill", x + 1, y + 2, w - 2, h - 3)
  -- metallic shelter pillars
  love.graphics.setColor(0.85, 0.88, 0.92, 0.9)
  love.graphics.rectangle("fill", x, y, 2, h)
  love.graphics.rectangle("fill", x + w - 2, y, 2, h)
  love.graphics.rectangle("fill", x + math.floor(w / 2), y, 1, h)
end

-- 2.5D Goal geometry helper (oblique projection: height z goes UP in -y)
local function goalGeom(dir)
  local gx = (dir < 0) and 0 or W
  local y0, y1 = H/2 - GOAL_HALF, H/2 + GOAL_HALF
  local backX = gx + dir * GOAL_D
  local topBackX = gx + dir * (GOAL_D - 5) -- slight realistic back-net slope
  local gh = GOAL_H
  return gx, y0, y1, backX, topBackX, gh, y0 - gh + 4, y1 - gh + 4
end

local function drawPostVertical(x, baseY, gh)
  -- cast shadow on turf
  love.graphics.setColor(0, 0, 0, 0.28)
  love.graphics.rectangle("fill", x - 1, baseY - 1, 5, 3)
  -- shaded 3px vertical cylinder (left shadow, bright center, highlight)
  love.graphics.setColor(0.72, 0.76, 0.82, 1)
  love.graphics.rectangle("fill", x - 1, baseY - gh, 3, gh + 1)
  love.graphics.setColor(0.98, 0.99, 1, 1)
  love.graphics.rectangle("fill", x - 1, baseY - gh, 2, gh)
  love.graphics.setColor(0.52, 0.56, 0.62, 1)
  love.graphics.rectangle("fill", x + 1, baseY - gh + 1, 1, gh)
end

-- Compute outward bulge offset for a point on the back net mesh
local function netOffset(dir, net, y, heightFrac)
  if not net or math.abs(net.bulge) < 0.05 then return 0 end
  local dy = (y - (net.y or H/2)) / (GOAL_HALF * 0.8)
  local wy = math.max(0, 1 - dy * dy)
  local wz = math.sin(heightFrac * math.pi)
  return dir * net.bulge * wy * (0.35 + 0.65 * wz)
end

-- Back half of 2.5D goal (drawn live UNDER players & ball so the net ripples on impact!)
local function drawGoalBack(dir, net)
  local gx, y0, y1, backX, topBackX, gh, tbY0, tbY1 = goalGeom(dir)
  local xMin, xMax = math.min(gx, backX), math.max(gx, backX)

  -- Ground shadow inside the goal mouth
  love.graphics.setColor(0.05, 0.08, 0.1, 0.42)
  love.graphics.rectangle("fill", xMin, y0, xMax - xMin, y1 - y0)
  -- Ground net frame (base rail on turf)
  love.graphics.setColor(0.78, 0.82, 0.86, 0.85)
  love.graphics.line(gx, y0, backX, y0, backX, y1, gx, y1)

  -- Back net wall (sloped vertical mesh with live spring bulge)
  love.graphics.setColor(0.07, 0.1, 0.14, 0.45)
  love.graphics.polygon("fill", backX, y0, backX, y1, topBackX, tbY1, topBackX, tbY0)
  love.graphics.setColor(0.9, 0.94, 0.96, 0.5)
  -- Vertical strands (bow outward at mid-height around impact y)
  for fy = 0, 1, 0.125 do
    local yB = y0 + (y1 - y0) * fy
    local yT = tbY0 + (tbY1 - tbY0) * fy
    local pts = {}
    for fh = 0, 1, 0.25 do
      local x = backX + (topBackX - backX) * fh + netOffset(dir, net, yB, fh)
      local y = yB + (yT - yB) * fh
      pts[#pts + 1] = x; pts[#pts + 1] = y
    end
    love.graphics.line(pts)
  end
  -- Horizontal strands (curve outward around impact y)
  for fh = 0, 1, 0.25 do
    local pts = {}
    for fy = 0, 1, 0.125 do
      local yB = y0 + (y1 - y0) * fy
      local yT = tbY0 + (tbY1 - tbY0) * fy
      local x = backX + (topBackX - backX) * fh + netOffset(dir, net, yB, fh)
      local y = yB + (yT - yB) * fh
      pts[#pts + 1] = x; pts[#pts + 1] = y
    end
    love.graphics.line(pts)
  end

  -- Far (top) side net wall
  local topBulge = net and (net.bulge * 0.3) or 0
  love.graphics.setColor(0.08, 0.12, 0.16, 0.35)
  love.graphics.polygon("fill", gx, y0, backX, y0, topBackX, tbY0, gx, y0 - gh)
  love.graphics.setColor(0.9, 0.94, 0.96, 0.48)
  for f = 0.2, 0.8, 0.2 do
    local bx = gx + (backX - gx) * f
    local tx = gx + (topBackX - gx) * f
    local ty = (y0 - gh) + (tbY0 - (y0 - gh)) * f
    local midY = (y0 + ty) * 0.5 - topBulge * math.sin(f * math.pi)
    love.graphics.line(bx, y0, (bx + tx) * 0.5, midY, tx, ty)
  end
  for f = 0.25, 0.75, 0.25 do
    local ly = y0 - gh * f
    local rx = backX + (topBackX - backX) * f
    local ry = y0 + (tbY0 - y0) * f
    love.graphics.line(gx, ly, rx, ry)
  end
  -- Far support stanchion bar
  love.graphics.setColor(0.82, 0.86, 0.9, 0.9)
  love.graphics.line(gx, y0 - gh, topBackX, tbY0, backX, y0)
  love.graphics.line(topBackX, tbY0, topBackX, tbY1)

  -- Far (top) vertical goal post
  drawPostVertical(gx, y0, gh)
end

-- Front/roof half of 2.5D goal (drawn OVER players & low balls so shots go INSIDE the net & UNDER crossbar!)
local function drawGoalFront(dir, net)
  local gx, y0, y1, backX, topBackX, gh, tbY0, tbY1 = goalGeom(dir)
  local roofRipple = net and (net.bulge * 0.25) or 0

  -- Roof net (semi-transparent mesh over top of goal)
  love.graphics.setColor(0.92, 0.96, 1, 0.14)
  love.graphics.polygon("fill", gx, y0 - gh, gx, y1 - gh, topBackX, tbY1, topBackX, tbY0)
  love.graphics.setColor(0.92, 0.96, 1, 0.42)
  for f = 0.125, 0.875, 0.125 do
    local yF = (y0 - gh) + (y1 - y0) * f
    local yB = tbY0 + (tbY1 - tbY0) * f
    local midY = (yF + yB) * 0.5 - roofRipple
    love.graphics.line(gx, yF, (gx + topBackX) * 0.5, midY, topBackX + netOffset(dir, net, y0 + (y1 - y0)*f, 1), yB)
  end
  for f = 0.25, 0.75, 0.25 do
    local xL = gx + (topBackX - gx) * f
    local yT0 = (y0 - gh) + (tbY0 - (y0 - gh)) * f - roofRipple * math.sin(f * math.pi)
    local yT1 = (y1 - gh) + (tbY1 - (y1 - gh)) * f - roofRipple * math.sin(f * math.pi)
    love.graphics.line(xL, yT0, xL, yT1)
  end

  -- Near (bottom) side net wall (drawn translucent over ball/players inside the net)
  local botBulge = net and (net.bulge * 0.3) or 0
  love.graphics.setColor(0.08, 0.12, 0.16, 0.22)
  love.graphics.polygon("fill", gx, y1, backX, y1, topBackX, tbY1, gx, y1 - gh)
  love.graphics.setColor(0.92, 0.96, 1, 0.46)
  for f = 0.2, 0.8, 0.2 do
    local bx = gx + (backX - gx) * f
    local tx = gx + (topBackX - gx) * f
    local ty = (y1 - gh) + (tbY1 - (y1 - gh)) * f
    local midY = (y1 + ty) * 0.5 + botBulge * math.sin(f * math.pi)
    love.graphics.line(bx, y1, (bx + tx) * 0.5, midY, tx, ty)
  end
  for f = 0.25, 0.75, 0.25 do
    local ly = y1 - gh * f
    local rx = backX + (topBackX - backX) * f
    local ry = y1 + (tbY1 - y1) * f
    love.graphics.line(gx, ly, rx, ry)
  end
  -- Near support stanchion bar
  love.graphics.setColor(0.86, 0.9, 0.94, 0.95)
  love.graphics.line(gx, y1 - gh, topBackX, tbY1, backX, y1)

  -- Crossbar (thick 3px shaded horizontal-in-world bar connecting top of both posts)
  love.graphics.setColor(0.55, 0.6, 0.66, 1)
  love.graphics.rectangle("fill", gx + 1, y0 - gh, 1, y1 - y0 + 2)
  love.graphics.setColor(0.98, 0.99, 1, 1)
  love.graphics.rectangle("fill", gx - 1, y0 - gh - 1, 2, y1 - y0 + 2)

  -- Near (bottom) vertical goal post
  drawPostVertical(gx, y1, gh)

  -- Crisp white top-corner joints
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.rectangle("fill", gx - 1, y0 - gh - 1, 3, 3)
  love.graphics.rectangle("fill", gx - 1, y1 - gh - 1, 3, 3)
end

function S.drawGoalsBack(nets)
  love.graphics.setLineStyle("rough"); love.graphics.setLineWidth(1)
  drawGoalBack(-1, nets and nets[1])
  drawGoalBack(1, nets and nets[2])
  love.graphics.setColor(1, 1, 1, 1)
end

function S.drawGoalsFront(nets)
  love.graphics.setLineStyle("rough"); love.graphics.setLineWidth(1)
  drawGoalFront(-1, nets and nets[1])
  drawGoalFront(1, nets and nets[2])
  love.graphics.setColor(1, 1, 1, 1)
end

local function cornerFlag(x, y, dx, dy)
  love.graphics.setColor(0.95, 0.95, 0.95, 1)
  love.graphics.rectangle("fill", x, y - 7, 1, 8)
  love.graphics.setColor(0.95, 0.2, 0.2, 1)
  love.graphics.polygon("fill", x + 1, y - 7, x + 1 + dx * 5, y - 5, x + 1, y - 3)
  love.graphics.setColor(1, 0.9, 0.2, 1)
  love.graphics.rectangle("fill", x + 1, y - 6, 2, 1)
end

local function floodlights()
  for _, p in ipairs{ {-46,-46}, {W+46,-46}, {-46,H+46}, {W+46,H+46} } do
    love.graphics.setColor(0.25, 0.28, 0.34, 1); love.graphics.rectangle("fill", p[1] - 2, p[2] - 14, 4, 28)
    love.graphics.setColor(1, 1, 0.88, 1);       love.graphics.rectangle("fill", p[1] - 7, p[2] - 18, 14, 5)
    for r = 120, 36, -28 do
      love.graphics.setColor(1, 1, 0.82, 0.05); love.graphics.circle("fill", p[1], p[2], r)
    end
  end
end

-- Empty stadium stands (same tiered architecture & seat rows, zero spectators)
local function standHEmpty(th, x0, y0, x1, y1)
  local row = 0
  for y = y0, y1 - 4, 5 do
    row = row + 1
    love.graphics.setColor(c((row % 2 == 0) and th.tierA or th.tierB))
    love.graphics.rectangle("fill", x0, y, x1 - x0, 5)
    for x = x0 + 2, x1 - 4, 4 do
      local aisle = ((x - x0) % 92) < 7
      if aisle then
        love.graphics.setColor(0.55, 0.58, 0.64, 0.28)
        love.graphics.rectangle("fill", x, y + 1, 3, 3)
      else
        love.graphics.setColor(0.22, 0.34, 0.52, 0.65)
        love.graphics.rectangle("fill", x, y + 2, 3, 2)
      end
    end
  end
end

local function standVEmpty(th, x0, y0, x1, y1)
  local col = 0
  for x = x0, x1 - 4, 5 do
    col = col + 1
    love.graphics.setColor(c((col % 2 == 0) and th.tierA or th.tierB))
    love.graphics.rectangle("fill", x, y0, 5, y1 - y0)
    for y = y0 + 2, y1 - 4, 4 do
      local aisle = ((y - y0) % 84) < 7
      if aisle then
        love.graphics.setColor(0.55, 0.58, 0.64, 0.28)
        love.graphics.rectangle("fill", x + 1, y, 3, 3)
      else
        love.graphics.setColor(0.22, 0.34, 0.52, 0.65)
        love.graphics.rectangle("fill", x + 2, y, 2, 3)
      end
    end
  end
end

-- Pixel pine tree helper for Mountain & Backyard venues
local function drawPine(x, y, snow)
  love.graphics.setColor(0.32, 0.22, 0.14, 1)
  love.graphics.rectangle("fill", x - 1, y - 3, 3, 5)
  local g1 = snow and { 0.20, 0.42, 0.32, 1 } or { 0.12, 0.40, 0.20, 1 }
  local g2 = snow and { 0.88, 0.94, 0.98, 1 } or { 0.18, 0.52, 0.26, 1 }
  love.graphics.setColor(g1)
  love.graphics.polygon("fill", x - 7, y - 3, x + 7, y - 3, x, y - 14)
  love.graphics.polygon("fill", x - 5, y - 10, x + 5, y - 10, x, y - 20)
  love.graphics.setColor(g2)
  love.graphics.polygon("fill", x - 4, y - 12, x + 4, y - 12, x, y - 20)
end

-- Nepal Mountain Football Ground surround (Himalayan peaks, terraced hills, pine trees, prayer flags)
local function buildMountainSurround(weather)
  local snow = (weather == "snow")
  local rain = (weather == "rainy")
  -- Alpine valley / rocky hill base
  local hillCol = snow and { 0.72, 0.78, 0.84, 1 } or (rain and { 0.16, 0.30, 0.20, 1 } or { 0.22, 0.42, 0.22, 1 })
  love.graphics.setColor(hillCol)
  love.graphics.rectangle("fill", -OX, -OY, W + 2*OX, H + 2*OY)
  -- North sky strip + majestic Himalayan mountain range
  local skyCol = snow and { 0.64, 0.74, 0.86, 1 } or (rain and { 0.22, 0.28, 0.36, 1 } or { 0.36, 0.66, 0.92, 1 })
  love.graphics.setColor(skyCol)
  love.graphics.rectangle("fill", -OX, -OY, W + 2*OX, 94)
  -- Distant Himalayan peaks with crisp snow caps
  for px = -120, W + 140, 110 do
    local ph = 48 + ((px * 13) % 28)
    love.graphics.setColor(0.32, 0.38, 0.48, 1)
    love.graphics.polygon("fill", px - 72, -56, px + 72, -56, px, -56 - ph)
    love.graphics.setColor(0.92, 0.96, 1.00, 1)
    love.graphics.polygon("fill", px - 26, -56 - ph * 0.56, px + 26, -56 - ph * 0.56, px, -56 - ph)
  end
  -- Foreground green/snowy terraced hills along North & South
  love.graphics.setColor(snow and { 0.78, 0.84, 0.90, 1 } or { 0.20, 0.48, 0.24, 1 })
  love.graphics.rectangle("fill", -OX, -62, W + 2*OX, 28)
  love.graphics.setColor(snow and { 0.66, 0.72, 0.80, 1 } or { 0.16, 0.38, 0.19, 1 })
  love.graphics.rectangle("fill", -OX, H + 34, W + 2*OX, 116)
  -- Dirt/gravel mountain path apron around the pitch
  love.graphics.setColor(snow and { 0.76, 0.80, 0.86, 1 } or (rain and { 0.34, 0.28, 0.22, 1 } or { 0.54, 0.44, 0.32, 1 }))
  love.graphics.rectangle("fill", -34, -34, W + 68, H + 68)
  -- Colorful Nepali / Himalayan prayer flags (lungta) strung across North touchline!
  local pCols = { {0.18,0.45,0.92,1}, {0.96,0.96,0.96,1}, {0.86,0.16,0.20,1}, {0.14,0.68,0.28,1}, {0.96,0.82,0.16,1} }
  love.graphics.setColor(0.28, 0.22, 0.16, 1)
  love.graphics.line(-24, -44, W + 24, -44)
  for fx = -20, W + 16, 14 do
    local sag = math.floor(math.sin((fx % 140) / 140 * math.pi) * 4)
    love.graphics.setColor(pCols[(math.floor(fx / 14) % #pCols) + 1])
    love.graphics.rectangle("fill", fx, -44 + sag, 9, 7)
  end
  -- Pine trees framing the ground
  for tx = -90, W + 90, 64 do
    drawPine(tx, -42, snow)
    drawPine(tx + 24, H + 58, snow)
  end
  for ty = 10, H - 10, 72 do
    drawPine(-64, ty, snow)
    drawPine(W + 64, ty, snow)
  end
end

-- Basantapur Street Football (Kathmandu Newari terracotta brick & pagoda architecture)
local function buildBasantapurSurround(weather)
  local snow = (weather == "snow")
  local rain = (weather == "rainy")
  -- Warm Newari terracotta brick Durbar Square paving
  local bA = snow and { 0.66, 0.62, 0.60, 1 } or (rain and { 0.38, 0.20, 0.15, 1 } or { 0.56, 0.28, 0.20, 1 })
  local bB = snow and { 0.72, 0.68, 0.66, 1 } or (rain and { 0.32, 0.16, 0.12, 1 } or { 0.48, 0.23, 0.16, 1 })
  love.graphics.setColor(bA)
  love.graphics.rectangle("fill", -OX, -OY, W + 2*OX, H + 2*OY)
  -- Crisp brick paving grid around the pitch
  love.graphics.setColor(bB)
  for by = -OY, H + OY, 12 do
    for bx = -OX + ((by / 12) % 2) * 10, W + OX, 20 do
      love.graphics.rectangle("fill", bx, by, 18, 10)
    end
  end
  -- North traditional Newari Pagoda temple facades & carved dark-wood balconies
  for px = -40, W + 20, 160 do
    -- Terracotta temple brick wall
    love.graphics.setColor(0.52, 0.18, 0.14, 1)
    love.graphics.rectangle("fill", px, -110, 128, 72)
    -- Tiered Newari pagoda roofs (sloped dark terracotta + golden ridge)
    love.graphics.setColor(snow and { 0.86, 0.90, 0.94, 1 } or { 0.26, 0.12, 0.10, 1 })
    love.graphics.polygon("fill", px - 12, -82, px + 140, -82, px + 126, -100, px + 2, -100)
    love.graphics.polygon("fill", px + 8, -102, px + 120, -102, px + 104, -120, px + 24, -120)
    -- Golden gajur pinnacle
    love.graphics.setColor(0.96, 0.80, 0.18, 1)
    love.graphics.rectangle("fill", px + 62, -128, 4, 8)
    -- Carved dark-wood Newari lattice windows (ankhijhyal)
    love.graphics.setColor(0.18, 0.10, 0.06, 1)
    for wx = px + 16, px + 100, 32 do
      love.graphics.rectangle("fill", wx, -72, 18, 22)
      love.graphics.setColor(0.72, 0.48, 0.22, 0.7)
      love.graphics.rectangle("line", wx + 2, -70, 14, 18)
      love.graphics.setColor(0.18, 0.10, 0.06, 1)
    end
  end
  -- Side stone plinths / steps on West, East & South
  love.graphics.setColor(0.42, 0.38, 0.34, 1)
  love.graphics.rectangle("fill", -52, -32, 16, H + 64)
  love.graphics.rectangle("fill", W + 36, -32, 16, H + 64)
  love.graphics.rectangle("fill", -36, H + 34, W + 72, 18)
  -- Marigold & crimson street bunting along South edge
  for bx = -20, W + 10, 18 do
    love.graphics.setColor((bx % 36 == 0) and { 0.98, 0.62, 0.08, 1 } or { 0.86, 0.12, 0.22, 1 })
    love.graphics.rectangle("fill", bx, H + 28, 10, 5)
  end
end

-- Backyard Football (neighborhood house, brick garden walls, wooden picket fence, trees)
local function buildBackyardSurround(weather)
  local snow = (weather == "snow")
  local rain = (weather == "rainy")
  -- Outer neighborhood yard grass
  love.graphics.setColor(snow and { 0.74, 0.80, 0.86, 1 } or (rain and { 0.18, 0.36, 0.18, 1 } or { 0.26, 0.50, 0.22, 1 }))
  love.graphics.rectangle("fill", -OX, -OY, W + 2*OX, H + 2*OY)
  -- Neighborhood house along North side
  love.graphics.setColor(0.84, 0.78, 0.68, 1) -- warm stucco wall
  love.graphics.rectangle("fill", 120, -112, W - 240, 74)
  -- Sloped house roof
  love.graphics.setColor(snow and { 0.88, 0.92, 0.96, 1 } or { 0.54, 0.24, 0.18, 1 })
  love.graphics.polygon("fill", 96, -104, W - 96, -104, W - 140, -138, 140, -138)
  -- House windows & back porch door
  for wx = 170, W - 210, 120 do
    love.graphics.setColor(0.24, 0.42, 0.58, 1)
    love.graphics.rectangle("fill", wx, -92, 34, 24)
    love.graphics.setColor(0.94, 0.94, 0.92, 1)
    love.graphics.rectangle("line", wx, -92, 34, 24)
    love.graphics.line(wx + 17, -92, wx + 17, -68)
  end
  love.graphics.setColor(0.38, 0.22, 0.12, 1)
  love.graphics.rectangle("fill", W/2 - 18, -82, 36, 44)
  -- Brick garden walls on West & East
  love.graphics.setColor(0.58, 0.30, 0.22, 1)
  love.graphics.rectangle("fill", -46, -42, 14, H + 84)
  love.graphics.rectangle("fill", W + 32, -42, 14, H + 84)
  -- Wooden picket fence along South edge
  love.graphics.setColor(0.76, 0.64, 0.46, 1)
  love.graphics.rectangle("fill", -36, H + 30, W + 72, 4)
  for fx = -32, W + 32, 14 do
    love.graphics.rectangle("fill", fx, H + 24, 6, 16)
  end
  -- Backyard trees & hedges
  for tx = -80, W + 80, 96 do
    if tx < 90 or tx > W - 90 then drawPine(tx, -54, snow) end
    drawPine(tx + 30, H + 66, snow)
  end
end

-- match.static = canvas. themeIndex, venueId, weatherId, stadiumId all optional (backward-compatible).
function S.build(match, themeIndex, venueId, weatherId, stadiumId)
  local stDef = Env.getStadium(stadiumId or match.stadiumId)
  match.stadiumId = stDef.id
  match.themeIndex = themeIndex or match.themeIndex or stDef.themeIdx or S.themeFor(match.teams[1])
  local venue = venueId or match.venue or "packed_stadium"
  local weather = weatherId or match.weather or "sunny"
  local wDef = Env.getWeather(weather)
  local wKind = wDef.kind or "sunny"
  match.venue, match.weather = venue, weather
  local th = S.themes[match.themeIndex]
  local t1, t2 = match.teams[1], match.teams[2]
  math.randomseed(t1.id * 31 + t2.id)       -- deterministic crowd/puddles per matchup
  local cv = love.graphics.newCanvas(W + 2*OX, H + 2*OY)
  cv:setFilter("nearest", "nearest")
  love.graphics.setCanvas(cv)
  love.graphics.clear(c(th.bg))
  love.graphics.origin(); love.graphics.translate(OX, OY)
  love.graphics.setLineStyle("rough"); love.graphics.setLineWidth(1)

  local isProStadium = (venue == "packed_stadium" or venue == "empty_stadium")
  if venue == "packed_stadium" then
    standH(th, -104, -92, W/2, -36, t1.home.jersey)
    standH(th, W/2, -92, W + 104, -36, t2.home.jersey)
    standH(th, -104, H + 36, W/2, H + 92, t1.home.jersey)
    standH(th, W/2, H + 36, W + 104, H + 92, t2.home.jersey)
    standV(th, -104, -36, -36, H + 36, t1.home.jersey)
    standV(th, W + 36, -36, W + 104, H + 36, t2.home.jersey)
  elseif venue == "empty_stadium" then
    standHEmpty(th, -104, -92, W + 104, -36)
    standHEmpty(th, -104, H + 36, W + 104, H + 92)
    standVEmpty(th, -104, -36, -36, H + 36)
    standVEmpty(th, W + 36, -36, W + 104, H + 36)
  elseif venue == "mountain" then
    buildMountainSurround(weather)
  elseif venue == "basantapur" then
    buildBasantapurSurround(weather)
  elseif venue == "backyard" then
    buildBackyardSurround(weather)
  elseif venue == "community" then
    local isSnow = (wKind == "snow")
    love.graphics.setColor(isSnow and { 0.74, 0.80, 0.86, 1 } or { 0.22, 0.46, 0.24, 1 })
    love.graphics.rectangle("fill", -OX, -OY, W + 2*OX, H + 2*OY)
    for bx = 120, W - 260, 260 do
      love.graphics.setColor(0.46, 0.34, 0.22, 1)
      love.graphics.rectangle("fill", bx, -64, 160, 26)
      love.graphics.setColor(0.32, 0.22, 0.14, 1)
      for r = 0, 3 do love.graphics.rectangle("fill", bx + 4, -60 + r * 6, 152, 2) end
    end
    for tx = -80, W + 80, 84 do
      drawPine(tx, -54, isSnow)
      drawPine(tx + 28, H + 60, isSnow)
    end
  end

  -- Layer our crisp 16-bit generated pixel-art panorama along the North horizon!
  drawNorthPanorama((venue == "community") and "backyard" or venue, weather)

  if isProStadium then
    -- Outer roof overhang / structural rim so the stadium feels compact & enclosed
    love.graphics.setColor(weather == "snow" and { 0.72, 0.78, 0.86, 1 } or c(th.roof))
    love.graphics.rectangle("fill", -OX, -OY, W + 2*OX, OY - 90)
    love.graphics.rectangle("fill", -OX, H + 90, W + 2*OX, OY - 90)
    love.graphics.rectangle("fill", -OX, -90, OX - 102, H + 180)
    love.graphics.rectangle("fill", W + 102, -90, OX - 102, H + 180)
    love.graphics.setColor(0.45, 0.5, 0.58, 0.45)
    love.graphics.rectangle("line", -102, -90, W + 204, H + 180)
    for rx = -80, W + 80, 64 do
      love.graphics.setColor(0.36, 0.40, 0.48, 0.7)
      love.graphics.rectangle("fill", rx, -96, 3, 8)
      love.graphics.rectangle("fill", rx, H + 88, 3, 8)
    end
    for _, fx in ipairs{ 80, W * 0.34, W * 0.66, W - 80 } do
      love.graphics.setColor(0.30, 0.34, 0.42, 1)
      love.graphics.rectangle("fill", fx - 6, -124, 12, 34)
      love.graphics.setColor(0.18, 0.22, 0.28, 1)
      love.graphics.rectangle("fill", fx - 4, -120, 8, 28)
      love.graphics.setColor(0.98, 0.99, 0.90, 1)
      love.graphics.rectangle("fill", fx - 14, -134, 28, 11)
      love.graphics.setColor(1, 1, 0.88, 0.14)
      love.graphics.circle("fill", fx, -128, 34)
    end
    love.graphics.setColor(c(th.concrete))
    love.graphics.rectangle("fill", -36, -36, W + 72, H + 72)
    love.graphics.setColor(0.58, 0.62, 0.68, 0.55)
    love.graphics.rectangle("line", -36, -36, W + 72, H + 72)
  end

  if venue == "packed_stadium" then
    for sx = 20, W - 20, 96 do
      if sx < W/2 - 122 or sx > W/2 + 122 then
        love.graphics.setColor(0.98, 0.52, 0.10, 1)
        love.graphics.rectangle("fill", sx, -35, 4, 5)
        love.graphics.setColor(0.90, 0.72, 0.56, 1)
        love.graphics.rectangle("fill", sx + 1, -37, 2, 2)
        love.graphics.setColor(0.12, 0.14, 0.18, 1)
        love.graphics.rectangle("fill", sx + 44, -34, 4, 4)
        love.graphics.setColor(0.75, 0.80, 0.88, 1)
        love.graphics.rectangle("fill", sx + 45, -33, 2, 2)
      end
    end
    local bPairs = {
      { t1.home.jersey, t1.home.jersey2 }, { th.boards[1], "#ffffff" },
      { t1.home.jersey, "#f5c518" },       { t2.home.jersey, t2.home.jersey2 },
      { th.boards[2], "#111827" },         { t2.home.jersey, "#ffffff" },
    }
    local nH = math.floor((W + 48) / 64)
    for i = 0, nH do
      local bx = -24 + i * 64
      local pTop = bPairs[(i < nH / 2) and (i % 3 + 1) or (i % 3 + 4)]
      local pBot = bPairs[(i < nH / 2) and ((i + 1) % 3 + 1) or ((i + 1) % 3 + 4)]
      bannerH(bx, -37, 56, 6, pTop[1], pTop[2])
      bannerH(bx, H + 31, 56, 6, pBot[1], pBot[2])
    end
    local nV = math.floor((H + 36) / 64)
    for i = 0, nV do
      local by = -18 + i * 64
      bannerV(-38, by, 6, 54, t1.home.jersey, t1.home.jersey2)
      bannerV(W + 32, by, 6, 54, t2.home.jersey, t2.home.jersey2)
    end
  end

  -- Pitch surface colors adapted to Global Stadium + Venue + 6 Weathers!
  local turfA, turfB
  if venue == "basantapur" then
    turfA = (wKind == "snow") and { 0.82, 0.86, 0.90, 1 } or ((wKind == "rain") and { 0.42, 0.26, 0.21, 1 } or { 0.62, 0.38, 0.30, 1 })
    turfB = (wKind == "snow") and { 0.76, 0.82, 0.88, 1 } or ((wKind == "rain") and { 0.38, 0.23, 0.18, 1 } or { 0.56, 0.34, 0.26, 1 })
  elseif wKind == "snow" then
    turfA = (wDef.intensity < 0.7) and { 0.68, 0.80, 0.78, 1 } or { 0.86, 0.91, 0.95, 1 }
    turfB = (wDef.intensity < 0.7) and { 0.62, 0.74, 0.73, 1 } or { 0.80, 0.86, 0.92, 1 }
  elseif wKind == "rain" then
    turfA = { 0.16, 0.44, 0.22, 1 }
    turfB = { 0.13, 0.39, 0.19, 1 }
  elseif wKind == "cloudy" then
    turfA = { 0.24, 0.56, 0.30, 1 }
    turfB = { 0.21, 0.51, 0.27, 1 }
  elseif venue == "mountain" then
    turfA = { 0.28, 0.62, 0.28, 1 }
    turfB = { 0.24, 0.56, 0.25, 1 }
  elseif venue == "backyard" or venue == "community" then
    turfA = { 0.32, 0.64, 0.26, 1 }
    turfB = { 0.29, 0.59, 0.24, 1 }
  else
    turfA = c(stDef.grassA or th.grassA)
    turfB = c(stDef.grassB or th.grassB)
  end

  for i = 0, math.ceil((W + 36)/th.stripe) do
    local gx = -18 + i * th.stripe
    local gw = math.min(th.stripe, (W + 18) - gx)
    if gw > 0 then
      love.graphics.setColor((i % 2 == 0) and turfA or turfB)
      love.graphics.rectangle("fill", gx, -18, gw, H + 36)
    end
  end
  for j = 0, math.ceil((H + 36) / 68), 2 do
    love.graphics.setColor(1, 1, 1, 0.03)
    love.graphics.rectangle("fill", -18, -18 + j * 68, W + 36, 34)
  end

  -- Realistic weather surface details: sideline puddles in rain OR frosty trim in snow
  match.puddles = {}
  if wKind == "rain" then
    -- Subtle wet sheen along mowing stripes
    for sx = 12, W - 20, 90 do
      love.graphics.setColor(0.55, 0.72, 0.90, 0.05)
      love.graphics.rectangle("fill", sx, 0, 26, H)
    end
    -- Just a few natural puddles on the outer apron/sidelines outside the playing pitch
    local spots = {
      { 180, -10, 14, 4 },
      { W - 210, -11, 16, 4 },
      { 260, H + 10, 15, 4 },
      { W - 320, H + 11, 14, 4 },
      { -10, H * 0.28, 5, 13 },
      { W + 10, H * 0.72, 5, 14 },
    }
    for i, sp in ipairs(spots) do
      local px, py, rx, ry = sp[1], sp[2], sp[3], sp[4]
      match.puddles[i] = { x = px, y = py, rx = rx, ry = ry }
      -- 1) Dark wet saturation rim
      love.graphics.setColor(0.05, 0.14, 0.08, 0.34)
      love.graphics.ellipse("fill", px, py, rx + 3, ry + 2)
      -- 2) Reflective puddle water
      love.graphics.setColor(0.18, 0.34, 0.48, 0.46)
      love.graphics.ellipse("fill", px, py, rx, ry)
      -- 3) Sky-reflecting inner core & pixel glint
      love.graphics.setColor(0.46, 0.66, 0.84, 0.30)
      love.graphics.ellipse("fill", px - 1, py - 1, rx * 0.62, ry * 0.52)
      love.graphics.setColor(0.86, 0.94, 1.00, 0.45)
      love.graphics.rectangle("fill", math.floor(px - rx * 0.35), math.floor(py - ry * 0.25), math.max(2, math.floor(rx * 0.35)), 1)
    end
  elseif wKind == "snow" then
    -- Clean, crisp snow-covered pitch (zero oval blobs cluttering the turf; subtle frosty touchline trim only)
    love.graphics.setColor(0.95, 0.98, 1.00, 0.45)
    love.graphics.rectangle("fill", -18, -18, W + 36, 3)
    love.graphics.rectangle("fill", -18, H + 15, W + 36, 3)
  end

  love.graphics.setColor(0, 0, 0, 0.22)
  love.graphics.rectangle("line", -18, -18, W + 36, H + 36)

  if isProStadium then
    local B = th.boards
    local bw = 34
    for i = 0, math.ceil((W + 44) / bw) do
      local bx = -22 + i * bw
      local col = B[i % #B + 1]
      adBoardH(bx, H + 21, bw - 1, 7, col)
      if bx + bw < W/2 - 118 or bx > W/2 + 118 or (bx > W/2 - 18 and bx + bw < W/2 + 18) then
        adBoardH(bx, -28, bw - 1, 7, B[(i + 2) % #B + 1])
      end
    end
    for i = 0, math.ceil((H + 40) / bw) do
      local by = -20 + i * bw
      adBoardV(-31, by, 7, bw - 1, B[(i + 1) % #B + 1])
      adBoardV(W + 24, by, 7, bw - 1, B[(i + 3) % #B + 1])
    end
    drawBench(W/2 - 110, -32, 82, 13, t1, th)
    drawBench(W/2 + 28, -32, 82, 13, t2, th)
  end

  -- Pitch markings (high-contrast orange-red winter paint in Snow so lines stay crystal clear!)
  love.graphics.setColor((wKind == "snow") and { 0.94, 0.36, 0.12, 0.95 } or c(th.line))
  love.graphics.rectangle("line", 0, 0, W, H)
  love.graphics.line(W/2, 0, W/2, H)
  love.graphics.circle("line", W/2, H/2, 46)
  love.graphics.rectangle("fill", W/2 - 1, H/2 - 1, 3, 3)

  -- Penalty boxes, 6-yard boxes, penalty spots, and D-arcs
  local penW, penH = Match.PEN_W, Match.PEN_HALF
  for _, s in ipairs{ 0, 1 } do
    local bx, d = (s == 0) and 0 or W, (s == 0) and 1 or -1
    love.graphics.rectangle("line", (s == 0) and 0 or W - penW, H/2 - penH, penW, penH * 2)
    love.graphics.rectangle("line", (s == 0) and 0 or W - 40, H/2 - 60, 40, 120)
    love.graphics.rectangle("fill", bx + d*76 - 1, H/2 - 1, 3, 3)
    -- penalty arc (D) outside the box
    local a0 = (s == 0) and -0.68 or (math.pi - 0.68)
    local a1 = (s == 0) and 0.68 or (math.pi + 0.68)
    love.graphics.arc("line", "open", bx + d*76, H/2, 46, a0, a1)
  end

  -- Corner arcs & corner flags
  love.graphics.arc("line", "open", 0, 0, 10, 0, math.pi/2)
  love.graphics.arc("line", "open", W, 0, 10, math.pi/2, math.pi)
  love.graphics.arc("line", "open", W, H, 10, math.pi, math.pi*1.5)
  love.graphics.arc("line", "open", 0, H, 10, math.pi*1.5, math.pi*2)
  cornerFlag(0, 0, 1, 1)
  cornerFlag(W, 0, -1, 1)
  cornerFlag(0, H, 1, -1)
  cornerFlag(W, H, -1, -1)

  -- Goals are drawn live via S.drawGoalsBack(match.net) and S.drawGoalsFront(match.net) so nets ripple on impact!

  if isProStadium and th.lights then floodlights() end

  love.graphics.setCanvas(); love.graphics.setColor(1, 1, 1, 1)
  match.static = cv
end
return S
