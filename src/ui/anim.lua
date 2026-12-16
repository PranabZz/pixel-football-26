-- anim.lua — Reusable UI animation engine & living stadium atmosphere.
-- Smooth, short, non-blocking animations: screen transitions, staggered card entrances,
-- spring/damped hover & selection states, animated XP/stat bars, sliding tabs, and
-- zero-allocation stadium floodlight / bokeh atmosphere. Headless-testable.
local Anim = {}

local lg = love and love.graphics

-- State pools (keyed by string id; reused across frames to avoid allocations)
local values = {}
local screenState = { name = nil, t = 1, dur = 0.24, elapsed = 10 }
local clock = 0
local lastDt = 1 / 60

---------------------------------------------------------------- easing
function Anim.clamp(v, a, b)
  if v < a then return a elseif v > b then return b end
  return v
end

function Anim.outCubic(t)
  t = Anim.clamp(t, 0, 1)
  local u = 1 - t
  return 1 - u * u * u
end

function Anim.outExpo(t)
  t = Anim.clamp(t, 0, 1)
  return (t >= 1) and 1 or (1 - math.pow(2, -10 * t))
end

function Anim.outBack(t)
  t = Anim.clamp(t, 0, 1)
  local c1 = 1.4
  local c3 = c1 + 1
  local u = t - 1
  return 1 + c3 * u * u * u + c1 * u * u
end

function Anim.inOutCubic(t)
  t = Anim.clamp(t, 0, 1)
  return (t < 0.5) and (4 * t * t * t) or (1 - math.pow(-2 * t + 2, 3) / 2)
end

---------------------------------------------------------------- frame update
function Anim.update(dt)
  dt = Anim.clamp(dt or (1 / 60), 0, 0.08)
  lastDt = dt
  clock = clock + dt
  screenState.elapsed = (screenState.elapsed or 0) + dt
  if screenState.t < 1 then
    screenState.t = math.min(1, screenState.t + dt / math.max(0.05, screenState.dur))
  end
end

function Anim.time() return clock end
function Anim.dt() return lastDt end

---------------------------------------------------------------- screen transitions
function Anim.enterScreen(name, dur)
  if screenState.name == name then return end
  screenState.name = name
  screenState.t = 0
  screenState.dur = dur or 0.24
  screenState.elapsed = 0
end

-- Replay the entrance of the current screen (main.lua calls this on every screen change).
function Anim.restartScreen()
  screenState.t, screenState.elapsed = 0, 0
end

function Anim.screenAlpha()
  return Anim.outCubic(screenState.t)
end

function Anim.screenOffsetY(dist)
  return (1 - Anim.outCubic(screenState.t)) * (dist or 14)
end

-- Staggered entrance progress [0..1] for item index (1-based) on the current screen.
function Anim.stagger(index, delay, dur)
  delay = delay or 0.035
  dur = dur or 0.22
  local elapsed = (screenState.elapsed or 10) - (index - 1) * delay
  return Anim.outCubic(elapsed / math.max(0.01, dur))
end

---------------------------------------------------------------- smooth damped values
-- Exponentially damp a named scalar toward target.
function Anim.damp(key, target, speed, dt)
  dt = dt or lastDt
  speed = speed or 14
  local cur = values[key]
  if cur == nil then
    values[key] = target
    return target
  end
  local k = 1 - math.exp(-speed * dt)
  cur = cur + (target - cur) * k
  if math.abs(target - cur) < 0.0005 then cur = target end
  values[key] = cur
  return cur
end

function Anim.set(key, v)
  values[key] = v
end

function Anim.get(key, default)
  local v = values[key]
  return v ~= nil and v or default
end

-- Animated progress / XP bar value [0..1]
function Anim.bar(key, target, dt)
  return Anim.damp("bar:" .. key, Anim.clamp(target or 0, 0, 1), 8, dt)
end

-- Sliding tab indicator (returns smooth x, w)
function Anim.tabSlide(key, targetX, targetW, dt)
  local x = Anim.damp("tabx:" .. key, targetX, 18, dt)
  local w = Anim.damp("tabw:" .. key, targetW, 18, dt)
  return x, w
end

-- Reset all tracked values (useful for tests)
function Anim.reset()
  values = {}
  screenState = { name = nil, t = 1, dur = 0.24 }
  clock = 0
end

---------------------------------------------------------------- living stadium atmosphere
-- Pre-allocated drifting stadium motes (zero per-frame allocations)
local MOTES = {}
for i = 1, 28 do
  local seed = i * 1.6180339
  MOTES[i] = {
    x = (seed * 73.1) % 1,
    y = (seed * 41.7) % 1,
    vx = ((i % 2 == 0) and 1 or -1) * (0.004 + (i % 5) * 0.0018),
    vy = -(0.006 + (i % 7) * 0.0022),
    r = 1.5 + (i % 3) * 1.1,
    phase = seed * 6.28,
    gold = (i % 4 == 0),
  }
end

-- Subtle volumetric stadium floodlight cones + drifting atmosphere motes + horizon glow.
function Anim.drawAtmosphere(w, h, accent, intensity)
  if not lg then return end
  intensity = intensity or 1.0
  local t = clock
  accent = accent or { 0.22, 0.78, 0.96, 1 }

  -- 1. Subtle stadium floodlight cones from top corners
  local sway1 = math.sin(t * 0.45) * 38
  local sway2 = math.cos(t * 0.37) * 44
  local beamA = 0.045 * intensity
  lg.setColor(0.86, 0.94, 1.0, beamA)
  lg.polygon("fill",
    w * 0.14, 0,
    w * 0.22, 0,
    w * 0.44 + sway1, h * 0.85,
    w * 0.22 + sway1, h * 0.85)
  lg.setColor(accent[1], accent[2], accent[3], beamA * 0.85)
  lg.polygon("fill",
    w * 0.78, 0,
    w * 0.86, 0,
    w * 0.78 + sway2, h * 0.88,
    w * 0.56 + sway2, h * 0.88)

  -- 2. Subtle stadium horizon glow at bottom-right
  local pulse = 0.88 + 0.12 * math.sin(t * 1.2)
  lg.setColor(accent[1], accent[2], accent[3], 0.055 * intensity * pulse)
  lg.ellipse("fill", w * 0.72, h * 0.96, w * 0.42, h * 0.28)

  -- 3. Subtle drifting light motes
  for i = 1, #MOTES do
    local m = MOTES[i]
    local px = ((m.x + t * m.vx) % 1) * w
    local py = ((m.y + t * m.vy) % 1) * h
    local tw = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(t * 1.8 + m.phase))
    if m.gold then
      lg.setColor(0.98, 0.82, 0.30, 0.24 * tw * intensity)
    else
      lg.setColor(0.88, 0.95, 1.0, 0.16 * tw * intensity)
    end
    lg.circle("fill", px, py, m.r)
  end

  lg.setColor(1, 1, 1, 1)
end

return Anim
