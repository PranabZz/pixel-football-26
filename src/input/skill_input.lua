-- skill_input.lua — detects the skill-move COMMAND on every device; never decides the move.
-- Keyboard: double-tap Shift (+ arrows). Touch: double-tap SPRINT (+ joystick). Gamepad: flick the
-- right stick (R3 = knock-on). Each device ends with input.skillDir = { x, y } (+ skillDevice); the
-- match turns that direction into one of the six moves (skill_moves.lua), the same for all devices.
-- Pure Lua: the clock is passed in; settings file access is guarded.
local SI = {}

local DEFAULTS = {
  doubleTap = 0.30,    -- max seconds between the two taps
  dirThreshold = 0.35, -- direction strength below this = neutral (knock-on)
  padDeadZone = 0.22,  -- gamepad sticks: ignore smaller deflection
  flickOn = 0.80,      -- right stick must pass this ...
  flickTime = 0.14,    -- ... within this many seconds of leaving the centre (a flick, not a slow push)
  flickRearm = 0.35,   -- and come back inside this before the next flick counts
}
SI.settings = {}
for k, v in pairs(DEFAULTS) do SI.settings[k] = v end
SI.RANGES = {
  doubleTap = { 0.18, 0.50, 0.02 }, dirThreshold = { 0.15, 0.70, 0.05 },
  padDeadZone = { 0.08, 0.45, 0.02 }, flickOn = { 0.55, 0.95, 0.05 },
}
SI.FILE = "skill_input.lua"
-- Last detections, shown by the Dev Mode input visualiser.
SI.last = { device = "-", rawX = 0, rawY = 0, double = false, gap = 0, stickMag = 0 }

local taps = {}

-- One tap of the device's skill button. True on a valid double tap (resets so a triple tap is not two).
-- Callers drop OS key-repeat before calling; gaps under 30 ms are treated as contact bounce.
function SI.tap(device, now)
  local last = taps[device] or -10
  local gap = now - last
  local ok = gap <= SI.settings.doubleTap and gap > 0.03
  taps[device] = ok and -10 or now
  SI.last.device, SI.last.double, SI.last.gap = device, ok, gap
  return ok
end

-- Movement vector -> skill direction (normalised) or 0,0 when too weak (= neutral).
function SI.direction(x, y)
  local m = math.sqrt(x * x + y * y)
  SI.last.rawX, SI.last.rawY = x, y
  if m < SI.settings.dirThreshold then return 0, 0 end
  return x / m, y / m
end

-- Radial dead zone for analog sticks, rescaled so movement starts smoothly at the edge.
function SI.deadZone(x, y)
  local m = math.sqrt(x * x + y * y)
  local dz = SI.settings.padDeadZone
  if m <= dz then return 0, 0 end
  local k = math.min(1, (m - dz) / (1 - dz)) / m
  return x * k, y * k
end

-- Right-stick flick detector. st = {} kept by the caller. Returns dx, dy once per deliberate flick.
function SI.flick(st, x, y, now)
  local m = math.sqrt(x * x + y * y)
  SI.last.stickMag = m
  local s = SI.settings
  if m < s.flickRearm then st.armed, st.leftAt = true, nil; return nil end
  if st.armed == nil then st.armed = true end
  st.leftAt = st.leftAt or now
  if st.armed and m >= s.flickOn then
    st.armed = false
    if now - st.leftAt <= s.flickTime then
      SI.last.device, SI.last.rawX, SI.last.rawY = "controller", x, y
      return x / m, y / m
    end
  end
  return nil
end

function SI.adjust(key, dir)
  local r = SI.RANGES[key]
  if not r then return end
  SI.settings[key] = math.max(r[1], math.min(r[2], SI.settings[key] + r[3] * dir))
end

function SI.save()
  if not (love and love.filesystem and love.filesystem.write) then return false end
  local parts = {}
  for k in pairs(DEFAULTS) do parts[#parts + 1] = ("%s=%.3f"):format(k, SI.settings[k]) end
  table.sort(parts)
  return pcall(love.filesystem.write, SI.FILE, "return { " .. table.concat(parts, ", ") .. " }\n")
end

function SI.load()
  if not (love and love.filesystem and love.filesystem.getInfo and love.filesystem.getInfo(SI.FILE)) then return false end
  local ok, chunk = pcall(love.filesystem.load, SI.FILE)
  if not (ok and chunk) then return false end
  local ok2, t = pcall(setfenv and setfenv(chunk, {}) or chunk)
  if not (ok2 and type(t) == "table") then return false end
  for k in pairs(DEFAULTS) do if type(t[k]) == "number" then SI.settings[k] = t[k] end end
  return true
end

return SI
