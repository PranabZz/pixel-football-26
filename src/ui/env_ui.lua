-- env_ui.lua — Match Setup (1280x720 HD UI): Stadium, Pitch, Weather, Lighting, Match Rules,
-- live Stadium.build / layered art preview with weather effects, and Head-to-Head matchup card.
local T       = require("src.ui.theme")
local Typo    = require("src.ui.typography")
local Anim    = require("src.ui.anim")
local Icons   = require("src.ui.icons")
local UI      = require("src.ui.components")
local Env     = require("src.data.environment")
local Art     = require("src.presentation.stadium.stadium_art")
local Nations = require("src.data.nations")

local EUI = {}
local C = T.col
local lg = love and love.graphics
local imgCache = {}

local function getCachedImage(path, filter)
  if not path then return nil end
  if imgCache[path] ~= nil then return imgCache[path] or nil end
  if love and love.filesystem and love.filesystem.getInfo and love.filesystem.getInfo(path) then
    local ok, img = pcall(love.graphics.newImage, path)
    if ok and img then
      img:setFilter(filter or "nearest", filter or "nearest")
      imgCache[path] = img
      return img
    end
  end
  imgCache[path] = false
  return nil
end

local function getVenueImage(venueId)
  local key = (venueId == "community") and "backyard" or venueId
  return getCachedImage("assets/venues/" .. tostring(key) .. ".png", "nearest")
end

local live = { key = nil, m = nil }
local LIGHT_TINT = { day = { 1, 1, 1 }, evening = { 1, 0.86, 0.72 }, night = { 0.62, 0.68, 0.86 } }

local function livePreview(sKey, vKey, wKey, lKey, a, b)
  if not (a and b and lg) then return nil end
  local key = table.concat({ sKey, vKey, wKey, lKey or "day", a.id or 0, b.id or 0 }, "|")
  if live.key ~= key then
    if live.m and live.m.static then live.m.static:release() end
    local Match = require("src.gameplay.match.match")
    local m = Match.new(a, b, { humans = 0, half = 60, venue = vKey, weather = wKey })
    local cur = lg.getCanvas()
    lg.push("all")
    lg.setScissor(); lg.origin()
    require("src.presentation.stadium.stadium").build(m, nil, vKey, wKey, sKey, lKey)
    lg.pop()
    lg.setCanvas(cur)
    live.key, live.m = key, m
  end
  return live.m
end

local function drawWeatherFx(x, y, w, h, weatherId)
  if not lg then return end
  local wDef = Env.getWeather(weatherId)
  local kind = wDef.kind or "sunny"
  local inten = wDef.intensity or 1
  local t = Anim.time()
  if kind == "rain" then
    lg.setColor(0.06, 0.12, 0.22, 0.18 + 0.12 * inten)
    lg.rectangle("fill", x, y, w, h)
    lg.setColor(0.76, 0.90, 1.0, 0.65)
    for i = 1, math.floor(18 + 14 * inten) do
      local rx = x + ((i * 37 + t * 80) % math.max(8, w - 8))
      local ry = y + ((i * 29 + t * 210) % math.max(8, h - 10))
      lg.line(rx, ry, rx - 4, ry + 12)
    end
  elseif kind == "snow" then
    lg.setColor(0.84, 0.91, 0.98, 0.16 + 0.14 * inten)
    lg.rectangle("fill", x, y, w, h)
    lg.setColor(1, 1, 1, 0.88)
    for i = 1, math.floor(18 + 14 * inten) do
      local sx = x + ((i * 41 + math.sin(t * 2 + i) * 14) % math.max(8, w - 6))
      local sy = y + ((i * 23 + t * 44) % math.max(8, h - 6))
      lg.circle("fill", sx, sy, 2.2)
    end
  end
  lg.setColor(1, 1, 1, 1)
end

local ROW_ICONS = {
  stadium = "facilities", venue = "kickoff", weather = "graphics", light = "star",
  length = "fixtures", diff = "tactics", draw = "worldcup",
}

function EUI.draw(o)
  Anim.enterScreen("env_setup")
  UI.background("friendly", C.greenHi, { dark = 0.84, atmosphere = 0.85 })
  local top = UI.header(o.eyebrow or "MATCH SETUP  ·  VENUE & RULES", "MATCH SETUP", {
    icon = "facilities",
    accent = C.greenHi,
  })

  local pad = T.padX
  UI.button("env_random", UI.W - pad - 156, 28, 156, UI.mobile() and 44 or 36, "RANDOMIZE", o.onRandom, {
    style = "secondary", icon = "star",
  })

  local bottom = UI.contentBottom()
  local bodyH = bottom - top
  local leftW = 540
  local rightX = pad + leftW + 24
  local rightW = UI.W - pad - rightX

  -- Left Panel: Match Configuration Steppers + Format Summary
  UI.panel(pad, top, leftW, bodyH, {
    fill = C.card, border = C.lineHi, title = "STADIUM, WEATHER & RULES", icon = "settings", accent = C.greenHi, radius = 16,
  })

  local sy = top + 52
  local rh = UI.mobile() and math.min(54, math.floor((bodyH - 130) / math.max(1, #o.rows))) or 44
  for i, r in ipairs(o.rows) do
    local y = sy + (i - 1) * (rh + 6)
    UI.stepper("env_" .. r.id, pad + 16, y, leftW - 32, rh, r.label, r.value, i == o.sel,
      function() o.onFocus(i); o.onStep(i, -1) end,
      function() o.onFocus(i); o.onStep(i, 1) end,
      function() o.onFocus(i) end,
      { icon = ROW_ICONS[r.id], labelW = 160, accent = C.greenHi })
  end

  local wDef = Env.getWeather(o.weatherId)
  local ry = sy + #o.rows * (rh + 6) + 12
  if ry + 54 <= top + bodyH then
    if lg then UI.set(C.line, 0.65); lg.rectangle("fill", pad + 20, ry, leftW - 40, 1) end
    ry = ry + 12
    Typo.draw("PITCH CONDITIONS:  " .. (wDef.short or "GOOD"):upper(), pad + 20, ry, "label", C.cyan, { bold = true })
    if o.format then
      local Match = require("src.gameplay.match.match")
      local mins = math.floor((o.format.halfSecs or 120) / 60)
      local rule = o.format.drawRule == "draw" and "Draw stands (no extra time)"
        or (o.format.drawRule == "pens" and "Draw goes straight to penalties" or "Extra time, then penalties")
      local diffLbl = (o.format.diffKey and Match.DIFFICULTIES[o.format.diffKey]) and (" · " .. Match.DIFFICULTIES[o.format.diffKey].name) or ""
      Typo.draw(("2 Halves x %d Min · %s%s"):format(mins, rule, diffLbl), pad + 20, ry + 22, "bodySm", C.text2)
    end
  end

  -- Right Panel: Live Stadium Preview + Matchup Card
  local previewH = math.floor(bodyH * 0.60)
  UI.panel(rightX, top, rightW, previewH, { fill = C.card, border = C.lineHi, radius = 16, spine = false })
  local sDef = Env.getStadium(o.stadiumId)
  local px, py, pw, ph = rightX + 14, top + 14, rightW - 28, previewH - 68
  if lg then
    lg.push("all")
    UI.scissor(px, py, pw, ph)
    local drawn = false
    if Art.applies(o.stadiumId, o.venueId) then
      local img = getCachedImage(Art.previewPath(o.stadiumId, o.lightId), "linear")
      if img then
        local iw, ih = img:getDimensions()
        local sc = math.max(pw / iw, ph / ih)
        lg.setColor(1, 1, 1, 1)
        lg.draw(img, px + (pw - iw * sc) / 2, py + (ph - ih * sc) / 2, 0, sc, sc)
        drawn = true
      end
    end
    if not drawn then
      local lm = livePreview(o.stadiumId, o.venueId, o.weatherId, o.lightId, o.a, o.b)
      if lm and lm.static then
        local S = require("src.presentation.stadium.stadium")
        local cv = lm.static
        local sc = 1.0
        local cx, cy = S.OX + lm.W / 2, S.OY - 10
        local q = lg.newQuad(cx - pw / sc / 2, cy - ph / sc / 2, pw / sc, ph / sc, cv:getDimensions())
        local t = LIGHT_TINT[o.lightId or "day"] or LIGHT_TINT.day
        lg.setColor(t[1], t[2], t[3], 1)
        lg.draw(cv, q, px, py, 0, sc, sc)
        drawn = true
      end
    end
    if not drawn then
      local vimg = getVenueImage(o.venueId)
      if vimg then
        local iw, ih = vimg:getDimensions()
        lg.setColor(1, 1, 1, 1)
        lg.draw(vimg, px, py, 0, pw / iw, ph / ih)
      end
    end
    drawWeatherFx(px, py, pw, ph, o.weatherId)
    lg.pop()
    UI.set(C.lineHi, 0.7); lg.rectangle("line", px + 0.5, py + 0.5, pw - 1, ph - 1, 8, 8)
  end

  -- Stadium caption bar
  Typo.draw((sDef and sDef.name or o.stadiumId or "STADIUM"), rightX + 18, top + previewH - 44, "h3", C.text, { bold = true })
  Typo.draw(((o.lightId or "day"):upper()) .. "  ·  " .. (wDef.name or "SUNNY"):upper(),
    rightX + 18, top + previewH - 22, "micro", C.goldHi)

  -- Bottom-right Matchup Card
  local my = top + previewH + 16
  local mh = bottom - my
  UI.panel(rightX, my, rightW, mh, {
    fill = C.card, border = C.gold, accent = C.gold, radius = 16,
  })
  if o.a and o.b then
    local mid = rightX + math.floor(rightW / 2)
    -- Home team left
    if lg then Nations.drawFlag(o.a, rightX + 24, my + 24, 52, 34) end
    Typo.draw(o.a.name, rightX + 88, my + 24, "h3", C.goldHi, { fit = true, w = math.floor(rightW / 2) - 135, bold = true })
    Typo.draw("OVR " .. (o.a.ratings and o.a.ratings.ovr or "-"), rightX + 88, my + 48, "label", C.text2)

    Typo.draw("VS", mid - 30, my + 32, "h2", C.muted, { align = "center", w = 60, bold = true })

    -- Away team right
    if lg then Nations.drawFlag(o.b, rightX + rightW - 76, my + 24, 52, 34) end
    Typo.draw(o.b.name, mid + 34, my + 24, "h3", C.text, { align = "right", w = math.floor(rightW / 2) - 122, fit = true, bold = true })
    Typo.draw("OVR " .. (o.b.ratings and o.b.ratings.ovr or "-"), mid + 34, my + 48, "label", C.text2, { align = "right", w = math.floor(rightW / 2) - 122 })

    -- Quick tactical matchup strip
    if o.a.ratings and o.b.ratings and mh >= 140 then
      local sy2 = my + 84
      local stats = { { "ATT", "att" }, { "MID", "mid" }, { "DEF", "def" } }
      local sw = math.floor((rightW - 64) / 3)
      for i, st in ipairs(stats) do
        local sx = rightX + 24 + (i - 1) * (sw + 8)
        local va, vb = o.a.ratings[st[2]] or 0, o.b.ratings[st[2]] or 0
        if lg then UI.set(C.base, 0.72); lg.rectangle("fill", sx, sy2, sw, 46, 8, 8) end
        Typo.draw(st[1], sx, sy2 + 5, "micro", C.muted, { align = "center", w = sw })
        Typo.draw(tostring(va) .. "  -  " .. tostring(vb), sx, sy2 + 21, "numSm", C.text, { align = "center", w = sw, bold = true })
      end
    end
  end

  UI.footer(
    { { "UP/DN", "OPTION" }, { "L/R", "CHANGE" }, { "R", "RANDOM" }, { "ENTER", "KICK OFF" } },
    { "BACK", o.onBack },
    { "KICK OFF", o.onStart }
  )
end

return EUI
