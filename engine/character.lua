-- Renders ONE frame of a character: config + pose + view -> Canvas (+ anchor points).
-- Clean lineless retro pixel-art style: soft 3-tone shading, rounded minimalist faces,
-- expressive chunky hair, athletic torso/baggy shorts, colorful boots, and GK gloves.
-- Views: "right" (moving left->right), "left" (right->left), "front" (facing camera), "back".
local C = require("engine.color")
local Canvas = require("engine.canvas")

local R = { W = 48, H = 48, HIP_X = 24, HIP_Y = 33 }
R.GROUND = R.HIP_Y + 10            -- bottom pixel row of a standing character
R.VIEWS = { "right", "left", "front", "back" }
local DEPTH_K = 0.2

function R.palette(cfg)
  local p = {}
  for _, k in ipairs{"skin","hair","jersey","jersey2","shorts","socks","shoes"} do
    p[k] = C.ramp(cfg[k] or "#888888")
  end
  p.outline = C.hex(cfg.outline or "#1b1526")
  for _, k in ipairs{"headband","cap","scarf","scarf2","facepaint"} do
    if cfg[k] then p[k] = C.ramp(cfg[k]) end
  end
  local function lum(c) return 0.3*c[1] + 0.59*c[2] + 0.11*c[3] end
  local j, j2 = lum(p.jersey.base), lum(p.jersey2.base)
  p.number = (math.abs(j - j2) > 0.3) and p.jersey2.base or ((j > 0.5) and {0.08,0.08,0.12,1} or {0.96,0.96,0.96,1})
  return p
end

local function rnd(v) return math.floor(v + 0.5) end
local function add(a, b) return { a[1]+b[1], a[2]+b[2] } end

local function limb(cv, a, b, size, colorAt)
  local pts = Canvas.linePoints(a[1], a[2], b[1], b[2])
  for i, p in ipairs(pts) do
    cv:rect(p[1], p[2], size, size, colorAt((i-1) / math.max(1, #pts-1)))
  end
end

-- Athletic torso with crisp kit patterns (plain, vertical stripes, hoops, sleeves) & soft 3-tone shading
local function drawTorso(cv, hip, chest, P, cfg, hw, hh)
  local pts = Canvas.linePoints(hip[1], hip[2], chest[1], chest[2])
  local done, style = {}, cfg.jerseyStyle or "plain"
  for i, pt in ipairs(pts) do
    local f = (i-1) / math.max(1, #pts-1)
    for dy = -hh, hh do for dx = -hw, hw do
      -- Taper waist slightly at bottom for a clean athletic silhouette
      local skip = (i == 1 and math.abs(dx) == hw and hw >= 3)
      if not skip then
        local x, y = pt[1]+dx, pt[2]+dy
        local key = (y+50)*200 + (x+50)
        if not done[key] then
          done[key] = true
          local ramp
          if i <= 2 and dy >= 0 then
            ramp = P.shorts
          elseif style == "stripe" and ((dx + 10) % 2 == 0) then
            ramp = P.jersey2
          elseif style == "hoops" and (math.floor(f * 4) % 2 == 1) then
            ramp = P.jersey2
          elseif style == "sash" and math.abs(dx - (f - 0.5) * hw * 2) <= 1 then
            ramp = P.jersey2
          elseif style == "halves" and dx > 0 then
            ramp = P.jersey2
          elseif style == "fade" and (f > 0.72 or (f > 0.5 and (dx + dy) % 2 == 0)) then
            ramp = P.jersey2
          else
            ramp = P.jersey
          end
          local col = ramp.base
          if dx == -hw then col = ramp.dark
          elseif dx == hw and i > 1 then col = ramp.light
          elseif dy == hh and i == 1 then col = ramp.dark end
          cv:set(x, y, col)
        end
      end
    end end
  end
end

-- Bent athletic arm + optional goalkeeper gloves
local function drawArm(cv, sh, hand, P, cfg, dark, bend)
  local sleeve = (cfg.jerseyStyle == "sleeves") and P.jersey2 or P.jersey
  local slen = cfg.sleeveLen or 0.48
  local dx, dy = hand[1] - sh[1], hand[2] - sh[2]
  local d = math.sqrt(dx*dx + dy*dy)
  if bend and d < 6.4 and d > 1.5 then
    local off = math.min(1.8, (6.6 - d) * 0.42)
    local elb = { (sh[1] + hand[1])*0.5 - off, (sh[2] + hand[2])*0.5 + 0.6 }
    limb(cv, sh, elb, 2, function(f)
      local r = (f*0.5 < slen) and sleeve or P.skin
      return dark and r.dark or r.base
    end)
    limb(cv, elb, hand, 2, function(f)
      local r = (0.5 + f*0.5 < slen) and sleeve or P.skin
      return dark and r.dark or r.base
    end)
  else
    limb(cv, sh, hand, 2, function(f)
      local r = (f < slen) and sleeve or P.skin
      return dark and r.dark or r.base
    end)
  end
  -- Goalkeeper gloves (dark palm + white wrist cuff)
  if cfg.number == "1" or cfg.gloves then
    cv:rect(hand[1], hand[2], 2, 2, dark and { 0.14, 0.14, 0.18, 1 } or { 0.20, 0.20, 0.26, 1 })
    cv:set(hand[1], hand[2], { 0.96, 0.96, 0.98, 1 })
  end
end

-- Expressive bent leg with fuller football shorts, knee/shin, socks, and colorful cleats
local function drawLeg(cv, hip, foot, P, dark, shoeDx, bend)
  local dx, dy = foot[1] - hip[1], foot[2] - hip[2]
  local d = math.sqrt(dx*dx + dy*dy)
  local function sockCol(f, cut)
    if f < cut then return dark and P.skin.dark or P.skin.base end
    if f < cut + 0.14 then return dark and P.jersey2.dark or P.jersey2.base end
    return dark and P.socks.dark or P.socks.base
  end
  if bend and d < 8.6 and d > 2.0 then
    local off = math.min(2.8, (8.8 - d) * 0.68)
    local knee = { (hip[1] + foot[1])*0.5 + off, (hip[2] + foot[2])*0.5 - 0.3 }
    -- Fuller baggy shorts on upper thigh (size 3 -> 2)
    limb(cv, hip, knee, 2, function(f)
      local r = (f < 0.68) and P.shorts or P.skin
      return dark and r.dark or r.base
    end)
    cv:rect(hip[1], hip[2], 3, 3, dark and P.shorts.dark or P.shorts.base)
    limb(cv, knee, foot, 2, function(f) return sockCol(f, 0.18) end)
  else
    limb(cv, hip, foot, 2, function(f)
      if f < 0.36 then return dark and P.shorts.dark or P.shorts.base end
      return sockCol(f, 0.54)
    end)
    cv:rect(hip[1], hip[2], 3, 2, dark and P.shorts.dark or P.shorts.base)
  end
  local sx = foot[1] + (shoeDx or 0)
  cv:rect(sx, foot[2], 3, 2, dark and P.shoes.dark or P.shoes.base)
  cv:set(sx + (dark and 0 or 2), foot[2], P.shoes.light)
end

---------------------------------------------------------------- jersey numbers (back view)
local FONT = {
  ["0"]={"111","101","101","101","111"}, ["1"]={"010","110","010","010","111"},
  ["2"]={"111","001","111","100","111"}, ["3"]={"111","001","111","001","111"},
  ["4"]={"101","101","111","001","001"}, ["5"]={"111","100","111","001","111"},
  ["6"]={"111","100","111","101","111"}, ["7"]={"111","001","010","010","010"},
  ["8"]={"111","101","111","101","111"}, ["9"]={"111","101","111","001","111"},
}
local function drawNumber(cv, str, cx, top, col)
  str = tostring(str)
  local x0 = cx - math.floor((#str*3 + (#str-1)) / 2)
  for n = 1, #str do
    local g = FONT[str:sub(n,n)]
    if g then for j = 1, 5 do for i = 1, 3 do
      if g[j]:sub(i,i) == "1" then cv:set(x0 + (n-1)*4 + i - 1, top + j - 1, col) end
    end end end
  end
end

-- Clean rounded 7x7 minimalist face (no heavy outline, no eyes — just soft warm shading!)
local function drawRoundedFace(cv, hx, hy, P, sideView)
  cv:rect(hx + 1, hy, 5, 7, P.skin.base)
  cv:rect(hx, hy + 1, 7, 5, P.skin.base)
  -- soft top highlight & chin/back shadow
  cv:rect(hx + 2, hy + 1, 3, 1, P.skin.light)
  cv:rect(hx + 1, hy + 6, 5, 1, P.skin.dark)
  if sideView then
    cv:rect(hx, hy + 2, 1, 4, P.skin.dark)
    cv:set(hx + 6, hy + 3, P.skin.light) -- subtle cheek/nose warmth
  end
end

---------------------------------------------------------------- SIDE view head
local function drawHeadSide(cv, chest, pose, P, cfg)
  local hx = rnd(chest[1] + pose.head[1] - 3)
  local hy = rnd(chest[2] + pose.head[2] - 3)
  local hair, style = P.hair, cfg.hairStyle or "short"

  if style == "afro" then
    cv:disc(hx + 2, hy + 1, 5, hair.dark)
    cv:disc(hx + 3, hy + 1, 4, hair.base)
    cv:rect(hx + 1, hy - 3, 3, 1, hair.light)
  elseif style == "long" then
    cv:rect(hx - 2, hy + 1, 3, 8, hair.dark)
    cv:rect(hx - 1, hy + 2, 2, 6, hair.base)
  elseif style == "ponytail" then
    cv:rect(hx - 2, hy + 1, 2, 2, hair.dark); cv:rect(hx - 4, hy + 2, 2, 4, hair.base)
  elseif style == "bun" then
    cv:rect(hx - 2, hy - 3, 4, 3, hair.base); cv:set(hx - 1, hy - 3, hair.light)
  elseif style == "mohawk" then
    cv:rect(hx + 1, hy - 3, 5, 4, hair.base); cv:rect(hx + 2, hy - 3, 3, 1, hair.light)
  end

  drawRoundedFace(cv, hx, hy, P, true)

  if style == "short" then
    -- Expressive messy/spiky football hair like the reference!
    cv:rect(hx - 1, hy - 1, 8, 3, hair.base)
    cv:rect(hx - 1, hy + 2, 3, 3, hair.dark)
    cv:set(hx, hy - 2, hair.base); cv:set(hx + 2, hy - 2, hair.light); cv:set(hx + 5, hy - 2, hair.base)
    cv:set(hx + 6, hy + 1, hair.base) -- bangs
  elseif style == "long" or style == "ponytail" or style == "bun" then
    cv:rect(hx - 1, hy - 1, 8, 3, hair.base); cv:rect(hx - 1, hy + 2, 2, 3, hair.dark)
    cv:rect(hx + 1, hy - 1, 3, 1, hair.light)
  elseif style == "buzz" then
    cv:rect(hx + 1, hy, 5, 1, hair.base); cv:rect(hx, hy + 1, 2, 2, hair.dark)
  elseif style == "mohawk" then
    cv:rect(hx, hy - 1, 6, 1, hair.base)
  elseif style == "afro" then
    cv:rect(hx + 3, hy + 2, 4, 4, P.skin.base)
    cv:rect(hx + 3, hy + 6, 3, 1, P.skin.dark)
    cv:rect(hx + 1, hy - 2, 6, 3, hair.base)
    cv:rect(hx + 2, hy - 2, 3, 1, hair.light)
  end
  if P.cap then
    cv:rect(hx - 1, hy - 2, 8, 3, P.cap.base)
    cv:rect(hx + 5, hy + 1, 4, 1, P.cap.dark)
  end
  if P.headband then cv:rect(hx - 1, hy + 1, 8, 1, P.headband.base) end
  return hx + 3, hy + 3
end

---------------------------------------------------------------- FRONT / BACK head
local function drawHeadFront(cv, hx, hy, P, cfg)
  local hair, style = P.hair, cfg.hairStyle or "short"
  if style == "afro" then
    cv:disc(hx + 3, hy + 1, 5, hair.dark)
    cv:disc(hx + 3, hy + 1, 4, hair.base)
    cv:rect(hx + 2, hy - 3, 3, 1, hair.light)
  elseif style == "long" then
    cv:rect(hx - 1, hy + 2, 2, 8, hair.dark); cv:rect(hx + 6, hy + 2, 2, 8, hair.base)
  elseif style == "ponytail" then
    cv:rect(hx + 7, hy + 2, 2, 5, hair.dark)
  elseif style == "bun" then
    cv:rect(hx + 2, hy - 3, 3, 3, hair.base)
  elseif style == "mohawk" then
    cv:rect(hx + 2, hy - 3, 3, 4, hair.base)
  end

  if style == "afro" then
    cv:rect(hx + 1, hy + 2, 5, 5, P.skin.base)
    cv:rect(hx + 1, hy + 6, 5, 1, P.skin.dark)
  else
    drawRoundedFace(cv, hx, hy, P, false)
  end

  if style == "short" then
    cv:rect(hx - 1, hy - 1, 9, 3, hair.base)
    cv:rect(hx - 1, hy + 2, 1, 2, hair.dark); cv:rect(hx + 7, hy + 2, 1, 2, hair.base)
    cv:set(hx + 1, hy - 2, hair.base); cv:set(hx + 3, hy - 2, hair.light); cv:set(hx + 5, hy - 2, hair.base)
  elseif style == "long" or style == "ponytail" or style == "bun" then
    cv:rect(hx - 1, hy - 1, 9, 3, hair.base)
    cv:rect(hx - 1, hy + 2, 1, 2, hair.dark); cv:rect(hx + 7, hy + 2, 1, 2, hair.base)
    cv:rect(hx + 2, hy - 1, 3, 1, hair.light)
  elseif style == "buzz" then
    cv:rect(hx + 1, hy, 5, 1, hair.base); cv:set(hx, hy + 1, hair.dark); cv:set(hx + 6, hy + 1, hair.dark)
  elseif style == "mohawk" then
    cv:rect(hx + 2, hy, 3, 1, hair.base)
  end
  if P.cap then
    cv:rect(hx - 1, hy - 2, 9, 3, P.cap.base)
    cv:rect(hx - 1, hy + 1, 9, 1, P.cap.dark)
  elseif P.headband then cv:rect(hx - 1, hy + 1, 9, 1, P.headband.base) end
end

local function drawHeadBack(cv, hx, hy, P, cfg)
  local hair, style = P.hair, cfg.hairStyle or "short"
  drawRoundedFace(cv, hx, hy, P, false)
  if style == "short" or style == "long" or style == "ponytail" or style == "bun" then
    cv:rect(hx - 1, hy - 1, 9, 7, hair.base); cv:rect(hx - 1, hy + 5, 9, 1, hair.dark)
    cv:rect(hx + 2, hy - 1, 3, 1, hair.light)
    if style == "short" then cv:set(hx + 1, hy - 2, hair.base); cv:set(hx + 4, hy - 2, hair.light) end
    if style == "long" then cv:rect(hx - 1, hy + 6, 9, 3, hair.dark) end
    if style == "ponytail" then cv:rect(hx + 3, hy + 5, 2, 6, hair.dark) end
    if style == "bun" then cv:rect(hx + 2, hy - 3, 3, 3, hair.base) end
  elseif style == "buzz" then cv:rect(hx, hy, 7, 5, hair.dark)
  elseif style == "mohawk" then cv:rect(hx + 2, hy - 3, 3, 9, hair.base)
  elseif style == "afro" then cv:disc(hx + 3, hy + 1, 5, hair.base) end
  if P.cap then cv:rect(hx - 1, hy - 2, 9, 5, P.cap.base); cv:rect(hx - 1, hy + 2, 9, 1, P.cap.dark)
  elseif P.headband then cv:rect(hx - 1, hy + 2, 9, 1, P.headband.base) end
end

---------------------------------------------------------------- shared finish (lineless + crisp slide dust)
local DUST = { {-3,0},{-6,1},{-8,0},{-11,1},{-5,-1},{-9,-1},{-13,0},{-2,-2},{-7,2},{-15,1} }
local function finish(cv, P, pose, cx, frontal)
  -- Lineless clean pixel art (no heavy black outline!), just crisp slide dust puffs
  if (pose.dust or 0) > 0.2 then
    for i = 1, math.min(#DUST, math.floor(pose.dust * 3 + 0.5)) do
      local d = DUST[i]
      local dx = frontal and ((i % 2 == 0 and 1 or -1) * (math.abs(d[1]) * 0.6 + 3)) or d[1]
      cv:set(cx + dx, R.GROUND - d[2], (i % 2 == 0) and {0.94,0.92,0.86,1} or {0.82,0.78,0.70,1})
    end
  end
end

---------------------------------------------------------------- SIDE render
local function renderSide(cfg, pose, P)
  local cv = Canvas.new(R.W, R.H)
  local hip = { R.HIP_X + pose.hip[1], R.HIP_Y + pose.hip[2] }
  local chest = add(hip, pose.chest)
  local shF, shB = { chest[1] + 1, chest[2] - 1 }, { chest[1] - 1, chest[2] - 1 }
  local handF, handB = add(shF, pose.armF), add(shB, pose.armB)
  local footF, footB = add(hip, pose.legF), add(hip, pose.legB)

  drawArm(cv, shB, handB, P, cfg, true, true)
  drawLeg(cv, { hip[1] - 1, hip[2] }, footB, P, true, 0, true)
  drawTorso(cv, hip, chest, P, cfg, 3, 2)
  cv:rect(rnd(chest[1]) - 1, rnd(chest[2]) - 2, 3, 1, P.jersey2.base) -- collar trim
  drawLeg(cv, { hip[1] + 1, hip[2] }, footF, P, false, 0, true)
  if P.scarf then
    cv:rect(chest[1]-2, chest[2]-3, 5, 2, P.scarf.base)
    cv:rect(chest[1]-3, chest[2]-2, 1, 5, (P.scarf2 or P.scarf).base)
  end
  local hcx, hcy = drawHeadSide(cv, chest, pose, P, cfg)
  drawArm(cv, shF, handF, P, cfg, false, true)
  finish(cv, P, pose, hip[1], false)
  return cv, { handF = handF, handB = handB, footF = { footF[1]+1, footF[2]+1 },
               footB = { footB[1]+1, footB[2]+1 }, head = { hcx, hcy }, hip = hip }
end

---------------------------------------------------------------- FRONT / BACK render
local function renderFrontal(cfg, pose, P, back)
  local vs = back and -1 or 1
  local cv = Canvas.new(R.W, R.H)
  local cx = R.HIP_X
  local function sy(depth) return depth * DEPTH_K * vs end
  local hipY = R.HIP_Y + pose.hip[2] + sy(pose.hip[1])
  local chestY = hipY + pose.chest[2] + sy(pose.chest[1])
  local wide = pose.wide or 0
  local sF = back and 1 or -1
  local anc = {}

  local legs = { { side = sF, foot = pose.legF, tag = "F" }, { side = -sF, foot = pose.legB, tag = "B" } }
  table.sort(legs, function(a, b) return a.foot[1]*vs < b.foot[1]*vs end)
  for _, L in ipairs(legs) do
    local lx = cx + (L.side < 0 and -2 or 1)
    local fx = lx + L.side * wide * 0.6
    local fy = hipY + L.foot[2] + sy(L.foot[1])
    drawLeg(cv, { lx, hipY }, { fx, fy }, P, L.side < 0, L.side < 0 and -1 or 0)
    anc["foot" .. L.tag] = { fx + 1, fy + 1 }
  end

  drawTorso(cv, { cx, hipY }, { cx, chestY }, P, cfg, 3, 2)
  local cy = rnd(chestY)
  if back then
    cv:rect(cx-2, cy-2, 5, 1, P.jersey2.base)
  else
    cv:rect(cx-1, cy-2, 3, 1, P.skin.dark); cv:set(cx, cy-1, P.skin.dark)
    cv:set(cx-2, cy-2, P.jersey2.base); cv:set(cx+2, cy-2, P.jersey2.base)
  end
  if P.scarf then
    cv:rect(cx-3, cy-1, 7, 2, P.scarf.base)
    if not back then cv:rect(cx+1, cy+1, 2, 4, (P.scarf2 or P.scarf).base) end
  end

  local hx = cx - 3
  local hy = rnd(chestY + pose.head[2] - 3 + sy(pose.head[1]))
  if back then drawHeadBack(cv, hx, hy, P, cfg) else drawHeadFront(cv, hx, hy, P, cfg) end
  if back and cfg.number then drawNumber(cv, cfg.number, cx, cy - 1, P.number) end
  anc.head = { cx, hy + 3 }

  local arms = { { side = sF, hand = pose.armF, tag = "F" }, { side = -sF, hand = pose.armB, tag = "B" } }
  table.sort(arms, function(a, b) return a.hand[1]*vs < b.hand[1]*vs end)
  for _, A in ipairs(arms) do
    local sx = cx + (A.side < 0 and -5 or 4)
    local shy = chestY - 1
    local extra = 1 + wide + math.max(0, -A.hand[2]) * 0.35
    local h = { sx + A.side * extra, shy + A.hand[2] + sy(A.hand[1]) }
    drawArm(cv, { sx, shy }, h, P, cfg, A.side < 0)
    anc["hand" .. A.tag] = h
  end
  anc.hip = { cx, hipY }
  finish(cv, P, pose, cx, true)
  return cv, anc
end

---------------------------------------------------------------- public
function R.render(cfg, pose, P, view)
  P = P or R.palette(cfg)
  view = view or "right"
  local cv, anc
  if view == "front" or view == "back" then cv, anc = renderFrontal(cfg, pose, P, view == "back")
  else cv, anc = renderSide(cfg, pose, P) end
  if view == "left" then
    cv = cv:flipX(R.HIP_X)
    for _, a in pairs(anc) do a[1] = 2*R.HIP_X - a[1] end
  end
  for _, a in pairs(anc) do a[1], a[2] = rnd(a[1]), rnd(a[2]) end
  return cv, anc
end
return R
