-- game/brand.lua — Premium International Football Broadcast visual identity manager.
-- Handles on-demand backdrop loading & automatic GPU release, aspect-preserving cover cropping,
-- transparent vector-exported logo rendering, and shared competition colour tokens.
-- Pure-Lua math & registry (headless-testable; LÖVE graphics calls are guarded).

local Brand = {}

Brand.TITLE = "PIXEL FOOTBALL 26"

-- Design tokens: Premium International Football Broadcast palette
Brand.COLORS = {
  obsidian   = { 0.043, 0.075, 0.141, 1.0 }, -- #0B1324
  slate      = { 0.078, 0.118, 0.200, 1.0 }, -- #141E33
  gold       = { 0.898, 0.722, 0.294, 1.0 }, -- #E5B84B
  crimson    = { 0.839, 0.157, 0.224, 1.0 }, -- #D62839
  white      = { 0.965, 0.973, 0.988, 1.0 }, -- #F6F8FC
  silver     = { 0.788, 0.839, 0.918, 1.0 }, -- #C9D6EA
  leagueCyan = { 0.220, 0.765, 0.922, 1.0 }, -- #38C3EB
  emerald    = { 0.165, 0.745, 0.455, 1.0 }, -- #2ABE74
}

-- Runtime 16:9 (1280x720) optimized stadium broadcast backgrounds
Brand.BACKDROPS = {
  main_menu      = "assets/brand/bg_main_menu.jpg",
  worldcup       = "assets/brand/bg_worldcup.jpg",
  worldcup_final = "assets/brand/bg_worldcup_final.jpg",
  league         = "assets/brand/bg_league.jpg",
  friendly       = "assets/brand/bg_friendly.jpg",
}

-- Transparent vector-exported logo variants (source SVGs preserved in assets/brand/src/)
Brand.LOGOS = {
  primary           = "assets/brand/logo/logo_primary.png",
  emblem            = "assets/brand/logo/logo_emblem.png",
  horizontal        = "assets/brand/logo/logo_horizontal.png",
  mono_light        = "assets/brand/logo/logo_mono_light.png",
  mono_dark         = "assets/brand/logo/logo_mono_dark.png",
  emblem_mono_light = "assets/brand/logo/logo_emblem_mono_light.png",
}

-- On-demand single-active backdrop cache (releases old texture before loading a new one!)
local activeKey = nil
local activeImg = nil
local logoCache = {}

function Brand.activeBackdropKey()
  return activeKey
end

function Brand.releaseBackdrops()
  if activeImg and activeImg.release then
    pcall(function() activeImg:release() end)
  end
  activeImg = nil
  activeKey = nil
end

function Brand.getBackdrop(key)
  local path = Brand.BACKDROPS[key]
  if not path then return nil end
  if activeKey == key and activeImg then return activeImg end
  if not (love and love.graphics and love.filesystem) then
    -- Headless simulation of single-active slot for tests
    activeKey = key
    activeImg = nil
    return nil
  end
  Brand.releaseBackdrops()
  if love.filesystem.getInfo(path) then
    local ok, img = pcall(love.graphics.newImage, path)
    if ok and img then
      img:setFilter("linear", "linear")
      activeKey = key
      activeImg = img
      return img
    end
  end
  activeKey = key
  activeImg = nil
  return nil
end

function Brand.getLogo(variant)
  local path = Brand.LOGOS[variant]
  if not path then return nil end
  if logoCache[variant] ~= nil then return logoCache[variant] or nil end
  if not (love and love.graphics and love.filesystem) then return nil end
  if love.filesystem.getInfo(path) then
    local ok, img = pcall(love.graphics.newImage, path)
    if ok and img then
      img:setFilter("linear", "linear")
      logoCache[variant] = img
      return img
    end
  end
  logoCache[variant] = false
  return nil
end

-- Pure-Lua aspect-preserving cover transform (NEVER stretches images across aspect ratios!)
-- alignX, alignY in [0..1] (0.5 = center crop, 0.7 = anchor toward right subject, etc.)
function Brand.coverTransform(imgW, imgH, boxX, boxY, boxW, boxH, alignX, alignY)
  imgW = math.max(1, imgW or 1)
  imgH = math.max(1, imgH or 1)
  boxW = math.max(1, boxW or 1)
  boxH = math.max(1, boxH or 1)
  alignX = alignX or 0.5
  alignY = alignY or 0.5
  local scale = math.max(boxW / imgW, boxH / imgH)
  local drawW = imgW * scale
  local drawH = imgH * scale
  local dx = (boxX or 0) - (drawW - boxW) * alignX
  local dy = (boxY or 0) - (drawH - boxH) * alignY
  return dx, dy, scale, drawW, drawH
end

-- Pure-Lua aspect-preserving contain transform for logos
function Brand.containTransform(imgW, imgH, boxX, boxY, maxW, maxH, alignX, alignY)
  imgW = math.max(1, imgW or 1)
  imgH = math.max(1, imgH or 1)
  maxW = math.max(1, maxW or 1)
  maxH = math.max(1, maxH or 1)
  alignX = alignX or 0.5
  alignY = alignY or 0.5
  local scale = math.min(maxW / imgW, maxH / imgH)
  local drawW = imgW * scale
  local drawH = imgH * scale
  local dx = (boxX or 0) + (maxW - drawW) * alignX
  local dy = (boxY or 0) + (maxH - drawH) * alignY
  return dx, dy, scale, drawW, drawH
end

-- Resolve which stadium broadcast backdrop belongs to a match/competition
function Brand.backdropKeyFor(match, compIdOverride)
  local cid = compIdOverride
  local stage = ""
  if match then
    if match.broadcast then
      cid = cid or match.broadcast.compId
      stage = (match.broadcast.stage or ""):upper()
    end
    if not cid then
      local rn = (match.roundName or ""):upper()
      stage = stage ~= "" and stage or rn
      if rn:find("WORLD CUP") or rn:find("CUP") or rn:find("FINAL") or rn:find("GROUP") then
        cid = "worldcup"
      elseif rn:find("LEAGUE") or rn:find("WEEK") then
        cid = "league"
      else
        cid = "friendly"
      end
    end
  end
  if cid == "worldcup" then
    if stage:find("FINAL") or stage:find("SEMI") or stage:find("QUARTER") or stage:find("KNOCKOUT") then
      return "worldcup_final"
    end
    return "worldcup"
  elseif cid == "league" or cid == "career" then
    return "league"
  end
  return "friendly"
end

-- Draw subtle multi-band editorial scrim for guaranteed text legibility over photography
local function drawScrim(x, y, w, h, kind, dark)
  dark = dark or 0.65
  if kind == "left" then
    -- Left-side editorial negative space gradient for Main Menu navigation
    local steps = 14
    local sw = math.ceil((w * 0.66) / steps)
    for i = 0, steps - 1 do
      local t = 1 - (i / steps)
      local a = dark * (t * t) * 0.92
      love.graphics.setColor(0.035, 0.058, 0.115, a)
      love.graphics.rectangle("fill", x + i * sw, y, sw + 1, h)
    end
    -- Subtle top & bottom framing vignette
    love.graphics.setColor(0.035, 0.058, 0.115, dark * 0.35)
    love.graphics.rectangle("fill", x, y, w, h * 0.14)
    love.graphics.rectangle("fill", x, y + h * 0.84, w, h * 0.16)
  elseif kind == "broadcast" then
    -- Balanced top/bottom & center broadcast plate darkening
    love.graphics.setColor(0.035, 0.058, 0.115, dark * 0.56)
    love.graphics.rectangle("fill", x, y, w, h)
    love.graphics.setColor(0.025, 0.042, 0.088, dark * 0.55)
    love.graphics.rectangle("fill", x, y, w, h * 0.22)
    love.graphics.rectangle("fill", x, y + h * 0.76, w, h * 0.24)
  elseif kind == "full" then
    love.graphics.setColor(0.035, 0.058, 0.115, dark)
    love.graphics.rectangle("fill", x, y, w, h)
  end
end

-- Draw an aspect-preserving, scissored stadium backdrop + optional broadcast scrim
function Brand.drawCover(key, x, y, w, h, opts)
  if not (love and love.graphics) then return false end
  return Brand.drawCoverImage(Brand.getBackdrop(key), x, y, w, h, opts)
end

-- Same as drawCover for an already-loaded image (e.g. the selected stadium's establishing view).
function Brand.drawCoverImage(img, x, y, w, h, opts)
  if not (love and love.graphics) then return false end
  opts = opts or {}
  if not img then
    love.graphics.setColor(Brand.COLORS.obsidian)
    love.graphics.rectangle("fill", x, y, w, h)
    return false
  end
  local dx, dy, scale = Brand.coverTransform(
    img:getWidth(), img:getHeight(), x, y, w, h, opts.alignX or 0.5, opts.alignY or 0.5
  )
  local prevScissor = { love.graphics.getScissor() }
  local x1, y1 = love.graphics.transformPoint(x, y)        -- scissor is in target pixels
  local x2, y2 = love.graphics.transformPoint(x + w, y + h)
  love.graphics.setScissor(math.floor(x1), math.floor(y1), math.ceil(x2 - x1), math.ceil(y2 - y1))
  love.graphics.setColor(1, 1, 1, opts.alpha or 1)
  love.graphics.draw(img, dx, dy, 0, scale, scale)
  if opts.scrim then
    drawScrim(x, y, w, h, opts.scrim, opts.dark or 0.72)
  end
  if prevScissor[1] then
    love.graphics.setScissor(prevScissor[1], prevScissor[2], prevScissor[3], prevScissor[4])
  else
    love.graphics.setScissor()
  end
  love.graphics.setColor(1, 1, 1, 1)
  return true
end

-- Draw a crisp transparent brand logo variant inside (x, y, maxW, maxH) with zero stretching
function Brand.drawLogo(variant, x, y, maxW, maxH, alignX, alignY, alpha)
  if not (love and love.graphics) then return false end
  local img = Brand.getLogo(variant)
  if not img then return false end
  local dx, dy, scale = Brand.containTransform(
    img:getWidth(), img:getHeight(), x, y, maxW, maxH, alignX or 0.5, alignY or 0.5
  )
  love.graphics.setColor(1, 1, 1, alpha or 1)
  love.graphics.draw(img, dx, dy, 0, scale, scale)
  love.graphics.setColor(1, 1, 1, 1)
  return true
end

return Brand
