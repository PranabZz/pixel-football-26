-- Public API:
--   local E = require("engine")
--   local actor = E.bake(cfg, "football")
--   actor:draw("slide", time, x, feetY, scale, "right")     -- view: right | left | front | back
--   actor:anchor("kick", time, "right", "footF")            -- where to attach your separate BALL entity
--   actor:export("striker")                                 -- PNG per view + turnaround + metadata
local Character = require("engine.character")
local Poses = require("engine.poses")

local E = { character = Character, poses = Poses, presets = require("engine.presets"), views = Character.VIEWS }
local Actor = {}; Actor.__index = Actor

function E.bake(cfg, sport, only)   -- `only` = optional list of animation names (faster bake)
  local names = Poses.names(sport)
  if only then
    local keep, f = {}, {}
    for _, n in ipairs(only) do keep[n] = true end
    for _, n in ipairs(names) do if keep[n] then f[#f+1] = n end end
    names = f
  end
  local maxN = 0
  for _, n in ipairs(names) do maxN = math.max(maxN, #Poses.get(sport, n).frames) end
  local FW, FH = Character.W, Character.H
  local pal = Character.palette(cfg)
  local self = setmetatable({ names = names, sport = sport, fw = FW, fh = FH,
                              meta = {}, anchors = {}, views = {} }, Actor)
  for row, name in ipairs(names) do
    local a = Poses.get(sport, name)
    self.meta[name] = { row = row-1, n = #a.frames, fps = a.fps, loop = a.loop }
    self.anchors[name] = {}
  end
  for _, view in ipairs(E.views) do
    local data = love.image.newImageData(maxN * FW, #names * FH)
    for row, name in ipairs(names) do
      local a = Poses.get(sport, name)
      self.anchors[name][view] = {}
      for i, pose in ipairs(a.frames) do
        local cv, anc = Character.render(cfg, pose, pal, view)
        cv:blit(data, (i-1)*FW, (row-1)*FH)
        self.anchors[name][view][i] = anc
      end
    end
    self.views[view] = { data = data }
    if love.graphics then
      self.views[view].image = love.graphics.newImage(data)
      self.views[view].image:setFilter("nearest", "nearest")
    end
  end
  if love.graphics then
    local img = self.views.right.image
    self.quads = {}
    for name, m in pairs(self.meta) do
      self.quads[name] = {}
      for i = 1, m.n do
        self.quads[name][i] = love.graphics.newQuad((i-1)*FW, m.row*FH, FW, FH, img:getDimensions())
      end
    end
  end
  return self
end

function Actor:frameIndex(name, t)
  local m = self.meta[name] or self.meta.idle
  local i = math.floor(t * m.fps)
  if m.loop then return i % m.n + 1 end
  return math.min(i + 1, m.n)
end

function Actor:draw(name, t, x, y, scale, view)
  scale = scale or 1
  if not self.quads[name] then name = "idle" end
  love.graphics.draw(self.views[view or "right"].image, self.quads[name][self:frameIndex(name, t)],
    x, y, 0, scale, scale, Character.HIP_X, Character.GROUND + 1)
end

-- anchor point relative to the feet origin, in sprite pixels (multiply by your draw scale).
-- which: handF handB footF footB head hip
function Actor:anchor(name, t, view, which)
  if not self.anchors[name] then name = "idle" end
  local a = self.anchors[name][view or "right"][self:frameIndex(name, t)][which or "handF"]
  return a[1] - Character.HIP_X, a[2] - (Character.GROUND + 1)
end

function Actor:export(basename)
  for _, v in ipairs(E.views) do self.views[v].data:encode("png", basename .. "_" .. v .. ".png") end
  -- turnaround: first idle frame of every view side by side
  if self.meta.idle then
    local ta = love.image.newImageData(#E.views * self.fw, self.fh)
    local row = self.meta.idle.row
    for i, v in ipairs(E.views) do ta:paste(self.views[v].data, (i-1)*self.fw, 0, 0, row*self.fh, self.fw, self.fh) end
    ta:encode("png", basename .. "_turnaround.png")
  end

  local out = { "-- sheets: " .. basename .. "_<view>.png   views: right left front back",
                "-- anchors are pixel coords inside each 48x48 frame (attach your ball entity to them)",
                "return {", ("  frame = { w = %d, h = %d },"):format(self.fw, self.fh), "  anims = {" }
  for _, n in ipairs(self.names) do
    local m = self.meta[n]
    out[#out+1] = ("    %s = { row = %d, frames = %d, fps = %d, loop = %s },"):format(n, m.row, m.n, m.fps, tostring(m.loop))
  end
  out[#out+1] = "  },\n  anchors = {"
  local function pt(p) return ("{%d,%d}"):format(p[1], p[2]) end
  for _, n in ipairs(self.names) do
    out[#out+1] = ("    %s = {"):format(n)
    for _, v in ipairs(E.views) do
      local fr = {}
      for i, a in ipairs(self.anchors[n][v]) do
        fr[i] = ("{handF=%s,handB=%s,footF=%s,footB=%s,head=%s}"):format(pt(a.handF), pt(a.handB), pt(a.footF), pt(a.footB), pt(a.head))
      end
      out[#out+1] = ("      %s = { %s },"):format(v, table.concat(fr, ","))
    end
    out[#out+1] = "    },"
  end
  out[#out+1] = "  },\n}"
  love.filesystem.write(basename .. ".lua", table.concat(out, "\n"))
  return love.filesystem.getSaveDirectory()
end

return E
