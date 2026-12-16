-- ui/club_badge.lua — Pixel club badges drawn in code (shield / round / diamond / split), row by row
-- with rectangles so they stay crisp on the low-res canvas. badge = { shape, c1, c2 }.
local Color = require("engine.color")
local B = {}

-- Half-width (0..1) of the badge at row fraction v (0 top .. 1 bottom).
local SHAPE = {
  shield = function(v) return v < 0.55 and 1 or math.max(0.08, 1 - (v - 0.55) / 0.45) end,
  round = function(v) local d = (v - 0.5) * 2; return math.sqrt(math.max(0, 1 - d * d)) end,
  diamond = function(v) return math.max(0.06, 1 - math.abs(v - 0.5) * 2) end,
  split = function(v) return v < 0.6 and 1 or math.max(0.08, 1 - (v - 0.6) / 0.4) end,
}

function B.draw(badge, x, y, size)
  if not (love and love.graphics) or not badge then return end
  local g = love.graphics
  local f = SHAPE[badge.shape] or SHAPE.shield
  local c1, c2 = Color.hex(badge.c1 or "#1d4ed8"), Color.hex(badge.c2 or "#ffffff")
  local w, h = size, math.floor(size * 1.15)
  local cx = x + w / 2
  for row = 0, h - 1 do
    local v = (row + 0.5) / h
    local hw = math.floor(f(v) * w / 2 + 0.5)
    if hw > 0 then
      g.setColor(0.04, 0.06, 0.10, 1); g.rectangle("fill", math.floor(cx - hw) - 1, y + row, hw * 2 + 2, 1)
      if badge.shape == "split" then
        g.setColor(c1); g.rectangle("fill", math.floor(cx - hw), y + row, hw, 1)
        g.setColor(c2); g.rectangle("fill", math.floor(cx), y + row, hw, 1)
      else
        g.setColor(c1); g.rectangle("fill", math.floor(cx - hw), y + row, hw * 2, 1)
        local band = math.max(1, math.floor(w * 0.16))   -- centre band in the second colour
        if row > h * 0.12 and row < h * 0.88 then
          g.setColor(c2); g.rectangle("fill", math.floor(cx - band / 2), y + row, band, 1)
        end
      end
    end
  end
  g.setColor(0.04, 0.06, 0.10, 1); g.rectangle("fill", math.floor(cx - w / 2) - 1, y - 1, w + 2, 1)
  g.setColor(1, 1, 1, 1)
end

return B
