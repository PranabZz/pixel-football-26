-- game/env_ui.lua — Visual Global Stadium (7), Weather (6) & Venue (6) selection screen with live pixel preview (426x240).
local Pix    = require("src.ui.pixfont")
local Env    = require("src.data.environment")
local MenuUI = require("src.ui.menu_ui")

local UI = {}
local UW, UH = 426, 240
local imgCache = {}

local function getVenueImage(venueId)
  local key = (venueId == "community") and "backyard" or venueId
  if imgCache[key] ~= nil then return imgCache[key] or nil end
  local path = "assets/venues/" .. tostring(key) .. ".png"
  if love and love.filesystem and love.filesystem.getInfo and love.filesystem.getInfo(path) then
    local ok, img = pcall(love.graphics.newImage, path)
    if ok and img then
      img:setFilter("nearest", "nearest")
      imgCache[key] = img
      return img
    end
  end
  imgCache[key] = false
  return nil
end

local function drawMiniScene(x, y, w, h, venueId, weatherId, tick)
  local wDef = Env.getWeather(weatherId)
  local kind = wDef.kind or "sunny"
  local inten = wDef.intensity or 1
  local img = getVenueImage(venueId)
  if img then
    local iw, ih = img:getDimensions()
    love.graphics.setColor(1, 1, 1, 1)
    if kind == "rain" then love.graphics.setColor(0.68, 0.76, 0.88, 1)
    elseif kind == "cloudy" then love.graphics.setColor(0.82, 0.86, 0.92, 1)
    elseif kind == "snow" then love.graphics.setColor(0.92, 0.96, 1.00, 1) end
    love.graphics.draw(img, x, y, 0, w / iw, h / ih)
    local t = tick or 0
    if kind == "rain" then
      love.graphics.setColor(0.06, 0.12, 0.22, 0.16 + 0.12 * inten)
      love.graphics.rectangle("fill", x, y, w, h)
      love.graphics.setColor(0.76, 0.90, 1.00, 0.72)
      for i = 1, math.floor(10 + 10 * inten) do
        local rx = x + ((i * 19 + t * 32) % math.max(4, w - 4))
        local ry = y + ((i * 13 + t * 78) % math.max(4, h - 6))
        love.graphics.line(rx, ry, rx - 2, ry + 5)
      end
    elseif kind == "snow" then
      love.graphics.setColor(0.84, 0.91, 0.98, 0.18 + 0.18 * inten)
      love.graphics.rectangle("fill", x, y + math.floor(h * 0.54), w, h - math.floor(h * 0.54))
      love.graphics.setColor(1, 1, 1, 0.92)
      for i = 1, math.floor(10 + 10 * inten) do
        local sx = x + ((i * 17 + math.sin(t * 2 + i) * 4) % math.max(4, w - 3))
        local sy = y + ((i * 11 + t * 18) % math.max(4, h - 3))
        love.graphics.rectangle("fill", math.floor(sx), math.floor(sy), 2, 2)
      end
      love.graphics.setColor(1.0, 0.48, 0.08, 1)
      love.graphics.rectangle("fill", x + math.floor(w / 2) - 1, y + math.floor(h * 0.76), 3, 3)
    elseif kind == "cloudy" then
      love.graphics.setColor(0.08, 0.12, 0.20, 0.18)
      love.graphics.rectangle("fill", x, y, w, h)
    end
    love.graphics.setColor(1, 1, 1, 1)
    return
  end
  love.graphics.setColor(0.16, 0.46, 0.22, 1)
  love.graphics.rectangle("fill", x, y, w, h)
end

function UI.draw(weatherIdx, venueIdx, stadiumIdx, section, tick)
  Pix.ditherBg(UW, UH)
  Pix.arcadeTitle("STADIUM & WEATHER", 0, 5, 2, "center", UW)

  local wKey = Env.WEATHER_KEYS[weatherIdx] or "sunny"
  local vKey = Env.VENUE_KEYS[venueIdx] or "packed_stadium"
  local sKey = Env.STADIUM_KEYS[stadiumIdx or 7] or "global_crown"
  local wDef = Env.getWeather(wKey)
  local vDef = Env.getVenue(vKey)
  local sDef = Env.getStadium(sKey)

  -- Section 1: Global Stadium Selector Bar (top-left)
  local sec1 = (section == 1)
  Pix.print("1. GLOBAL STADIUM (" .. sDef.region .. ")", 12, 24, 1, sec1 and { 1, 0.94, 0.28, 1 } or { 0.68, 0.84, 1, 1 }, "left", 244, true)
  Pix.box(12, 34, 244, 18, sec1 and { 0.12, 0.28, 0.46, 1 } or { 0.06, 0.09, 0.16, 0.96 }, sec1 and { 1, 0.92, 0.22, 1 } or { 0.26, 0.42, 0.62, 1 })
  Pix.print(Pix.fit("< " .. sDef.name .. " >", 232, 1, 1), 18, 40, 1, sec1 and { 1, 0.94, 0.30, 1 } or { 0.94, 0.96, 1, 1 }, "center", 232, true)

  -- Section 2: 6 Weathers (3x2 compact grid)
  local sec2 = (section == 2)
  Pix.print("2. WEATHER", 12, 57, 1, sec2 and { 1, 0.94, 0.28, 1 } or { 0.68, 0.84, 1, 1 }, "left", 140, true)
  for i, wk in ipairs(Env.WEATHER_KEYS) do
    local wd = Env.WEATHERS[wk]
    local row, col = math.floor((i - 1) / 3), (i - 1) % 3
    local cx, cy, cw, ch = 12 + col * 82, 67 + row * 24, 79, 21
    local picked = (i == weatherIdx)
    local bdr = (picked and sec2) and { 1, 0.92, 0.22, 1 } or (picked and { 0.30, 0.90, 1, 1 } or { 0.22, 0.34, 0.50, 1 })
    Pix.box(cx, cy, cw, ch, picked and { 0.12, 0.28, 0.44, 1 } or { 0.06, 0.09, 0.16, 0.95 }, bdr)
    Pix.print(Pix.fit(wd.name, cw - 6, 1, 1), cx + 3, cy + 7, 1, picked and { 1, 0.94, 0.30, 1 } or { 0.86, 0.92, 1, 1 }, "center", cw - 6, true)
  end

  -- Section 3: 6 Venues (3x2 illustrated grid)
  local sec3 = (section == 3)
  Pix.print("3. VENUE TYPE", 12, 118, 1, sec3 and { 1, 0.94, 0.28, 1 } or { 0.68, 0.84, 1, 1 }, "left", 140, true)
  for i, vk in ipairs(Env.VENUE_KEYS) do
    local vd = Env.VENUES[vk]
    local row, col = math.floor((i - 1) / 3), (i - 1) % 3
    local cx, cy, cw, ch = 12 + col * 82, 128 + row * 45, 79, 42
    local picked = (i == venueIdx)
    local bdr = (picked and sec3) and { 1, 0.92, 0.22, 1 } or (picked and { 0.30, 0.90, 1, 1 } or { 0.22, 0.34, 0.50, 1 })
    Pix.box(cx, cy, cw, ch, picked and { 0.12, 0.26, 0.42, 1 } or { 0.06, 0.09, 0.16, 0.95 }, bdr)
    drawMiniScene(cx + 3, cy + 3, cw - 6, 24, vk, wKey, tick)
    Pix.print(vd.short, cx, cy + 30, 1, picked and { 1, 0.94, 0.30, 1 } or { 0.88, 0.94, 1, 1 }, "center", cw, true)
  end

  -- Right column: Combined Live Match Preview
  local px, py, pw, ph = 264, 24, 152, 192
  Pix.box(px, py, pw, ph, { 0.06, 0.10, 0.17, 0.98 }, { 0.34, 0.78, 0.96, 1 })
  Pix.print("MATCH PREVIEW", px, py + 6, 1, { 0.45, 0.92, 1, 1 }, "center", pw, true)
  drawMiniScene(px + 6, py + 18, pw - 12, 74, vKey, wKey, tick)
  Pix.box(px + 6, py + 18, pw - 12, 74, { 0, 0, 0, 0 }, { 0.30, 0.48, 0.70, 1 })

  Pix.print(Pix.fit(sDef.name, pw - 12, 1, 1), px + 6, py + 97, 1, { 1, 0.94, 0.30, 1 }, "center", pw - 12, true)
  Pix.print(Pix.fit(vDef.name, pw - 12, 1, 1), px + 6, py + 109, 1, { 0.86, 0.94, 1, 1 }, "center", pw - 12, true)
  Pix.print(wDef.name .. " · " .. wDef.short, px + 6, py + 122, 1, { 0.52, 0.94, 1, 1 }, "center", pw - 12, true)
  local crowdLbl = vDef.crowdReactions and (vDef.crowdGain >= 0.8 and "FULL CROWD" or "LOCAL CROWD") or "QUIET / NO CROWD"
  Pix.print(crowdLbl, px + 6, py + 135, 1, { 0.72, 0.92, 0.76, 1 }, "center", pw - 12)
  Pix.printWrapped(wDef.desc, px + 8, py + 149, 1, { 0.84, 0.90, 0.98, 1 }, "center", pw - 16, 4, true)

  MenuUI.navBar("UP/DN:SECTION  L/R:PICK  ENTER:CONFIRM  ESC:BACK",
    "< BACK", function() love.keypressed("escape") end,
    "CONFIRM >", function() love.keypressed("return") end)
end

return UI
