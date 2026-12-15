-- env_ui.lua — MATCH SETUP: stadium, venue (pitch), weather, light (+ length / difficulty / draw rule for
-- friendlies), live preview of the stadium that will actually render, and a team comparison. 426x240 canvas.
local Pix    = require("src.ui.pixfont")
local Env    = require("src.data.environment")
local Art    = require("src.presentation.stadium.stadium_art")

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

local function drawMiniScene(x, y, w, h, venueId, weatherId, tick, imgOverride)
  local wDef = Env.getWeather(weatherId)
  local kind = wDef.kind or "sunny"
  local inten = wDef.intensity or 1
  local img = imgOverride or getVenueImage(venueId)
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

local Kit     = require("src.ui.kit")
local T       = require("src.ui.theme")
local Nations = require("src.data.nations")
local C = T.col

-- Live preview for stadiums without layered art: the SAME Stadium.build the match runs, drawn as a 1:2 crop
-- of the main stand + pitch. Rebuilt only when the stadium / venue / weather / time / teams change.
local live = { key = nil, m = nil }
local LIGHT_TINT = { day = { 1, 1, 1 }, evening = { 1, 0.86, 0.72 }, night = { 0.62, 0.68, 0.86 } }
local function livePreview(sKey, vKey, wKey, lKey, a, b)
  if not (a and b) then return nil end
  local key = table.concat({ sKey, vKey, wKey, lKey or "day", a.id or 0, b.id or 0 }, "|")
  if live.key ~= key then
    if live.m and live.m.static then live.m.static:release() end
    local Match = require("src.gameplay.match.match")
    local m = Match.new(a, b, { humans = 0, half = 60, venue = vKey, weather = wKey })
    local cur = love.graphics.getCanvas()
    love.graphics.push("all")             -- build switches canvas + transform; keep the UI canvas state
    love.graphics.setScissor(); love.graphics.origin()   -- the preview box scissor must not clip the bake
    require("src.presentation.stadium.stadium").build(m, nil, vKey, wKey, sKey, lKey)
    love.graphics.pop()
    love.graphics.setCanvas(cur)
    live.key, live.m = key, m
  end
  return live.m
end
local function drawLive(m, x, y, w, h, lKey)
  local S = require("src.presentation.stadium.stadium")
  local cv = m.static
  if not cv then return false end
  local sc = 0.5
  local cx, cy = S.OX + m.W / 2, S.OY - 10             -- near stand + top of the pitch
  local q = love.graphics.newQuad(cx - w / sc / 2, cy - h / sc / 2, w / sc, h / sc, cv:getDimensions())
  local t = LIGHT_TINT[lKey or "day"] or LIGHT_TINT.day
  love.graphics.setColor(t[1], t[2], t[3], 1)
  love.graphics.draw(cv, q, x, y, 0, sc, sc)
  love.graphics.setColor(1, 1, 1, 1)
  return true
end

-- o = { eyebrow, rows = { {id, label, value}... }, sel, stadiumId, venueId, weatherId, lightId, a, b,
--       context, onStep(i, dir), onFocus(i), onStart, onBack, onRandom }
function UI.draw(o)
  Kit.background()
  Kit.header(o.eyebrow or "MATCH SETUP", "MATCH SETUP")
  local mobile = Kit.mobile()
  local m = T.margin
  Kit.button("env_random", UW - m - 64, 10, 64, mobile and 20 or 14, "RANDOM", o.onRandom)

  local top, bottom = T.headerH + 4, Kit.contentBottom()
  local lw = 196
  -- settings rows
  local rh = mobile and math.min(22, math.floor((bottom - top) / #o.rows)) or 16
  Kit.panel(m, top, lw, bottom - top)
  for i, r in ipairs(o.rows) do
    local y = top + 3 + (i - 1) * rh
    Kit.stepper("env_" .. r.id, m + 1, y, lw - 2, rh - 1, r.label, r.value, i == o.sel,
      function() o.onFocus(i); o.onStep(i, -1) end, function() o.onFocus(i); o.onStep(i, 1) end,
      function() o.onFocus(i) end)
  end
  local wDef = Env.getWeather(o.weatherId)
  local ry = top + 6 + #o.rows * rh
  if ry + 20 < bottom then
    Kit.set(C.line); Kit.rect(m + 8, ry, lw - 16, 1)
    Kit.text("PITCH", m + 8, ry + 5, C.text2)
    Kit.text(Kit.fit(wDef.short or "", lw - 70), m + 60, ry + 5, C.text)
    ry = ry + 15
  end
  -- match format (read-only for competitions: what will actually be played)
  local f = o.format
  if f and ry + 10 < bottom then
    local Match = require("src.gameplay.match.match")
    local mins = math.floor((f.halfSecs or 120) / 60)
    local rule = f.drawRule == "draw" and "DRAW STANDS - NO EXTRA TIME"
      or (f.drawRule == "pens" and "DRAW: STRAIGHT TO PENALTIES" or "DRAW: EXTRA TIME, THEN PENALTIES")
    local lines = { { f.title or "MATCH", C.gold }, { ("2 HALVES x %d MIN"):format(mins), C.text },
      { rule, C.text2 } }
    if f.diffKey and Match.DIFFICULTIES[f.diffKey] then
      lines[#lines + 1] = { "LEVEL " .. Match.DIFFICULTIES[f.diffKey].name:upper(), C.muted }
    end
    for _, l in ipairs(lines) do
      if ry + 8 > bottom then break end
      Kit.text(Kit.fit(l[1], lw - 16), m + 8, ry, l[2])
      ry = ry + 10
    end
  end

  -- preview + facts
  local px, pw = m + lw + 8, UW - 2 * m - lw - 8
  local ph = math.floor(pw * 240 / 426)   -- image aspect; shown cropped to `shown` rows
  local shown = math.min(ph, 90)
  local sKey, vKey, lKey = o.stadiumId, o.venueId, o.lightId or "day"
  local pro = Art.applies(sKey, vKey)
  local prev = pro and Art.image(Art.previewPath(sKey, lKey)) or nil
  love.graphics.setScissor(px, top, pw, shown)
  local lm = (not pro) and livePreview(sKey, vKey, o.weatherId, lKey, o.a, o.b)
  if not (lm and drawLive(lm, px, top, pw, shown, lKey)) then
    drawMiniScene(px, top - math.floor((ph - shown) / 3), pw, ph, vKey, o.weatherId, love.timer.getTime(), prev)
  end
  love.graphics.setScissor()
  Kit.set(C.line); Kit.outline(px, top, pw, shown)
  local sDef, vDef = Env.getStadium(sKey), Env.getVenue(vKey)
  local y = top + shown + 5
  local isStadiumVenue = vKey == "packed_stadium" or vKey == "empty_stadium"
  Kit.text(Kit.fit(isStadiumVenue and sDef.name or vDef.name, pw), px, y, C.text)
  local cap = tostring(sDef.capacity or 0):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
  local crowd = vDef.crowdReactions and ((vDef.crowdGain or 0) >= 0.8 and "FULL CROWD" or "LOCAL CROWD") or "NO CROWD"
  local line2 = isStadiumVenue and (cap .. " SEATS  -  " .. crowd) or ((vDef.short or "") .. " GROUND  -  " .. crowd)
  Kit.text(Kit.fit(line2, pw), px, y + 10, C.text2)
  Kit.text(Kit.fit(isStadiumVenue and (sDef.arch or "") or "NO STANDS", pw), px, y + 20, C.muted)

  -- team comparison
  local a, b = o.a, o.b
  local cy = y + 32
  if a and b and cy + 30 <= bottom then
    Kit.panel(px, cy, pw, bottom - cy)
    Nations.drawFlag(a, px + 6, cy + 6, 18, 12)
    Kit.text(a.short or "", px + 28, cy + 8, C.gold)
    Nations.drawFlag(b, px + pw - 24, cy + 6, 18, 12)
    Kit.text(b.short or "", px + pw - 64, cy + 8, C.text, "right", 36)
    Kit.text("VS", px, cy + 8, C.muted, "center", pw)
    local ra, rb = a.ratings or {}, b.ratings or {}
    local yy = cy + 22
    for _, k in ipairs({ { "OVR", "ovr" }, { "ATT", "att" }, { "DEF", "def" } }) do
      if yy + 8 > bottom - 2 then break end
      Kit.compareRow(px + 6, yy, pw - 12, k[1], ra[k[2]] or 0, rb[k[2]] or 0)
      yy = yy + 10
    end
  end

  Kit.footer({ { "UP/DOWN", "SETTING" }, { "LEFT/RIGHT", "CHANGE" }, { "R", "RANDOM" } },
    { "BACK", o.onBack }, { o.startLabel or "START MATCH", o.onStart })
end

return UI
