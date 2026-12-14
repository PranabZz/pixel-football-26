-- game/trophy_ui.lua — Animated 16-bit Pixel Art Championship Trophy Ceremony Screen.
-- Used when winning the World Cup Final, World League Title, or 8-Team Knockout Cup!
local Pix = require("src.ui.pixfont")

local TrophyUI = {}

local function drawGoldTrophy(cx, cy, t, style)
  local lift = math.floor(math.abs(math.sin(t * 4.5)) * 4)
  local y = cy - lift
  local shine = (math.floor(t * 6) % 4)
  -- Pedestal base
  love.graphics.setColor(0.18, 0.13, 0.08, 1)
  love.graphics.rectangle("fill", cx - 10, y + 18, 20, 6)
  love.graphics.setColor(0.86, 0.68, 0.16, 1)
  love.graphics.rectangle("fill", cx - 8, y + 16, 16, 3)
  -- Stem
  love.graphics.setColor(0.95, 0.78, 0.22, 1)
  love.graphics.rectangle("fill", cx - 3, y + 8, 6, 9)
  if style == "worldcup" then
    -- Iconic gold globe trophy silhouette
    love.graphics.setColor(1.0, 0.85, 0.24, 1)
    love.graphics.circle("fill", cx, y + 1, 10)
    love.graphics.setColor(0.82, 0.62, 0.12, 1)
    love.graphics.circle("line", cx, y + 1, 10)
    love.graphics.setColor(0.20, 0.56, 0.34, 1)
    love.graphics.rectangle("fill", cx - 8, y + 13, 16, 2) -- green malachite bands
  elseif style == "league" then
    -- Silver/gold championship shield/plate
    love.graphics.setColor(0.88, 0.92, 0.98, 1)
    love.graphics.circle("fill", cx, y + 1, 11)
    love.graphics.setColor(1.0, 0.84, 0.24, 1)
    love.graphics.circle("line", cx, y + 1, 11)
    love.graphics.circle("line", cx, y + 1, 7)
  else
    -- Classic golden chalice with handles
    love.graphics.setColor(1.0, 0.84, 0.22, 1)
    love.graphics.rectangle("fill", cx - 9, y - 8, 18, 16)
    love.graphics.rectangle("fill", cx - 7, y + 7, 14, 3)
    love.graphics.setColor(0.92, 0.72, 0.16, 1)
    love.graphics.rectangle("line", cx - 13, y - 5, 4, 9)
    love.graphics.rectangle("line", cx + 9, y - 5, 4, 9)
  end
  -- Animated sparkle glints
  love.graphics.setColor(1, 1, 0.92, 0.95)
  local sx = cx - 5 + shine * 3
  love.graphics.rectangle("fill", sx, y - 4, 2, 6)
  love.graphics.rectangle("fill", sx - 2, y - 2, 6, 2)
end

function TrophyUI.draw(opts, tick, UW, UH, drawSpriteFn, navBarFn)
  local champ = opts.champion
  local title = opts.title or "CHAMPIONS!"
  local subtitle = opts.subtitle or "TOURNAMENT WINNERS"
  local style = opts.style or "cup" -- "worldcup" | "league" | "cup"
  local kitC = (champ and champ.kit and champ.kit.shirt) or { 1, 0.84, 0.22 }

  -- 1. Night stadium backdrop + floodlight beams
  love.graphics.setColor(0.03, 0.05, 0.11, 1)
  love.graphics.rectangle("fill", 0, 0, UW, UH)
  for i = 0, 1 do
    local lx = (i == 0) and 38 or (UW - 38)
    love.graphics.setColor(1, 0.96, 0.80, 0.10)
    love.graphics.polygon("fill", lx, 10, UW / 2 - 90 + i * 60, UH - 24, UW / 2 + 30 + i * 60, UH - 24)
    love.graphics.setColor(1, 0.98, 0.85, 0.95)
    love.graphics.rectangle("fill", lx - 10, 6, 20, 6)
  end

  -- 2. Stadium stands silhouette + twinkling camera flashes
  love.graphics.setColor(0.07, 0.10, 0.19, 1)
  love.graphics.rectangle("fill", 0, 118, UW, 54)
  for i = 1, 24 do
    local fx = (i * 37 + math.floor(tick * 2) * 19) % (UW - 12) + 6
    local fy = 122 + (i * 13) % 42
    local pulse = math.sin(tick * 9 + i * 2.7)
    if pulse > 0.72 then
      love.graphics.setColor(1, 1, 0.92, (pulse - 0.72) * 3.2)
      love.graphics.rectangle("fill", fx, fy, 3, 3)
    end
  end

  -- 3. Animated Fireworks bursts in the night sky!
  local fwColors = {
    { 1, 0.86, 0.22 }, { 0.24, 0.92, 1 }, { 1, 0.34, 0.42 }, kitC,
  }
  for b = 1, 4 do
    local phase = (tick * 0.75 + b * 0.27) % 1.0
    local bx = 56 + ((b * 97) % (UW - 112))
    local by = 34 + ((b * 29) % 44)
    local r = phase * 34
    local alpha = math.max(0, 1 - phase * 1.15)
    local col = fwColors[b]
    love.graphics.setColor(col[1], col[2], col[3], alpha)
    for k = 0, 11 do
      local ang = k * (math.pi * 2 / 12) + b * 0.3
      local px = math.floor(bx + math.cos(ang) * r)
      local py = math.floor(by + math.sin(ang) * r + phase * phase * 12)
      love.graphics.rectangle("fill", px, py, 2, 2)
    end
  end

  -- 4. Pitch grass & Championship Podium Stage
  love.graphics.setColor(0.11, 0.36, 0.16, 1)
  love.graphics.rectangle("fill", 0, 172, UW, UH - 172)
  love.graphics.setColor(0.14, 0.43, 0.19, 1)
  for s = 0, 10, 2 do love.graphics.rectangle("fill", s * 42, 172, 21, UH - 172) end

  local px, py, pw, ph = math.floor(UW / 2 - 122), 166, 244, 34
  Pix.box(px, py, pw, ph, { 0.08, 0.12, 0.22, 0.98 }, { 1, 0.86, 0.24, 1 }, kitC)
  Pix.print(subtitle, px, py + 12, 1, { 1, 0.92, 0.38, 1 }, "center", pw, true)

  -- 5. Celebrating 5-man squad jumping on the podium + Captain lifting the Trophy!
  if champ and drawSpriteFn then
    local offsets = { -84, -44, 0, 44, 84 }
    for idx, ox in ipairs(offsets) do
      local bounce = math.floor(math.abs(math.sin(tick * 6.5 + idx * 0.9)) * (idx == 3 and 7 or 5))
      local facing = (idx == 3) and "front" or ((math.floor(tick * 2 + idx) % 2 == 0) and "front" or (ox < 0 and "right" or "left"))
      drawSpriteFn(champ, UW / 2 + ox, 168 - bounce, idx == 3 and 2.5 or 2.1, facing)
    end
  end
  drawGoldTrophy(math.floor(UW / 2), 104, tick, style)

  -- 6. Multi-colored falling stadium confetti across the whole screen
  for i = 1, 46 do
    local cx = (i * 23 + math.floor(math.sin(tick * 2 + i) * 14)) % UW
    local cy = (i * 19 + math.floor(tick * (34 + (i % 4) * 9))) % (UH - 24)
    local col = fwColors[(i % #fwColors) + 1]
    love.graphics.setColor(col[1], col[2], col[3], 0.92)
    love.graphics.rectangle("fill", cx, cy, 3, (i % 2 == 0) and 2 or 3)
  end

  -- 7. Header banner with Champion name
  Pix.arcadeTitle(title, 0, 12, 2, "center", UW, { 1, 0.94, 0.36, 1 }, { 0.92, 0.56, 0.08, 1 })
  if champ and champ.name then
    local nm, sc = Pix.fit(champ.name:upper(), UW - 24, 2, 1)
    Pix.print(nm, 12, 42, sc, { 1, 1, 1, 1 }, "center", UW - 24, true)
  end
  if opts.summary and opts.summary ~= "" then
    Pix.print(Pix.fit(opts.summary, UW - 32, 1, 1), 16, 64, 1, { 0.78, 0.92, 1, 1 }, "center", UW - 32, true)
  end

  love.graphics.setColor(1, 1, 1, 1)
  if navBarFn then navBarFn() end
end

return TrophyUI
