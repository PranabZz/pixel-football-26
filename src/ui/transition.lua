-- transition.lua — Screen-change wipe: the new screen is revealed by a diagonal sweep of pixel blocks
-- (forward = left to right, back = right to left) with a mode-coloured leading edge. Never blocks input;
-- drawn on top of everything in screen pixels. ~0.45 s.
local Tr = { t = 1, dur = 0.45, dir = 1, col = { 0.78, 0.96, 0.2 } }
local lg = love and love.graphics

local function hash(i) local v = math.sin(i * 12.9898 + 78.233) * 43758.5453; return v - math.floor(v) end

function Tr.start(dir, col)
  Tr.t, Tr.dir, Tr.col = 0, dir or 1, col or Tr.col
end

function Tr.update(dt) if Tr.t < 1 then Tr.t = math.min(1, Tr.t + dt / Tr.dur) end end
function Tr.active() return Tr.t < 1 end

-- block = size of one block in screen pixels (a multiple of the menu pixel scale keeps it on the grid).
function Tr.draw(sw, sh, block)
  if not lg or Tr.t >= 1 then return end
  local p = Tr.t * 1.25                       -- sweep slightly past the end so the last blocks clear
  local bs = block or 32
  local cols, rows = math.ceil(sw / bs), math.ceil(sh / bs)
  local c = Tr.col
  for cy = 0, rows - 1 do
    for cx = 0, cols - 1 do
      local u = (Tr.dir > 0) and (cx / cols) or (1 - cx / cols)
      local th = u * 0.75 + (cy / rows) * 0.15 + hash(cx * 131 + cy) * 0.10
      local left = th - p + 0.25            -- > 0: block still covered
      if left > 0.06 then
        lg.setColor(0.024, 0.04, 0.086, 1); lg.rectangle("fill", cx * bs, cy * bs, bs, bs)
      elseif left > 0 then
        lg.setColor(c[1], c[2], c[3], 1); lg.rectangle("fill", cx * bs, cy * bs, bs, bs)
      end
    end
  end
  lg.setColor(1, 1, 1, 1)
end

return Tr
