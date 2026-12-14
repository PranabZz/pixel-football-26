-- Tiny pure-Lua pixel buffer. No LÖVE needed until toImageData / blit.
local Canvas = {}
Canvas.__index = Canvas
local function rnd(v) return math.floor(v + 0.5) end

function Canvas.new(w, h) return setmetatable({ w = w, h = h, px = {} }, Canvas) end

function Canvas:set(x, y, c)
  x, y = rnd(x), rnd(y)
  if x >= 0 and y >= 0 and x < self.w and y < self.h then self.px[y*self.w + x + 1] = c end
end
function Canvas:get(x, y)
  if x < 0 or y < 0 or x >= self.w or y >= self.h then return nil end
  return self.px[y*self.w + x + 1]
end
function Canvas:rect(x, y, w, h, c)
  x, y = rnd(x), rnd(y)
  for j = 0, h-1 do for i = 0, w-1 do self:set(x+i, y+j, c) end end
end
function Canvas:disc(cx, cy, r, c)
  cx, cy = rnd(cx), rnd(cy)
  for j = -r, r do for i = -r, r do
    if i*i + j*j <= r*r + r*0.5 then self:set(cx+i, cy+j, c) end
  end end
end
function Canvas.linePoints(x0, y0, x1, y1)
  x0, y0, x1, y1 = rnd(x0), rnd(y0), rnd(x1), rnd(y1)
  local pts, dx, dy = {}, math.abs(x1-x0), -math.abs(y1-y0)
  local sx, sy = (x0 < x1) and 1 or -1, (y0 < y1) and 1 or -1
  local err = dx + dy
  while true do
    pts[#pts+1] = { x0, y0 }
    if x0 == x1 and y0 == y1 then break end
    local e2 = 2*err
    if e2 >= dy then err = err + dy; x0 = x0 + sx end
    if e2 <= dx then err = err + dx; y0 = y0 + sy end
  end
  return pts
end
-- 1px outline around everything drawn so far (the classic pixel-art look)
function Canvas:outline(c)
  local add = {}
  for y = 0, self.h-1 do for x = 0, self.w-1 do
    if not self:get(x,y) and (self:get(x-1,y) or self:get(x+1,y) or self:get(x,y-1) or self:get(x,y+1)) then
      add[#add+1] = { x, y }
    end
  end end
  for _, p in ipairs(add) do self:set(p[1], p[2], c) end
end
-- mirror around vertical axis x = axis (returns a new Canvas)
function Canvas:flipX(axis)
  local n = Canvas.new(self.w, self.h)
  for y = 0, self.h-1 do for x = 0, self.w-1 do
    local c = self.px[y*self.w + x + 1]
    if c then n:set(2*axis - x, y, c) end
  end end
  return n
end
-- copy into a LÖVE ImageData at (ox, oy)
function Canvas:blit(imageData, ox, oy)
  for y = 0, self.h-1 do for x = 0, self.w-1 do
    local c = self.px[y*self.w + x + 1]
    if c then imageData:setPixel(ox+x, oy+y, c[1], c[2], c[3], c[4] or 1) end
  end end
end
return Canvas
