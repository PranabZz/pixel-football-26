-- Touch Controls screen (player settings + Dev Mode Mobile Controls Inspector).
-- Opened from Pause > Settings > TOUCH CONTROLS, F12, or 5 taps on the title logo.
-- Reuses the EXACT live game/touch.lua renderer, layout & multi-touch handlers — zero duplicate controls.
local Touch = require("src.input.mobile.touch")
local Pix   = require("src.ui.pixfont")

local Preview = {
  active = false,
  prevTouchEnabled = false,
  ctxIdx = 1,
  tuneOpen = false,
  tuneRow = 1,
  savedMsgT = 0,
  lastEvent = "NONE",
}

local CONTEXTS = {
  { id = "on_ball",  name = "ON BALL" },
  { id = "defend",   name = "DEFEND" },
  { id = "gk_hold",  name = "GK HOLD" },
  { id = "freekick", name = "FREE KICK" },
  { id = "goalkick", name = "GOAL KICK" },
  { id = "penalty",  name = "PENALTY" },
  { id = "aerial",   name = "AERIAL" },
}

local TUNE_FIELDS = {
  { key = "stickScale",   lbl = "STICK SZ",  step = 0.05, min = 0.70, max = 1.40 },
  { key = "stickOffsetX", lbl = "STICK X",   step = 8,    min = -60,  max = 80 },
  { key = "stickOffsetY", lbl = "STICK Y",   step = 8,    min = -80,  max = 60 },
  { key = "btnScale",     lbl = "BTN SZ",    step = 0.05, min = 0.70, max = 1.40 },
  { key = "btnSpacing",   lbl = "SPACING",   step = 0.05, min = 0.80, max = 1.35 },
  { key = "opacity",      lbl = "OPACITY",   step = 0.05, min = 0.30, max = 1.00 },
  { key = "globalScale",  lbl = "SCALE",     step = 0.05, min = 0.75, max = 1.30 },
  { key = "btnOffsetX",   lbl = "BTNS X",    step = 8,    min = -200, max = 40 },
  { key = "btnOffsetY",   lbl = "BTNS Y",    step = 8,    min = -160, max = 40 },
  { key = "deadZone",     lbl = "DEAD ZONE", step = 0.02, min = 0.04, max = 0.40 },
  { key = "sensitivity",  lbl = "SENSITIV",  step = 0.05, min = 0.70, max = 1.60 },
  { key = "vibrate",      lbl = "VIBRATE",   toggle = true },
  { key = "preset",       lbl = "PRESET",    preset = true },
}
Preview.presetIdx = 1
local ROW = 21

-- Lightweight mock match state fed into the REAL Touch.draw(match) so contextual labels & charge rings match live play!
local mockCtrl = { team = 1, role = "FWD", keeperHands = false, charge = 0, passCharge = 0, throughCharge = 0, hold = 1.5 }
local mockMatch = {
  ctrl = mockCtrl,
  ball = { owner = mockCtrl, z = 0 },
  phase = "play",
  setpiece = nil,
  shootout = nil,
  selectedAbility = "power_kick",
  powerKickPasses = 5,
  abilityUsed = false,
  freezeRemaining = 0,
  powerKickCinematic = 0,
  canUseAbility = function() return true end,
  minute = function() return 42 end,
}

local function syncContext()
  local c = CONTEXTS[Preview.ctxIdx].id
  mockCtrl.role = (c == "gk_hold") and "GK" or "FWD"
  mockCtrl.keeperHands = (c == "gk_hold")
  mockMatch.phase = (c == "freekick" or c == "goalkick" or c == "penalty") and "setpiece" or "play"
  mockMatch.setpiece = (mockMatch.phase == "setpiece") and { kind = c } or nil
  mockMatch.ball.owner = (c == "on_ball" or c == "gk_hold" or mockMatch.phase == "setpiece") and mockCtrl or nil
  mockMatch.ball.z = (c == "aerial") and 24 or 0
end

function Preview.enter(openTune)
  Preview.prevTouchEnabled = Touch.enabled
  Touch.enabled = true
  Touch.reset()
  Preview.active = true
  Preview.tuneOpen = openTune and true or false
  Preview.moveMode, Preview.drag = false, nil
  Preview.savedMsgT = 0
  Preview.lastEvent = "READY"
  mockCtrl.charge, mockCtrl.passCharge, mockCtrl.throughCharge = 0, 0, 0
  syncContext()
end

function Preview.exit()
  Touch.saveDevLayout() -- settings persist without needing SAVE
  Preview.active = false
  Touch.reset()
  Touch.enabled = Preview.prevTouchEnabled
end

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

function Preview.adjust(idx, dir)
  local f = TUNE_FIELDS[idx]
  if not f then return end
  if f.toggle then Touch.dev[f.key] = not Touch.dev[f.key]; return end
  if f.preset then
    Preview.presetIdx = (Preview.presetIdx - 1 + dir) % #Touch.PRESETS + 1
    Touch.applyPreset(Preview.presetIdx); return
  end
  Touch.dev[f.key] = clamp((Touch.dev[f.key] or 1) + f.step * dir, f.min, f.max)
end

-- Top toolbar hitboxes (positioned in top-center safe area away from stick & right-side action cluster)
local function toolbarRects(sw, sh)
  local sx, sy, ssw = 0, 0, sw
  if love and love.window and love.window.getSafeArea then
    local x, y, w = love.window.getSafeArea()
    if w and w > 0 then sx, sy, ssw = x, y, w end
  end
  local bw, bh, gap = 96, 28, 8
  local totalW = bw * 4 + gap * 3
  local x0 = math.floor(sx + (ssw - totalW) / 2)
  local y0 = math.floor(sy + 54)
  return {
    { id = "ctx",  x = x0,                y = y0, w = bw, h = bh, lbl = CONTEXTS[Preview.ctxIdx].name },
    { id = "tune", x = x0 + bw + gap,     y = y0, w = bw, h = bh, lbl = Preview.tuneOpen and "HIDE TUNE" or "TUNE" },
    { id = "move", x = x0 + (bw + gap)*2, y = y0, w = bw, h = bh, lbl = Preview.moveMode and "MOVING..." or "MOVE" },
    { id = "exit", x = x0 + (bw + gap)*3, y = y0, w = bw, h = bh, lbl = "DONE" },
  }
end

local function tuneRects(sw, sh)
  local w, h = 248, 24 + #TUNE_FIELDS * ROW + 34
  local x = math.floor((sw - w) / 2)
  local y = math.floor((sh - h) / 2 + 12)
  return x, y, w, h
end

function Preview.touchpressed(id, x, y)
  local sw, sh = love.graphics.getDimensions()
  -- 1. Check top developer toolbar
  for _, tb in ipairs(toolbarRects(sw, sh)) do
    if x >= tb.x and x <= tb.x + tb.w and y >= tb.y and y <= tb.y + tb.h then
      if tb.id == "ctx" then
        Preview.ctxIdx = Preview.ctxIdx % #CONTEXTS + 1
        syncContext()
      elseif tb.id == "tune" then
        Preview.tuneOpen = not Preview.tuneOpen
        if Preview.tuneOpen then Preview.moveMode = false end
      elseif tb.id == "move" then
        Preview.moveMode = not Preview.moveMode
        if Preview.moveMode then Preview.tuneOpen = false end
      elseif tb.id == "exit" then
        Preview.exit()
        return "exit"
      end
      return true
    end
  end

  -- 2. Check tuning drawer buttons if open
  if Preview.tuneOpen then
    local tx, ty, tw, th = tuneRects(sw, sh)
    if x >= tx and x <= tx + tw and y >= ty and y <= ty + th then
      for i = 1, #TUNE_FIELDS do
        local ry = ty + 24 + (i - 1) * ROW
        if y >= ry and y <= ry + ROW - 2 then
          if x >= tx + tw - 82 and x <= tx + tw - 44 then Preview.adjust(i, -1); return true end
          if x >= tx + tw - 40 and x <= tx + tw - 4  then Preview.adjust(i, 1);  return true end
        end
      end
      -- Bottom SAVE & RESET buttons
      local by = ty + th - 28
      if y >= by and y <= by + 22 then
        if x < tx + tw / 2 then
          Touch.saveDevLayout(); Preview.savedMsgT = 1.6
        else
          Touch.resetDevLayout(); Preview.savedMsgT = 1.2
        end
        return true
      end
      return true
    end
  end

  -- 3. MOVE mode: drag the left half = joystick, right half = whole button cluster
  if Preview.moveMode then
    local stick = x < sw / 2
    Preview.drag = { id = id, x = x, y = y, stick = stick,
      ox = Touch.dev[stick and "stickOffsetX" or "btnOffsetX"], oy = Touch.dev[stick and "stickOffsetY" or "btnOffsetY"] }
    return true
  end

  -- 4. Forward directly to the REAL Touch handler for live multi-touch testing!
  Touch.touchpressed(id, x, y)
  return true
end

local function fieldOf(key) for _, f in ipairs(TUNE_FIELDS) do if f.key == key then return f end end end

function Preview.touchmoved(id, x, y)
  local d = Preview.drag
  if d and d.id == id then
    local kx, ky = d.stick and "stickOffsetX" or "btnOffsetX", d.stick and "stickOffsetY" or "btnOffsetY"
    local fx, fy = fieldOf(kx), fieldOf(ky)
    Touch.dev[kx] = clamp(d.ox + x - d.x, fx.min, fx.max)
    Touch.dev[ky] = clamp(d.oy + y - d.y, fy.min, fy.max)
    return
  end
  Touch.touchmoved(id, x, y)
end

function Preview.touchreleased(id)
  if Preview.drag and Preview.drag.id == id then Preview.drag = nil; return end
  Touch.touchreleased(id)
end

function Preview.keypressed(k)
  if k == "escape" or k == "f12" then Preview.exit(); return "exit"
  elseif k == "tab" or k == "c" then Preview.ctxIdx = Preview.ctxIdx % #CONTEXTS + 1; syncContext()
  elseif k == "t" then Preview.tuneOpen = not Preview.tuneOpen
  elseif k == "r" then Touch.resetDevLayout()
  elseif k == "s" then Touch.saveDevLayout(); Preview.savedMsgT = 1.6
  elseif Preview.tuneOpen then
    if k == "up" then Preview.tuneRow = (Preview.tuneRow - 2) % #TUNE_FIELDS + 1
    elseif k == "down" then Preview.tuneRow = Preview.tuneRow % #TUNE_FIELDS + 1
    elseif k == "left" then Preview.adjust(Preview.tuneRow, -1)
    elseif k == "right" then Preview.adjust(Preview.tuneRow, 1) end
  end
end

function Preview.update(dt)
  if Preview.savedMsgT > 0 then Preview.savedMsgT = math.max(0, Preview.savedMsgT - dt) end
  -- Simulate live charge bars when holding PASS / SHOOT / THROUGH in preview!
  if Touch.held.pass then mockCtrl.passCharge = math.min(1, mockCtrl.passCharge + dt / 0.60)
  else mockCtrl.passCharge = 0 end
  if Touch.held.shoot then mockCtrl.charge = math.min(1, mockCtrl.charge + dt / 0.65)
  else mockCtrl.charge = 0 end
  if Touch.held.through then mockCtrl.throughCharge = math.min(1, mockCtrl.throughCharge + dt / 0.72)
  else mockCtrl.throughCharge = 0 end

  local diag = Touch.diagnostics()
  if #diag.activeActions > 0 then
    Preview.lastEvent = table.concat(diag.activeActions, " + ")
  end
end

function Preview.draw()
  local sw, sh = love.graphics.getDimensions()
  local diag = Touch.diagnostics(sw, sh)

  -- 1. Clean pixel pitch backdrop
  love.graphics.clear(0.11, 0.38, 0.17)
  for i = 0, 11, 2 do
    love.graphics.setColor(0.14, 0.44, 0.20, 1)
    love.graphics.rectangle("fill", math.floor(i * sw / 12), 0, math.floor(sw / 12), sh)
  end
  love.graphics.setColor(1, 1, 1, 0.35)
  love.graphics.setLineWidth(2)
  love.graphics.line(sw / 2, 0, sw / 2, sh)
  love.graphics.circle("line", sw / 2, sh / 2, math.floor(math.min(sw, sh) * 0.18))

  -- 2. Safe-area boundary guide rectangle (cyan dashed border)
  local sf = diag.safe
  love.graphics.setColor(0.20, 0.92, 1, 0.55)
  love.graphics.setLineWidth(2)
  love.graphics.rectangle("line", sf.x + 1, sf.y + 1, sf.w - 2, sf.h - 2)
  love.graphics.setLineWidth(1)

  -- 3. ACTUAL LIVE MOBILE CONTROLS (reuses Touch.draw directly!)
  Touch.draw(mockMatch)

  -- 4. Top-left Developer Diagnostic Overlay
  local dx, dy = sf.x + 10, sf.y + 10
  local dw, dh = 300, 92
  Pix.box(dx, dy, dw, dh, { 0.05, 0.08, 0.14, 0.88 }, { 0.20, 0.92, 1, 0.9 })
  Pix.print("TOUCH CONTROLS - TRY THEM HERE", dx + 6, dy + 6, 1, { 1, 0.94, 0.30, 1 })
  Pix.print(("RES:%dx%d  AR:%.2f  TOUCH:%d"):format(diag.sw, diag.sh, diag.aspect, diag.touchCount), dx + 6, dy + 20, 1, { 0.85, 0.95, 1, 1 })
  Pix.print(("SAFE:%d,%d %dx%d"):format(sf.x, sf.y, sf.w, sf.h), dx + 6, dy + 34, 1, { 0.45, 0.92, 1, 1 })
  local st = Touch.stick
  Pix.print(("STICK R=%d  IN %.2f,%.2f  DZ %.2f  FLICK %s"):format(diag.stick.r, st.mx, st.my, Touch.dev.deadZone or 0,
    (Touch.flick.shoot or Touch.flick.pass or Touch.flick.through or "-"):upper()), dx + 6, dy + 48, 1, { 0.78, 0.96, 0.78, 1 })
  local actStr = (#diag.activeActions > 0) and table.concat(diag.activeActions, "+") or "IDLE"
  Pix.print(("ACT:%s"):format(actStr:sub(1, 36)), dx + 6, dy + 62, 1, { 1, 0.88, 0.35, 1 })
  Pix.print(("CTX:%s  LAST:%s"):format(CONTEXTS[Preview.ctxIdx].name, Preview.lastEvent:sub(1, 18)), dx + 6, dy + 76, 1, { 0.75, 0.84, 0.96, 1 })

  -- 5. Top-center Developer Toolbar (Context / Tune / Exit)
  for _, tb in ipairs(toolbarRects(sw, sh)) do
    local col = (tb.id == "exit") and { 0.65, 0.14, 0.20, 0.92 } or { 0.08, 0.16, 0.28, 0.92 }
    Pix.box(tb.x, tb.y, tb.w, tb.h, col, { 0.30, 0.82, 0.98, 1 })
    Pix.print(tb.lbl, tb.x, tb.y + 10, 1, { 1, 1, 1, 1 }, "center", tb.w, true)
  end

  -- 6. Optional Layout Tuning Drawer
  if Preview.tuneOpen then
    local tx, ty, tw, th = tuneRects(sw, sh)
    Pix.box(tx, ty, tw, th, { 0.05, 0.08, 0.15, 0.94 }, { 1, 0.92, 0.25, 1 })
    Pix.print("TOUCH CONTROL SETTINGS", tx, ty + 6, 1, { 1, 0.94, 0.30, 1 }, "center", tw, true)
    for i, f in ipairs(TUNE_FIELDS) do
      local ry = ty + 24 + (i - 1) * ROW
      local v = Touch.dev[f.key]
      local valStr = f.toggle and (v and "ON" or "OFF") or f.preset and Touch.PRESETS[Preview.presetIdx].name
        or (f.step >= 1) and ("%d"):format(v or 0) or ("%.2f"):format(v or 1)
      Pix.print(f.lbl, tx + 8, ry + 6, 1, (i == Preview.tuneRow) and { 0.35, 0.92, 1, 1 } or { 0.92, 0.96, 1, 1 })
      Pix.print(valStr, tx + 86, ry + 6, 1, { 1, 0.94, 0.30, 1 }, "right", 70)
      Pix.box(tx + tw - 82, ry, 36, 20, { 0.14, 0.22, 0.36, 1 }, { 0.40, 0.62, 0.88, 1 })
      Pix.print("-", tx + tw - 82, ry + 6, 1, { 1, 1, 1, 1 }, "center", 36)
      Pix.box(tx + tw - 40, ry, 36, 20, { 0.14, 0.22, 0.36, 1 }, { 0.40, 0.62, 0.88, 1 })
      Pix.print("+", tx + tw - 40, ry + 6, 1, { 1, 1, 1, 1 }, "center", 36)
    end
    local by = ty + th - 28
    Pix.box(tx + 8, by, tw/2 - 12, 22, { 0.14, 0.48, 0.26, 1 }, { 0.30, 0.96, 0.56, 1 })
    Pix.print(Preview.savedMsgT > 0 and "SAVED!" or "SAVE", tx + 8, by + 7, 1, { 1, 1, 1, 1 }, "center", tw/2 - 12, true)
    Pix.box(tx + tw/2 + 4, by, tw/2 - 12, 22, { 0.52, 0.18, 0.20, 1 }, { 0.96, 0.42, 0.42, 1 })
    Pix.print("RESET", tx + tw/2 + 4, by + 7, 1, { 1, 1, 1, 1 }, "center", tw/2 - 12, true)
  end
  love.graphics.setColor(1, 1, 1, 1)
end

return Preview
