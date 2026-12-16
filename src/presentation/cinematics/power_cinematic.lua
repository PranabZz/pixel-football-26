-- power_cinematic.lua — Anime-style activation cinematics for the special power-ups.
--
-- Presentation only. main.lua starts a cinematic when the ability WOULD fire (match:abilityBlocked() == nil),
-- holds the simulation (no match:update -> clock, physics and AI untouched), and at the strike beat calls the
-- real match:activateAbility(). After the strike a short slow-motion window plays while the camera follows the
-- ball (its real trajectory) and eases back to the gameplay camera.
--
-- Pure (headless-testable): KINDS, start, update, simScale, camera, finished.
-- LÖVE drawing: drawWorld (inside the world transform), drawScreen (canvas space), drawPersistent /
-- drawPersistentScreen (Freezer ice + countdown + ice-crack, live for the whole freeze).
local Cine = {}

local ZOOM_IN   = 0.50   -- s: smooth push-in onto the player
local CLOSE     = 2.0    -- close-up zoom (integer = crisp pixels at the hold)
local POST      = 0.80   -- s: ease back out after the strike
local SLOWMO_T  = 0.35   -- s (real time) of slow motion right after the strike
local SLOWMO    = 0.30   -- simulation speed during it

-- Per ability: title, pose (sprite anim + frame time), palette, beats (seconds from start).
Cine.KINDS = {
  power_shot = {
    name = "POWER SHOT", pose = "kick", poseT = 0.10, shot = true,
    c1 = { 1.00, 0.80, 0.20 }, c2 = { 0.95, 0.26, 0.12 }, c3 = { 1.00, 0.98, 0.80 },
    cutIn = { 0.70, 1.70 }, execute = 2.20,
  },
  spinner_shot = {
    name = "SPINNER SHOT", pose = "lob", poseT = 0.09, shot = true, orbit = true,
    c1 = { 0.32, 0.92, 1.00 }, c2 = { 0.70, 0.36, 1.00 }, c3 = { 0.92, 1.00, 1.00 },
    cutIn = { 0.70, 1.75 }, execute = 2.30,
  },
  freezer = {
    name = "FREEZER", pose = "celebrate_siuuu", poseT = 0.36, freeze = true,
    c1 = { 0.55, 0.90, 1.00 }, c2 = { 0.20, 0.45, 0.95 }, c3 = { 0.92, 0.98, 1.00 },
    cutIn = { 0.60, 1.60 }, execute = 2.05,
  },
}
Cine.KINDS.power_kick = Cine.KINDS.power_shot
Cine.ZOOM, Cine.SLOWMO, Cine.SLOWMO_T, Cine.POST = CLOSE, SLOWMO, SLOWMO_T, POST

local function ease(k) k = math.max(0, math.min(1, k)); return k * k * (3 - 2 * k) end
local function lerp(a, b, k) return a + (b - a) * k end

-- Who the camera features: the ball carrier when it's ours, else the controlled player.
function Cine.focusPlayer(match)
  local o = match.ball.owner
  if o and o.team == 1 then return o end
  return match.ctrl
end

-- camCenter: current camera centre in world coords + zoom (so the push-in starts where the camera is).
function Cine.start(match, ability, player, camCx, camCy, camZoom, quality)
  local def = Cine.KINDS[ability]
  if not def or not player then return nil end
  local atk = (match.atkDir and match:atkDir(1)) or 1
  match._cineShown = true   -- tells the HUD not to repeat the ability title after the strike
  return {
    ability = ability, def = def, p = player, t = 0, executed = false, postT = 0, done = false,
    atk = atk, view = (atk >= 0) and "right" or "left",
    from = { x = camCx, y = camCy, zoom = camZoom or 1 },
    -- frame the player on the left/right third, facing open space towards goal
    focus = { x = player.x + atk * 34, y = player.y - 16 },
    quality = quality or "high", seed = math.floor((player.x or 0) * 7 + (player.y or 0) * 13) % 997,
  }
end

-- Advance; returns "execute" exactly once, on the strike beat.
function Cine.update(c, dt)
  if c.done then return nil end
  if not c.executed then
    c.t = c.t + dt
    if c.t >= c.def.execute then c.executed = true; return "execute" end
  else
    c.postT = c.postT + dt
    if c.postT >= POST then c.done = true end
  end
  return nil
end

-- Simulation speed multiplier: 0 = hold (no match:update at all), then slow motion, then normal.
function Cine.simScale(c)
  if not c or c.done then return 1 end
  if not c.executed then return 0 end
  if c.postT < SLOWMO_T then return SLOWMO end
  return 1
end

function Cine.finished(c) return c == nil or c.done end

-- One frame of the sequence against the real match. Fires the REAL activateAbility() on the strike beat,
-- sets the held pose for the renderer, and returns the simulation speed to run match:update at (0 = hold).
function Cine.step(c, match, dt)
  if Cine.update(c, dt) == "execute" then
    match._pose = nil
    -- specialist powers fire through the shared match:usePower path; legacy abilities through activateAbility
    local ok
    if c.specialist then ok = match:usePower(1, c.specialist) else ok = match:activateAbility() end
    if not ok then c.done = true end
  end
  match._pose = (not c.done) and Cine.pose(c) or nil
  return Cine.simScale(c)
end

-- Camera centre (world), zoom and rotation (radians) for this moment.
function Cine.camera(c, match)
  local def = c.def
  if not c.executed then
    local k = ease(c.t / ZOOM_IN)
    local drift = math.max(0, c.t - ZOOM_IN) * 0.05              -- slow push-in during the hold
    local x = lerp(c.from.x, c.focus.x, k)
    local y = lerp(c.from.y, c.focus.y, k)
    local zoom = lerp(c.from.zoom, CLOSE, k) + drift
    local rot = 0
    if def.orbit then rot = math.sin(c.t * 2.4) * 0.045 * k end  -- spinner: slight orbit around the player
    -- tension tremor building to the strike
    local tremor = math.max(0, (c.t - (def.execute - 0.45)) / 0.45)
    x = x + math.sin(c.t * 71) * tremor * 1.2
    y = y + math.cos(c.t * 83) * tremor * 0.8
    c.lastZoom, c.lastX, c.lastY = zoom, x, y
    return x, y, zoom, rot
  end
  local u = ease(c.postT / POST)
  local tx, ty
  if def.shot then
    local b = match.ball
    tx, ty = b.x, b.y - (b.z or 0)
  else
    tx, ty = c.p.x, c.p.y - 12   -- freezer: pull back around the activator so the wave reads
  end
  local x = lerp(c.lastX or c.focus.x, tx, u)
  local y = lerp(c.lastY or c.focus.y, ty, u)
  return x, y, lerp(c.lastZoom or CLOSE, 1.08, u), 0
end

-- Pose shown on the featured player while the simulation is held (render reads match._pose).
function Cine.pose(c)
  if c.executed then return nil end
  -- wind-up: idle stance for the push-in, then the ability pose
  if c.t < ZOOM_IN * 0.8 then return { p = c.p, anim = "idle", t = c.t, view = c.view } end
  return { p = c.p, anim = c.def.pose, t = c.def.poseT, view = c.view }
end

---------------------------------------------------------------- drawing (LÖVE)
local lg = love and love.graphics
local function col(c, a) lg.setColor(c[1], c[2], c[3], a or 1) end
local function hash(i, s) local x = math.sin(i * 12.9898 + s * 78.233) * 43758.5453; return x - math.floor(x) end

local function density(c) return (c.quality == "low") and 0.4 or ((c.quality == "medium") and 0.7 or 1) end

-- World-space effects around the featured player (call inside the camera transform, after drawWorld).
function Cine.drawWorld(c, match, time)
  if not lg then return end
  local def, p, b = c.def, c.p, match.ball
  local px, py = math.floor(p.x), math.floor(p.y)
  local bx, by = math.floor(b.x), math.floor(b.y - (b.z or 0))
  local n = density(c)
  lg.setLineStyle("rough"); lg.setLineWidth(1)
  if not c.executed then
    local k = ease(c.t / ZOOM_IN)
    -- anime focus lines converging on the player (re-rolled every 2 frames)
    local frame = math.floor(c.t * 30 / 2)
    local lines = math.floor(44 * n)
    for i = 1, lines do
      local a = hash(i, frame + c.seed) * math.pi * 2
      local r0 = 60 + hash(i + 7, frame) * 30
      local len = 40 + hash(i + 3, frame) * 90
      col(def.c3, (0.18 + 0.25 * hash(i, 3)) * k)
      lg.line(px + math.cos(a) * r0, py - 14 + math.sin(a) * r0 * 0.7,
        px + math.cos(a) * (r0 + len), py - 14 + math.sin(a) * (r0 + len) * 0.7)
    end
    -- aura: rising energy pixels around the body
    local charge = math.max(0, math.min(1, (c.t - ZOOM_IN) / (def.execute - ZOOM_IN)))
    local motes = math.floor((18 + 40 * charge) * n)
    for i = 1, motes do
      local ph = (time * (1.2 + hash(i, 1)) + hash(i, 2)) % 1
      local ax = px + (hash(i, 4) - 0.5) * 26 * (1 - ph * 0.4)
      local ay = py - ph * 46
      col((i % 3 == 0) and def.c3 or ((i % 2 == 0) and def.c1 or def.c2), (1 - ph) * (0.35 + 0.6 * charge))
      lg.rectangle("fill", math.floor(ax), math.floor(ay), (i % 4 == 0) and 2 or 1, 2)
    end
    -- outline glow ring at the feet
    col(def.c1, 0.35 + 0.4 * charge)
    lg.ellipse("line", px, py, 16 + 6 * charge, 6 + 2 * charge)
    -- energy gathering into the ball (converging streaks)
    if charge > 0.05 then
      local streams = math.floor(16 * n)
      for i = 1, streams do
        local a = hash(i, 9) * math.pi * 2
        local ph = (time * 2.2 + hash(i, 5)) % 1
        local r = (1 - ph) * 46
        col(def.c1, ph * charge)
        lg.rectangle("fill", math.floor(bx + math.cos(a) * r), math.floor(by - 2 + math.sin(a) * r * 0.6), 2, 2)
      end
      col(def.c3, 0.5 + 0.5 * charge)
      lg.circle("line", bx, by - 2, 4 + 3 * charge + math.sin(time * 30))
    end
    -- per-ability signature
    if def.orbit then -- spinner: spiral rings orbiting the ball
      for ring = 0, 2 do
        local ang = time * (9 + ring * 3) + ring * 2.1
        for k2 = 0, 5 do
          local a = ang + k2 * math.pi / 3
          col(ring == 1 and def.c2 or def.c1, 0.85 * charge)
          lg.rectangle("fill", math.floor(bx + math.cos(a) * (8 + ring * 5)), math.floor(by - 2 + math.sin(a) * (4 + ring * 2)), 2, 2)
        end
      end
    elseif def.freeze then -- freezer: ice crystals forming in a circle on the ground
      local crystals = math.floor(14 * n)
      for i = 1, crystals do
        local a = i / crystals * math.pi * 2 + time * 0.6
        local r = 22 + 6 * math.sin(time * 3 + i)
        local cx, cy = px + math.cos(a) * r, py + math.sin(a) * r * 0.42
        col(def.c3, 0.4 + 0.5 * charge)
        lg.polygon("fill", cx, cy - 5 * charge - 1, cx + 2, cy, cx, cy + 1, cx - 2, cy)
      end
    else -- power: ground cracks + dust under the planted foot
      if charge > 0.3 then
        col({ 0.20, 0.14, 0.08 }, 0.7 * charge)
        for i = 1, 5 do
          local a = hash(i, 11) * math.pi * 2
          lg.line(px, py, px + math.cos(a) * (6 + 10 * charge), py + math.sin(a) * (3 + 4 * charge))
        end
        for i = 1, math.floor(10 * n) do
          local ph = (time * 1.6 + hash(i, 12)) % 1
          col({ 0.80, 0.72, 0.56 }, (1 - ph) * 0.7)
          lg.rectangle("fill", math.floor(px + (hash(i, 13) - 0.5) * 30), math.floor(py - ph * 10), 1, 1)
        end
      end
    end
  else
    -- strike burst at the launch point
    local u = c.postT / 0.45
    if u < 1 then
      local lx, ly = c.focus.x - c.atk * 34, c.focus.y + 14
      col(def.c3, 1 - u); lg.ellipse("line", lx, ly - 4, 8 + u * 40, 4 + u * 18)
      col(def.c1, (1 - u) * 0.8); lg.ellipse("line", lx, ly - 4, 4 + u * 26, 2 + u * 12)
      for i = 1, math.floor(14 * n) do
        local a = hash(i, 21) * math.pi * 2
        local r = u * (20 + 30 * hash(i, 22))
        col(i % 2 == 0 and def.c1 or def.c2, 1 - u)
        lg.rectangle("fill", math.floor(lx + math.cos(a) * r), math.floor(ly - 4 + math.sin(a) * r * 0.5), 2, 2)
      end
    end
  end
  lg.setColor(1, 1, 1, 1)
end

-- Canvas-space overlay: letterbox, cut-in close-up (real sprite of the real player), title, impact frame.
-- actor: the featured player's baked sprite actor (actors[team][slot]).
function Cine.drawScreen(c, match, actor, vw, vh)
  if not lg then return end
  local Pix = require("src.ui.pixfont")
  local def = c.def
  local t = c.t
  local held = not c.executed
  local k = held and ease(t / ZOOM_IN) or (1 - ease(c.postT / 0.35))
  -- spotlight vignette centred on the player's on-screen position (chunky pixel radial gradient)
  if k > 0.01 then
    local z = c.lastZoom or 1
    local sx = vw / 2 + (c.p.x - (c.lastX or c.p.x)) * z
    local sy = vh / 2 + (c.p.y - 14 - (c.lastY or c.p.y)) * z
    local img = Cine.vignette()
    lg.setColor(1, 1, 1, k)
    lg.draw(img, math.floor(sx), math.floor(sy), 0, 10, 10, img:getWidth() / 2, img:getHeight() / 2)
  end
  -- letterbox bars
  local bar = math.floor(22 * k)
  if bar > 0 then
    lg.setColor(0, 0, 0, 1)
    lg.rectangle("fill", 0, 0, vw, bar); lg.rectangle("fill", 0, vh - bar, vw, bar)
  end
  -- cut-in band: a slanted panel with the player's upper body at 4x and the ability name
  local a0, a1 = def.cutIn[1], def.cutIn[2]
  if held and t >= a0 and t <= a1 then
    local slide = math.min(1, (t - a0) / 0.12)
    local out = math.max(0, (t - (a1 - 0.12)) / 0.12)
    local off = math.floor((1 - ease(slide)) * -vw + ease(out) * vw)
    local by, bh = math.floor(vh * 0.30), math.floor(vh * 0.36)
    local slant = 24
    lg.push(); lg.translate(off, 0)
    col({ 0.02, 0.03, 0.06 }, 0.92)
    lg.polygon("fill", slant, by, vw + slant, by, vw - slant, by + bh, -slant, by + bh)
    -- streaming speed lines inside the band
    for i = 1, math.floor(26 * density(c)) do
      local yy = by + 3 + hash(i, 31) * (bh - 6)
      local len = 30 + hash(i, 32) * 120
      local xx = ((hash(i, 33) * vw + t * (500 + 400 * hash(i, 34))) % (vw + 200)) - 100
      col(i % 3 == 0 and def.c1 or def.c2, 0.30 + 0.35 * hash(i, 35))
      lg.rectangle("fill", math.floor(vw - xx), math.floor(yy), math.floor(len), 1)
    end
    col(def.c1); lg.polygon("fill", slant, by, vw + slant, by, vw + slant - 1, by + 2, slant - 1, by + 2)
    col(def.c2); lg.polygon("fill", -slant + 1, by + bh - 2, vw - slant + 1, by + bh - 2, vw - slant, by + bh, -slant, by + bh)
    -- the real player sprite (same baked actor as in play) at 6x: head + upper body framed in the band.
    -- Framed from the pose's own head anchor, so every pose lands the face near the band top.
    if actor then
      lg.setScissor(math.max(0, off), by + 2, vw, bh - 4)
      local sc = 6
      local _, hy = actor:anchor(def.pose, def.poseT, "right", "head")
      local fx, fy = math.floor(vw * 0.20) + math.floor(math.sin(t * 60)), math.floor(by + 30 - hy * sc)
      lg.setColor(def.c2[1], def.c2[2], def.c2[3], 0.65)                 -- rim-light silhouette
      actor:draw(def.pose, def.poseT, fx - 3, fy, sc, "right")
      actor:draw(def.pose, def.poseT, fx + 3, fy, sc, "right")
      lg.setColor(1, 1, 1, 1)
      actor:draw(def.pose, def.poseT, fx, fy, sc, "right")
      lg.setScissor()
    end
    -- ability title + player name
    local tx = math.floor(vw * 0.42)
    local jitter = (t - a0 < 0.2) and math.floor(math.sin(t * 90) * 2) or 0
    Pix.arcadeTitle(def.name, tx + jitter, by + math.floor(bh / 2) - 18, 3, "left", nil,
      { def.c3[1], def.c3[2], def.c3[3], 1 }, { def.c1[1], def.c1[2], def.c1[3], 1 })
    local nm = (c.p.name or ""):upper()
    if c.p.num then nm = "#" .. c.p.num .. "  " .. nm end
    Pix.print(nm, tx + 2, by + math.floor(bh / 2) + 10, 1, { def.c1[1], def.c1[2], def.c1[3], 1 }, nil, nil, true)
    lg.pop()
  end
  -- impact frame on the strike: white flash, then a palette frame (2-3 frames each)
  local d = held and (def.execute - t) or -c.postT
  if d <= 0.07 and d > 0 then
    lg.setColor(1, 1, 1, 0.85); lg.rectangle("fill", 0, 0, vw, vh)
  elseif d <= 0 and d > -0.08 then
    col(def.c2, 0.35); lg.rectangle("fill", 0, 0, vw, vh)
  end
  lg.setColor(1, 1, 1, 1)
end

-- 128x72 radial darkening (nearest-filtered when scaled, so it stays pixel-chunky). Built once.
local vignetteImg
function Cine.vignette()
  if vignetteImg then return vignetteImg end
  local W, H = 128, 72
  local d = love.image.newImageData(W, H)
  for y = 0, H - 1 do
    for x = 0, W - 1 do
      local nx, ny = (x + 0.5 - W / 2) / (W / 2), (y + 0.5 - H / 2) / (H / 2)
      local r = math.sqrt(nx * nx + ny * ny)
      local a = math.max(0, math.min(1, (r - 0.14) / 0.40)) * 0.68
      d:setPixel(x, y, 0.02, 0.03, 0.07, a)
    end
  end
  vignetteImg = love.graphics.newImage(d)
  vignetteImg:setFilter("nearest", "nearest")
  return vignetteImg
end

---------------------------------------------------------------- Freezer: persistent world + screen effects
-- Lives on match._freezeFx for the whole freeze, independent of the activation cinematic.
function Cine.drawPersistent(match, time, dt)
  if not lg then return end
  local fx = match._freezeFx
  local rem = match.freezeRemaining or 0
  if rem > 0 and not fx then
    local o = Cine.focusPlayer(match) or match.ball
    fx = { t = 0, ox = o.x, oy = o.y, cracks = nil }
    match._freezeFx = fx
  end
  if not fx then return end
  fx.t = fx.t + (dt or 0)
  local I = Cine.KINDS.freezer
  lg.setLineStyle("rough"); lg.setLineWidth(1)
  -- energy wave sweeping the pitch from the activator
  if fx.t < 1.1 then
    local r = fx.t / 1.1 * 1400
    col(I.c1, 0.85 * (1 - fx.t / 1.1)); lg.ellipse("line", fx.ox, fx.oy, r, r * 0.55)
    col(I.c3, 0.6 * (1 - fx.t / 1.1)); lg.ellipse("line", fx.ox, fx.oy, r * 0.96, r * 0.53)
  end
  if rem > 0 then
    -- frozen players: ice shell + crystals (outline only so the sprite stays readable)
    for _, q in ipairs(match.players) do
      if q.state == "frozen" then
        local qx, qy = math.floor(q.x), math.floor(q.y)
        local grow = math.min(1, math.max(0, (fx.t - math.abs(q.x - fx.ox) / 1400 * 1.1) / 0.3))
        if grow > 0 then
          col(I.c1, 0.22 * grow); lg.rectangle("fill", qx - 8, qy - 30, 16, 31)
          col(I.c3, 0.85 * grow); lg.rectangle("line", qx - 8.5, qy - 30.5, 17, 32)
          col(I.c3, 0.9 * grow)
          lg.polygon("fill", qx - 10, qy, qx - 7, qy - 9 * grow, qx - 5, qy)
          lg.polygon("fill", qx + 5, qy, qx + 8, qy - 12 * grow, qx + 10, qy)
          lg.rectangle("fill", qx - 5, qy - 26, 2, 6)
        end
      end
    end
    fx.frozenList = {}
    for _, q in ipairs(match.players) do if q.state == "frozen" then fx.frozenList[#fx.frozenList + 1] = q end end
  elseif not fx.cracks then
    -- thaw: shards burst off everyone who was frozen
    fx.cracks = { t = 0, list = fx.frozenList or {} }
  end
  if fx.cracks then
    local cr = fx.cracks
    cr.t = cr.t + (dt or 0)
    local u = cr.t / 0.6
    for qi, q in ipairs(cr.list) do
      for i = 1, 8 do
        local a = hash(i, qi) * math.pi * 2
        local r = u * (10 + 14 * hash(i + 1, qi))
        col(I.c3, 1 - u)
        lg.rectangle("fill", math.floor(q.x + math.cos(a) * r), math.floor(q.y - 14 + math.sin(a) * r - u * 6), 2, 2)
      end
    end
    if u >= 1 then match._freezeFx = nil end
  end
  lg.setColor(1, 1, 1, 1)
end

-- Cold tint + frost corners + countdown ring while the freeze is active (canvas space).
function Cine.drawPersistentScreen(match, vw, vh)
  if not lg then return end
  local rem = match.freezeRemaining or 0
  if rem <= 0 then return end
  local I = Cine.KINDS.freezer
  col(I.c2, 0.10); lg.rectangle("fill", 0, 0, vw, vh)
  -- frost creeping in from the corners
  for i = 0, 3 do
    local a = 0.16 - i * 0.035
    col(I.c3, a)
    local s = 26 - i * 6
    lg.polygon("fill", 0, 0, s * 2, 0, 0, s * 2)
    lg.polygon("fill", vw, 0, vw - s * 2, 0, vw, s * 2)
    lg.polygon("fill", 0, vh, s * 2, vh, 0, vh - s * 2)
    lg.polygon("fill", vw, vh, vw - s * 2, vh, vw, vh - s * 2)
  end
  -- countdown ring (top centre, under the scoreboard row)
  local cx, cy, r = vw - 30, 50, 9   -- right side, clear of the scoreboard and on-pitch toasts
  local frac = rem / 15
  col({ 0.02, 0.06, 0.12 }, 0.85); lg.circle("fill", cx, cy, r + 3)
  col(I.c1); lg.setLineWidth(2)
  lg.arc("line", "open", cx, cy, r, -math.pi / 2, -math.pi / 2 + frac * math.pi * 2, 24)
  lg.setLineWidth(1)
  local Pix = require("src.ui.pixfont")
  Pix.print(tostring(math.ceil(rem)), cx - 10, cy - 3, 1, { 1, 1, 1, 1 }, "center", 20, true)
  lg.setColor(1, 1, 1, 1)
end

return Cine
