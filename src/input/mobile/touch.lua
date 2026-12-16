-- eFootball-Inspired Mobile Multi-Touch Controls:
-- Left: floating 360-deg virtual joystick.
-- Right: 4 large ergonomic emerald-green circular buttons in a natural thumb arc (larger Dash/Press anchor)
-- with automatic Attack/Defense context switching & directional flick gestures (lob pass, lob shot, slide tackle).
-- Auto-enabled on Android/iOS; toggleable on desktop with F11. Pure-Lua layout math (headless-testable).
local Pix = require("src.ui.pixfont")
local SI = require("src.input.skill_input")

local Touch = {
  enabled = false,
  stick = { id = nil, ox = 0, oy = 0, x = 0, y = 0, mx = 0, my = 0 },
  held = {},      -- buttonId -> touchId
  origin = {},    -- buttonId -> { x, y } for directional flick detection
  flick = {},     -- buttonId -> "up" | "down" | "left" | "right"
  pressed = {},   -- one-frame press events
  released = {},  -- one-frame release events
  mobile = false,
  activeLayout = {},
  gestureToast = nil, -- { label, col, t } brief contextual visual feedback for shoot gestures
  highlightBtn = nil, -- optional button id highlighted during Tutorial lessons!
  -- Player touch settings (Touch Controls screen; persisted in touch_settings.lua; neutral by default)
  dev = {},
}

local SETTINGS_FILE, OLD_FILE = "touch_settings.lua", "dev_touch_layout.lua"
local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

local DEFAULTS = {
  stickScale = 1.0, stickOffsetX = 0, stickOffsetY = 0,
  btnScale = 1.0, btnSpacing = 1.0, btnOffsetX = 0, btnOffsetY = 0,
  opacity = 1.0, globalScale = 1.0,
  deadZone = 0.14,    -- stick travel (0..1) ignored before the player moves
  sensitivity = 1.0,  -- >1 reaches full speed with less thumb travel
  vibrate = true,     -- short buzz on action-button press (phones only)
}
-- Layout presets: only size/spacing/position; feel settings (dead zone, sensitivity, vibrate) are kept.
Touch.PRESETS = {
  { name = "CLASSIC", v = { stickScale = 1.0, btnScale = 1.0, btnSpacing = 1.0, globalScale = 1.0 } },
  { name = "COMPACT", v = { stickScale = 0.9, btnScale = 0.85, btnSpacing = 0.9, globalScale = 1.0 } },
  { name = "LARGE",   v = { stickScale = 1.2, btnScale = 1.2, btnSpacing = 1.1, globalScale = 1.1 } },
}

function Touch.resetDevLayout()
  Touch.dev = {}
  for k, v in pairs(DEFAULTS) do Touch.dev[k] = v end
end
Touch.resetDevLayout()

function Touch.applyPreset(i)
  local p = Touch.PRESETS[i]
  if not p then return end
  for k, v in pairs(p.v) do Touch.dev[k] = v end
  Touch.dev.stickOffsetX, Touch.dev.stickOffsetY, Touch.dev.btnOffsetX, Touch.dev.btnOffsetY = 0, 0, 0, 0
end

function Touch.saveDevLayout()
  if not (love and love.filesystem and love.filesystem.write) then return false end
  local parts = {}
  for k in pairs(DEFAULTS) do
    local v = Touch.dev[k]
    parts[#parts + 1] = ("%s=%s"):format(k, type(v) == "number" and ("%.3f"):format(v) or tostring(v))
  end
  table.sort(parts)
  return pcall(love.filesystem.write, SETTINGS_FILE, "return { " .. table.concat(parts, ", ") .. " }\n")
end

function Touch.loadDevLayout()
  if not (love and love.filesystem and love.filesystem.getInfo) then return false end
  local file = love.filesystem.getInfo(SETTINGS_FILE) and SETTINGS_FILE or (love.filesystem.getInfo(OLD_FILE) and OLD_FILE)
  if not file then return false end
  local ok, chunk = pcall(love.filesystem.load, file)
  if ok and chunk then
    local ok2, tbl = pcall(setfenv and setfenv(chunk, {}) or chunk)
    if ok2 and type(tbl) == "table" then
      for k, v in pairs(DEFAULTS) do
        if type(tbl[k]) == type(v) then Touch.dev[k] = tbl[k] end
      end
      return true
    end
  end
  return false
end

function Touch.init()
  local osName = love and love.system and love.system.getOS and love.system.getOS() or ""
  Touch.mobile = (osName == "Android" or osName == "iOS")
  Touch.enabled = Touch.mobile
  Touch.loadDevLayout()
end

function Touch.now() return (love and love.timer and love.timer.getTime()) or os.clock() end

function Touch.reset()
  Touch.skillTap = false
  Touch.stick.id = nil
  Touch.stick.mx, Touch.stick.my = 0, 0
  Touch.held = {}
  Touch.origin = {}
  Touch.flick = {}
  Touch.pressed = {}
  Touch.released = {}
  Touch.activeLayout = {}
end

-- eFootball-style responsive 4-button ergonomic arc for any mobile aspect ratio (16:9, 19.5:9, 21:9, 4:3)
function Touch.layout(sw, sh, safe)
  if not sw or not sh then
    sw, sh = love.graphics.getDimensions()
  end
  local sx, sy, ssw, ssh = 0, 0, sw, sh
  if safe then
    sx, sy, ssw, ssh = safe.x or 0, safe.y or 0, safe.w or sw, safe.h or sh
  elseif love and love.window and love.window.getSafeArea then
    sx, sy, ssw, ssh = love.window.getSafeArea()
    if not ssw or ssw <= 0 then sx, sy, ssw, ssh = 0, 0, sw, sh end
  end

  local d = Touch.dev or {}
  local gScale = clamp(d.globalScale or 1.0, 0.75, 1.30)
  local bScale = clamp(d.btnScale or 1.0, 0.70, 1.35) * gScale
  local sScale = clamp(d.stickScale or 1.0, 0.70, 1.35) * gScale
  local bSpace = clamp(d.btnSpacing or 1.0, 0.80, 1.35)

  local u = math.min(ssw, ssh)
  local pad = math.max(12, math.floor(u * 0.032))
  -- Large, comfortable eFootball-style circular pads (bottom-right Dash & Press is 1.15x larger!)
  local r = clamp(math.floor(u * 0.088 * bScale), 26, 92)
  local rBig = clamp(math.floor(r * 1.14), 30, 104)
  local rAux = clamp(math.floor(r * 0.62), 18, 52)
  local stickR = clamp(math.floor(u * 0.130 * sScale), 40, 148)

  local colStep = math.floor((r + rBig) * 1.14 * bSpace)
  local rowStep = math.floor((r + rBig) * 1.10 * bSpace)

  -- Left-side floating virtual joystick base
  local stickBase = {
    x = clamp(math.floor(sx + pad + stickR + ssw * 0.025 + (d.stickOffsetX or 0)), sx + stickR + 4, sx + math.floor(ssw * 0.44) - stickR),
    y = clamp(math.floor(sy + ssh - pad - stickR - ssh * 0.03 + (d.stickOffsetY or 0)), sy + math.floor(ssh * 0.28) + stickR, sy + ssh - stickR - 4),
    r = stickR,
    zoneMaxX = sx + math.floor(ssw * 0.44),
    zoneMinY = sy + math.floor(ssh * 0.28),
    safeX = sx, safeY = sy, safeW = ssw, safeH = ssh, pad = pad,
  }

  -- Right-side eFootball 4-button staggered arc:
  -- Bottom-Right (BIG): DASH / DASH & PRESS
  -- Bottom-Left:        PASS / SWITCH
  -- Top-Left:           THROUGH / MATCH-UP
  -- Top-Right:          SHOOT / TACKLE
  local rx = sx + ssw - pad - rBig - 2 + (d.btnOffsetX or 0)
  local ry = sy + ssh - pad - rBig - 2 + (d.btnOffsetY or 0)
  local em = { 0.06, 0.46, 0.22 }
  local specY = ry - rowStep - math.floor(r * 0.18) - r - rAux - math.floor(pad * 0.6)
  local specStep = math.floor(rAux * 2.5)

  local btns = {
    { id = "pass",    x = rx - colStep,                   y = ry + math.floor(r * 0.10), r = r,    on = "PASS",    off = "SWITCH",   col = em, arrows = true },
    { id = "sprint",  x = rx,                             y = ry,                        r = rBig, on = "DASH",    off = "DASH&\nPRESS", col = em, arrows = true },
    { id = "shoot",   x = rx + math.floor(r * 0.08),      y = ry - rowStep - math.floor(r * 0.18), r = r, on = "SHOOT", off = "TACKLE", col = em, arrows = true },
    { id = "through", x = rx - colStep + math.floor(r * 0.16), y = ry - rowStep + math.floor(r * 0.04), r = r, on = "THROUGH", off = "GK RUSH", col = em, arrows = true, offArrows = false },
    { id = "ability", x = rx - colStep - math.floor(r * 1.48), y = ry - math.floor(rowStep * 0.72), r = rAux, on = "POWER", off = "POWER", col = { 0.48, 0.24, 0.78 }, arrows = false },
    -- specialist powers: their own row ABOVE the action pads (ATK nearest SHOOT), never inside the cluster
    { id = "spec_attack",   spec = "attack",   x = rx + math.floor(r * 0.08), y = specY, r = rAux, on = "ATK", off = "ATK", col = { 0.86, 0.38, 0.16 }, arrows = false },
    { id = "spec_midfield", spec = "midfield", x = rx + math.floor(r * 0.08) - specStep, y = specY, r = rAux, on = "MID", off = "MID", col = { 0.20, 0.62, 0.86 }, arrows = false },
    { id = "spec_defence",  spec = "defence",  x = rx + math.floor(r * 0.08) - specStep * 2, y = specY, r = rAux, on = "DEF", off = "DEF", col = { 0.22, 0.70, 0.42 }, arrows = false },
    { id = "pause",   x = math.floor(sx + ssw * 0.5),     y = math.floor(sy + math.max(22, pad + 12)), r = 18, on = "||", off = "||", col = { 0.14, 0.20, 0.30 }, arrows = false },
  }

  -- Clamp every button strictly inside the safe area
  for _, b in ipairs(btns) do
    b.x = clamp(math.floor(b.x), sx + b.r + 4, sx + ssw - b.r - 4)
    b.y = clamp(math.floor(b.y), sy + b.r + 4, sy + ssh - b.r - 4)
  end

  return stickBase, btns
end

-- POWER (legacy single ability) vs the three specialist buttons: never both on screen.
local function hiddenBtn(b)
  if b.spec then return not Touch.specMode end
  return b.id == "ability" and (Touch.hidePower or Touch.specMode)
end

function Touch.touchpressed(id, x, y, sw, sh, safe)
  if not Touch.enabled then return false end
  if Touch.stick.id == id then return true end
  for _, heldId in pairs(Touch.held) do if heldId == id then return true end end
  local stickBase, btns = Touch.layout(sw, sh, safe)
  local hitBtn, bestD2 = nil, nil
  for _, b in ipairs(btns) do
    if hiddenBtn(b) then goto nextBtn end
    local dx, dy = x - b.x, y - b.y
    local d2 = dx * dx + dy * dy
    local lim = (b.r * 1.15) ^ 2
    if d2 <= lim and (not bestD2 or d2 < bestD2) then
      bestD2, hitBtn = d2, b
    end
    ::nextBtn::
  end
  if hitBtn then
    if Touch.held[hitBtn.id] then return true end
    Touch.held[hitBtn.id] = id
    Touch.origin[hitBtn.id] = { x = x, y = y }
    Touch.flick[hitBtn.id] = nil
    Touch.activeLayout[id] = { stick = stickBase, buttons = btns }
    Touch.pressed[hitBtn.id] = true
    -- Double-tap SPRINT = skill move (direction from the joystick); a single tap is still sprint
    if hitBtn.id == "sprint" and SI.tap("touch", Touch.now()) then Touch.skillTap = true end
    if Touch.dev.vibrate and hitBtn.id ~= "pause" and love and love.system and love.system.vibrate then
      pcall(love.system.vibrate, 0.012)
    end
    return true
  end

  -- Lower-left safe zone = floating virtual thumbstick
  if x <= stickBase.zoneMaxX and y >= stickBase.zoneMinY and not Touch.stick.id then
    local padR = stickBase.r + 4
    local ox = clamp(x, stickBase.safeX + padR, stickBase.zoneMaxX - 8)
    local oy = clamp(y, stickBase.zoneMinY, stickBase.safeY + stickBase.safeH - padR)
    Touch.stick.id = id
    Touch.stick.ox, Touch.stick.oy = ox, oy
    Touch.stick.x, Touch.stick.y = ox, oy
    Touch.stick.mx, Touch.stick.my = 0, 0
    Touch.activeLayout[id] = { stick = stickBase, buttons = btns }
    return true
  end
  return false
end

function Touch.touchmoved(id, x, y, sw, sh, safe)
  if not Touch.enabled then return end
  local cached = Touch.activeLayout[id]
  local stickBase, btns = cached and cached.stick, cached and cached.buttons
  if not stickBase then stickBase, btns = Touch.layout(sw, sh, safe) end
  if Touch.stick.id == id then
    local dx, dy = x - Touch.stick.ox, y - Touch.stick.oy
    local d = math.sqrt(dx * dx + dy * dy)
    local maxR = stickBase.r * 0.88
    if d > maxR then dx, dy = dx / d * maxR, dy / d * maxR; d = maxR end
    Touch.stick.x, Touch.stick.y = Touch.stick.ox + dx, Touch.stick.oy + dy
    local mag = d / maxR
    local dz = clamp(Touch.dev.deadZone or 0.14, 0, 0.6)
    if mag <= dz then
      Touch.stick.mx, Touch.stick.my = 0, 0
    else
      local adj = math.min(1, (mag - dz) / (1 - dz) * clamp(Touch.dev.sensitivity or 1, 0.5, 2))
      local ux, uy = dx / d, dy / d
      Touch.stick.mx, Touch.stick.my = ux * adj, uy * adj
    end
    return
  end

  -- Track directional flicks on held eFootball action pads (swipe >= 0.45 * r)
  for _, b in ipairs(btns) do
    if Touch.held[b.id] == id then
      local orig = Touch.origin[b.id]
      if orig then
        local fx, fy = x - orig.x, y - orig.y
        local fDist = math.sqrt(fx * fx + fy * fy)
        -- Swipe = total travel from the press point. Diagonals (no axis 1.3x stronger) keep the last
        -- clear direction; sliding back to the press point cancels it (= a tap).
        local ax, ay = math.abs(fx), math.abs(fy)
        if fDist >= b.r * 0.45 then
          if ay >= ax * 1.3 then Touch.flick[b.id] = (fy < 0) and "up" or "down"
          elseif ax >= ay * 1.3 then Touch.flick[b.id] = (fx < 0) and "left" or "right" end
        elseif fDist < b.r * 0.25 then
          Touch.flick[b.id] = nil
        end
      end
      -- Release cleanly if finger drifts very far away
      local dx, dy = x - b.x, y - b.y
      if dx * dx + dy * dy > (b.r * 2.6) ^ 2 then
        Touch.held[b.id] = nil
        Touch.released[b.id] = true
      end
      return
    end
  end
end

function Touch.touchreleased(id)
  Touch.activeLayout[id] = nil
  if Touch.stick.id == id then
    Touch.stick.id = nil
    Touch.stick.mx, Touch.stick.my = 0, 0
  end
  for name, tid in pairs(Touch.held) do
    if tid == id then
      Touch.held[name] = nil
      Touch.released[name] = true
    end
  end
end

function Touch.consumeInput(input, match)
  if not Touch.enabled then return input, false end
  if math.abs(Touch.stick.mx) > 0.01 or math.abs(Touch.stick.my) > 0.01 then
    input.mx, input.my = Touch.stick.mx, Touch.stick.my
  end

  local onBall = (match and match.ball and match.ball.owner and match.ball.owner.team == 1)
    or (match and match.ball and not match.ball.owner and match.ball.passTarget and match.ball.passTarget.team == 1)
    or (match and match.phase == "setpiece" and match.setpiece and match.setpiece.team == 1)
    or false

  -- 1. Bottom-Right BIG: DASH (on-ball) / DASH & PRESS (off-ball!)
  if Touch.held.sprint then
    input.sprint = true
    if not onBall then input.pressDown = true end
  end

  -- 2. Bottom-Left: PASS (on-ball; flick UP = Lob Pass) / SWITCH (off-ball)
  if onBall or not match then
    if Touch.held.pass or Touch.pressed.pass then input.passDown = true end
    if Touch.pressed.pass then input.passPressed = true end
    if Touch.released.pass then
      if Touch.flick.pass == "up" then input.lob = true
      else input.passUp = true end
      Touch.flick.pass, Touch.origin.pass = nil, nil
    end
  else
    if Touch.pressed.pass then input.switch = true end
    if Touch.released.pass then Touch.flick.pass, Touch.origin.pass = nil, nil end
  end

  -- 3. Top-Left: THROUGH (on-ball; flick UP = Lob/Cross) / GK RUSH (off-ball: simple button tap/hold, NO swipes!)
  if onBall or not match then
    if Touch.held.through then input.throughDown = true end
    if Touch.released.through then
      if Touch.flick.through == "up" then input.lob = true
      else input.throughUp = true end
      Touch.flick.through, Touch.origin.through = nil, nil
    end
  else
    if Touch.held.through or Touch.pressed.through then
      input.gkRush = true
    end
    if Touch.released.through then Touch.flick.through, Touch.origin.through = nil, nil end
  end

  -- 4. Top-Right: SHOOT (on-ball 5-way contextual gestures: Tap=Normal, Up=Chip, Left/Right=Low Driven, Down=Curved!)
  --    / TACKLE (off-ball; flick DOWN/LEFT = Slide!)
  local isSetPieceOrSO = match and (match.phase == "shootout" or match.phase == "setpiece")
  if onBall or isSetPieceOrSO then
    if Touch.held.shoot or Touch.pressed.shoot then input.shootDown = true end
    if isSetPieceOrSO and Touch.pressed.shoot then
      input.shootPressed = true
    end
    if Touch.released.shoot then
      local fl = Touch.flick.shoot
      if isSetPieceOrSO and not fl then
        input.shootUp = true
      elseif fl == "up" then
        input.shootMode = "chip"
        input.shootUp = true
        Touch.gestureToast = { label = "CHIP SHOT", col = { 0.35, 0.92, 1.0 }, t = 0.65 }
      elseif fl == "left" or fl == "right" then
        input.shootMode = "low"
        input.shootUp = true
        Touch.gestureToast = { label = "LOW DRIVEN", col = { 1.0, 0.56, 0.18 }, t = 0.65 }
      elseif fl == "down" then
        input.shootMode = "curve"
        input.shootUp = true
        Touch.gestureToast = { label = "CURVED SHOT", col = { 0.84, 0.45, 1.0 }, t = 0.65 }
      else
        input.shootMode = "normal"
        input.shootUp = true
        Touch.gestureToast = { label = "SHOT", col = { 1, 1, 1 }, t = 0.45 }
      end
      Touch.flick.shoot, Touch.origin.shoot = nil, nil
    end
  else
    if Touch.pressed.shoot then input.tacklePressed = true; input.shootPressed = true end
    if Touch.released.shoot then
      if Touch.flick.shoot == "down" or Touch.flick.shoot == "left" then input.lob = true end -- slide tackle!
      Touch.flick.shoot, Touch.origin.shoot = nil, nil
    end
  end

  -- 5. Ability button (Power Shot / Spinner Shot / Freezer)
  if Touch.pressed.ability and match and match:canUseAbility() then
    local ab = match.selectedAbility
    local unlocked = (ab ~= "power_kick" and ab ~= "power_shot") or match.powerKickPasses >= 5
    local needsPoss = (ab == "power_kick" or ab == "power_shot" or ab == "spinner_shot")
    local possession = (not needsPoss)
      or (match.ball.owner and match.ball.owner.team == 1 and match.ball.owner.role ~= "GK")
    input.ability = unlocked and possession
  end

  for _, role in ipairs({ "attack", "midfield", "defence" }) do
    if Touch.pressed["spec_" .. role] and match and match.powers then input.specialist = role end
  end

  if Touch.skillTap then
    Touch.skillTap = false
    local dx, dy = SI.direction(Touch.stick.mx, Touch.stick.my)
    input.skillDir, input.skillDevice = { dx, dy }, "touch"
    Touch.gestureToast = { label = "SKILL MOVE", col = { 1, 0.85, 0.3 }, t = 0.5 }
  end

  local wantPause = Touch.pressed.pause or false
  Touch.pressed, Touch.released = {}, {}
  return input, wantPause
end

local function chargeColor(kind, pct)
  if kind == "pass" or kind == "through" then
    if pct < 0.55 then return 0.22, 0.94, 0.52, 0.96
    elseif pct < 0.85 then return 0.16, 0.88, 0.96, 0.96
    else return 0.98, 0.94, 0.30, 0.98 end
  else
    if pct < 0.45 then return 0.98, 0.88, 0.20, 0.96
    elseif pct < 0.80 then return 0.98, 0.50, 0.14, 0.96
    else return 0.96, 0.18, 0.22, 0.98 end
  end
end

function Touch.diagnostics(sw, sh, safe)
  if not sw or not sh then sw, sh = love.graphics.getDimensions() end
  local stick, btns = Touch.layout(sw, sh, safe)
  local active = {}
  local count = Touch.stick.id and 1 or 0
  if Touch.stick.id then active[#active + 1] = ("STICK(%.2f,%.2f)"):format(Touch.stick.mx, Touch.stick.my) end
  for name in pairs(Touch.held) do
    count = count + 1
    local fk = Touch.flick[name]
    active[#active + 1] = fk and (name:upper() .. ":" .. fk:upper()) or name:upper()
  end
  table.sort(active)
  return {
    sw = sw, sh = sh,
    aspect = sw / math.max(1, sh),
    safe = { x = stick.safeX, y = stick.safeY, w = stick.safeW, h = stick.safeH },
    stick = stick,
    btns = btns,
    touchCount = count,
    activeActions = active,
  }
end

-- Draw tiny crisp directional flick triangles (▲ ▼ ◄ ►) inside eFootball-style circular pads
local function drawDirChevrons(x, y, r, activeDir, op)
  local d = r - 7
  local sz = 3
  local dirs = {
    up    = { x, y - d, x - sz, y - d + sz, x + sz, y - d + sz },
    down  = { x, y + d, x - sz, y + d - sz, x + sz, y + d - sz },
    left  = { x - d, y, x - d + sz, y - sz, x - d + sz, y + sz },
    right = { x + d, y, x + d - sz, y - sz, x + d - sz, y + sz },
  }
  for k, pts in pairs(dirs) do
    if activeDir == k then
      love.graphics.setColor(1, 0.94, 0.28, 0.95 * op)
    else
      love.graphics.setColor(1, 1, 1, 0.65 * op)
    end
    love.graphics.polygon("fill", pts)
  end
end

function Touch.draw(match)
  if not Touch.enabled then return end
  local stickBase, btns = Touch.layout()
  local op = clamp((Touch.dev and Touch.dev.opacity) or 1.0, 0.30, 1.0)
  local ctrl = match and match.ctrl
  local onBall = (match and match.ball and match.ball.owner and match.ball.owner.team == 1)
    or (match and match.ball and not match.ball.owner and match.ball.passTarget and match.ball.passTarget.team == 1)
    or (match and match.phase == "setpiece" and match.setpiece and match.setpiece.team == 1)
    or false
  local gkHold = ctrl and ctrl.role == "GK" and ctrl.keeperHands and onBall
  local spKind = (match and match.phase == "setpiece" and match.setpiece and match.setpiece.kind) or nil
  local isShootout = (match and match.phase == "shootout")
  local isAerial = (match and match.ball and not match.ball.owner and (match.ball.z or 0) >= 12)
  local passPct = (ctrl and ctrl.passCharge) or 0
  local shotPct = (ctrl and ctrl.charge) or 0
  local throughPct = (ctrl and ctrl.throughCharge) or 0
  love.graphics.setLineStyle("rough")

  -- 1. Floating Virtual Joystick (clean eFootball translucent ring + knob)
  local bx = Touch.stick.id and Touch.stick.ox or stickBase.x
  local by = Touch.stick.id and Touch.stick.oy or stickBase.y
  love.graphics.setColor(0.05, 0.14, 0.09, (Touch.stick.id and 0.42 or 0.24) * op)
  love.graphics.circle("fill", bx, by, stickBase.r)
  love.graphics.setColor(1, 1, 1, (Touch.stick.id and 0.62 or 0.34) * op)
  love.graphics.setLineWidth(2)
  love.graphics.circle("line", bx, by, stickBase.r)
  love.graphics.setLineWidth(1)
  local kx = Touch.stick.id and Touch.stick.x or bx
  local ky = Touch.stick.id and Touch.stick.y or by
  love.graphics.setColor(1, 1, 1, (Touch.stick.id and 0.85 or 0.40) * op)
  love.graphics.circle("fill", kx, ky, math.floor(stickBase.r * 0.36))

  -- 2. eFootball-style circular pads: emerald-green on-ball (Attack) vs steel-blue off-ball (Defense)!
  local defCol = { 0.10, 0.30, 0.56 }
  Touch.hidePower = match ~= nil and not match.selectedAbility -- legacy ability: World Cup before powers unlock
  Touch.specMode = match ~= nil and match.powers ~= nil and #match.powers[1] > 0
  for _, b in ipairs(btns) do
    if hiddenBtn(b) then goto skipBtn end
    local down = (Touch.held[b.id] ~= nil)
    local c = (b.arrows and not onBall) and defCol or b.col
    local ab = match and match.selectedAbility
    local needsPoss = (ab == "power_kick" or ab == "power_shot" or ab == "spinner_shot")
    local abilityDisabled = b.id == "ability" and match and match.canUseAbility and (not match:canUseAbility()
      or ((ab == "power_kick" or ab == "power_shot") and (match.powerKickPasses or 0) < 5)
      or (needsPoss and not (match.ball and match.ball.owner and match.ball.owner.team == 1 and match.ball.owner.role ~= "GK")))
    local specSlot = b.spec and match and match:powerSlot(1, b.spec)
    if b.spec then abilityDisabled = not (specSlot and specSlot.ready) end

    local showArrows = b.arrows and (onBall or b.offArrows ~= false)
    -- Soft outer halo ring (signature eFootball look!)
    if showArrows then
      love.graphics.setColor(c[1] * 0.6, c[2] * 0.7, c[3] * 0.6, (down and 0.45 or 0.22) * op)
      love.graphics.circle("fill", b.x, b.y, b.r + 5)
    end

    -- Tutorial highlight pulsing ring when a lesson focuses on this button
    if Touch.highlightBtn == b.id then
      local pulse = 0.65 + 0.35 * math.sin((love.timer and love.timer.getTime and love.timer.getTime() or 0) * 8)
      love.graphics.setColor(1.0, 0.92, 0.22, pulse)
      love.graphics.setLineWidth(3)
      love.graphics.circle("line", b.x, b.y, b.r + 8)
      love.graphics.setLineWidth(1)
    end

    if abilityDisabled then
      love.graphics.setColor(0.22, 0.26, 0.34, (down and 0.65 or 0.30) * op)
    else
      love.graphics.setColor(c[1], c[2], c[3], (down and 0.82 or 0.56) * op)
    end
    love.graphics.circle("fill", b.x, b.y, b.r)

    -- Crisp inner translucent ring & bright edge
    love.graphics.setColor(onBall and { 0.75, 0.98, 0.84, (down and 0.95 or 0.54) * op } or { 0.68, 0.88, 1.00, (down and 0.95 or 0.56) * op })
    love.graphics.setLineWidth(2)
    love.graphics.circle("line", b.x, b.y, b.r)
    if showArrows then
      love.graphics.setColor(0.02, 0.16, 0.08, 0.40 * op)
      love.graphics.setLineWidth(1)
      love.graphics.circle("line", b.x, b.y, b.r - 3)
      drawDirChevrons(b.x, b.y, b.r, Touch.flick[b.id], op)
    end

    -- Contextual visual feedback pill right above Shoot button during/after swipe gesture
    if b.id == "shoot" and onBall then
      local fl = Touch.flick.shoot
      local gLbl, gCol
      if fl == "up" then gLbl, gCol = "CHIP SHOT", { 0.35, 0.92, 1.0 }
      elseif fl == "left" or fl == "right" then gLbl, gCol = "LOW DRIVEN", { 1.0, 0.56, 0.18 }
      elseif fl == "down" then gLbl, gCol = "CURVED SHOT", { 0.84, 0.45, 1.0 }
      elseif Touch.gestureToast and Touch.gestureToast.t > 0 then
        Touch.gestureToast.t = math.max(0, Touch.gestureToast.t - (love.timer and love.timer.getDelta and love.timer.getDelta() or 0.016))
        gLbl, gCol = Touch.gestureToast.label, Touch.gestureToast.col
      end
      if gLbl and gCol then
        local pw = math.max(76, Pix.width(gLbl, 1.2) + 14)
        local px, py = math.floor(b.x - pw / 2), math.floor(b.y - b.r - 22)
        Pix.box(px, py, pw, 15, { 0.05, 0.08, 0.14, 0.92 }, { gCol[1], gCol[2], gCol[3], 1 })
        Pix.print(gLbl, px, py + 4, 1, { gCol[1], gCol[2], gCol[3], 1 }, "center", pw, true)
      end
    end

    -- Live radial power charge arc on PASS / THROUGH / SHOOT
    if b.spec and specSlot then
      if specSlot.ready then   -- READY: pulsing gold halo
        local k = 0.55 + 0.45 * math.sin((love.timer and love.timer.getTime() or 0) * 7)
        love.graphics.setColor(1, 0.84, 0.22, 0.85 * k * op)
        love.graphics.setLineWidth(3)
        love.graphics.circle("line", b.x, b.y, b.r + 5)
      elseif specSlot.progress > 0 then   -- charging: ring fills one segment per counted event
        love.graphics.setColor(b.col[1] + 0.25, b.col[2] + 0.25, b.col[3] + 0.25, 0.95 * op)
        love.graphics.setLineWidth(3)
        love.graphics.arc("line", "open", b.x, b.y, b.r + 4, -math.pi * 0.5,
          -math.pi * 0.5 + specSlot.progress / specSlot.spec.need * math.pi * 2)
      end
      love.graphics.setLineWidth(1)
    end
    local ch = (b.id == "pass" and passPct > 0 and passPct)
      or (b.id == "shoot" and shotPct > 0 and shotPct)
      or (b.id == "through" and throughPct > 0 and throughPct) or 0
    if ch > 0 then
      local cr, cg, cb, ca = chargeColor(b.id, ch)
      love.graphics.setColor(cr, cg, cb, ca)
      love.graphics.setLineWidth(4)
      love.graphics.arc("line", "open", b.x, b.y, b.r + 6, -math.pi * 0.5, -math.pi * 0.5 + ch * math.pi * 2)
    end
    love.graphics.setLineWidth(1)

    local lbl = (b.id == "ability" and abilityDisabled) and "LOCK" or (onBall and b.on or b.off)
    if gkHold then
      if b.id == "pass" then lbl = "PASS"
      elseif b.id == "through" then lbl = "THROW"
      elseif b.id == "shoot" then lbl = "PUNT"
      elseif b.id == "sprint" then lbl = "CLEAR" end
    elseif isShootout or spKind == "penalty" then
      if b.id == "shoot" then lbl = (isShootout and match.shootout and match.shootout.turn == 2) and "DIVE" or "SHOOT"
      elseif b.id == "pass" then lbl = "AIM" end
    elseif spKind == "freekick" or spKind == "goalkick" or spKind == "corner" then
      if b.id == "pass" then lbl = "PASS"
      elseif b.id == "through" then lbl = "LOFT"
      elseif b.id == "shoot" then lbl = "SHOOT" end
    elseif isAerial then
      if b.id == "shoot" then lbl = "VOLLEY"
      elseif b.id == "pass" then lbl = "HEADER" end
    end

    -- Multi-line clean label rendering (handles "DASH&\nPRESS" cleanly!)
    local sc = (b.id == "pause") and 2 or ((b.r >= 46 and #lbl <= 7) and 2 or 1)
    if b.id == "pause" then   -- two solid bars (the pixel font has no "|")
      local bw, bh = math.max(3, math.floor(b.r * 0.22)), math.floor(b.r * 0.9)
      love.graphics.setColor(1, 1, 1, 0.96 * op)
      love.graphics.rectangle("fill", b.x - bw - math.floor(bw * 0.6), b.y - math.floor(bh / 2), bw, bh)
      love.graphics.rectangle("fill", b.x + math.floor(bw * 0.6), b.y - math.floor(bh / 2), bw, bh)
    elseif lbl:find("\n") then
      local l1, l2 = lbl:match("([^\n]+)\n([^\n]+)")
      Pix.print(l1, b.x - b.r, math.floor(b.y - 9), 1, { 1, 1, 1, 0.96 * op }, "center", b.r * 2, true)
      Pix.print(l2, b.x - b.r, math.floor(b.y + 1), 1, { 1, 1, 1, 0.96 * op }, "center", b.r * 2, true)
    else
      local lh = 7 * sc
      Pix.print(lbl, b.x - b.r, math.floor(b.y - lh / 2), sc, { 1, 1, 1, 0.96 * op }, "center", b.r * 2, true)
    end
    ::skipBtn::
  end
  love.graphics.setColor(1, 1, 1, 1)
end

return Touch
