-- ANIMATIONS. Each animation is built from a few KEYFRAMES; the engine tweens between them.
-- A keyframe only needs the joints that differ from the default standing pose.
--   hip   {x,y}   body offset            chest {x,y} torso top, relative to hip
--   head  {x,y}   relative to chest      armF/armB  hand, relative to shoulder
--   legF/legB     foot, relative to hip  dust 0..3   slide dust
--   wide  extra arm/leg spread, only visible from the front/back views
-- y grows DOWN. Character faces right. Standing leg length is 9.
--
-- ADD YOUR OWN:  S.mysport = { myanim = K(frames, {key1, key2, ...}, {fps=10, loop=false}) }
local Poses = {}

local D = { hip={0,0}, chest={0,-6}, head={0,-5}, armF={2,6}, armB={-2,6}, legF={2,9}, legB={-2,9}, dust=0, wide=0 }

local function copy(t)
  if type(t) ~= "table" then return t end
  local r = {}; for k, v in pairs(t) do r[k] = copy(v) end; return r
end
local function merge(base, over)
  local r = copy(base)
  for k, v in pairs(over or {}) do
    if type(v) == "table" and type(r[k]) == "table" then r[k] = merge(r[k], v) else r[k] = copy(v) end
  end
  return r
end
local function lerp(a, b, t)
  if type(a) == "number" then return type(b) == "number" and a + (b-a)*t or a end
  if type(a) == "table" then
    local r = {}
    for k, v in pairs(a) do r[k] = lerp(v, type(b) == "table" and b[k] or v, t) end
    return r
  end
  return a
end

-- K: keyframes -> n tweened frames
local function K(n, keys, o)
  o = o or {}
  local full = {}
  for i, k in ipairs(keys) do full[i] = merge(D, k) end
  local frames = {}
  for f = 0, n-1 do
    local pos = o.loop and (f / n * #full) or ((n > 1) and (f / (n-1) * (#full-1)) or 0)
    local i = math.floor(pos)
    local a = full[i+1]
    local b = o.loop and full[(i+1) % #full + 1] or full[math.min(i+2, #full)]
    frames[#frames+1] = lerp(a, b, pos - i)
  end
  return { fps = o.fps or 10, loop = o.loop or false, frames = frames }
end
-- G: generated (maths-driven) loop, e.g. run cycles
local function G(n, fn, o)
  o = o or {}
  local frames = {}
  for i = 1, n do frames[i] = merge(D, fn((i-1)/n)) end
  return { fps = o.fps or 12, loop = true, frames = frames }
end

local function strideLeg(phase, amp, lift)
  local s, c = math.sin(phase), math.cos(phase)
  local x = s * amp
  local swingLift = math.max(0, c) * lift
  local kickBack  = math.max(0, -s - 0.3) * lift * 0.55
  local y = 9 - math.max(swingLift, kickBack)
  return { x, y }
end

local function runFn(amp, lift, lean)
  lean = lean or (amp > 4 and 2.2 or 1.0)
  return function(t)
    local p = 2*math.pi*t
    local s = math.sin(p)
    -- Double-frequency bounce: lowest on contact/absorb, highest on push-off/flight
    local bob = 0.8 - math.sin(2*p) * (lift * 0.32)
    local armLift = math.abs(s) * (lift * 0.55)
    return {
      hip   = { 0, bob },
      chest = { lean, -5.8 },
      head  = { lean > 1.5 and 0.8 or 0.5, -4.9 },
      legF  = strideLeg(p, amp, lift),
      legB  = strideLeg(p + math.pi, amp, lift),
      armF  = { -s * amp * 0.78 + 0.8, 4.4 - armLift },
      armB  = {  s * amp * 0.78 + 0.2, 4.4 - armLift },
      wide  = amp > 4 and 0.8 or 0.3,
    }
  end
end

local S = {}

---------------------------------------------------------------- COMMON (every sport gets these)
S.common = {
  idle      = K(4, { {}, { chest={0,-5}, armF={2,5}, armB={-2,5} } }, { loop=true, fps=3 }),
  walk      = G(8, runFn(3.2, 2.2, 0.7), { fps = 8 }),
  run       = G(8, runFn(6.0, 4.2, 2.2), { fps = 11 }),
  jump      = K(7, {
                { hip={0,3}, chest={1,-5}, head={1,-4}, legF={4,6}, legB={-2,6}, armF={4,4}, armB={-4,4} },
                { hip={0,-8}, legF={2,6}, legB={-2,7}, armF={3,-4}, armB={-3,-4} },
                { hip={0,-9}, legF={3,5}, legB={-3,7}, armF={3,-6}, armB={-3,-6} },
                { hip={0,-4}, legF={2,8}, legB={-2,8}, armF={3,0}, armB={-3,0} },
                { hip={0,3}, chest={1,-5}, legF={4,6}, legB={-2,6}, armF={4,4}, armB={-4,4} } }),
  celebrate = K(4, { { armF={3,-6}, armB={-3,-6}, head={0,-5} },
                     { hip={0,-4}, armF={4,-5}, armB={-4,-5}, legF={3,7}, legB={-3,8} } }, { loop=true, fps=6 }),
  sad       = K(4, { { chest={-1,-5}, head={2,-3}, armF={0,6}, armB={-1,6} },
                     { chest={-1,-5}, head={2,-2}, armF={0,6}, armB={-1,6} } }, { loop=true, fps=2 }),
}

---------------------------------------------------------------- FOOTBALL / SOCCER  (no ball: it's its own entity, use the anchors)
S.football = {
  dribble = G(8, runFn(4.2, 3.0, 2.4), { fps = 10 }),
  -- Skill moves: 5 frames at 10 fps (0.5 s); the game scales time to the move's length.
  -- The ball is NOT drawn here: skill_moves.lua steers the real ball to these foot positions.
  skill_stepover = K(5, {
    { legF={4,8}, armF={3,4}, armB={-4,4} },
    { hip={0,0}, legF={7,6}, legB={-2,9}, armF={4,3}, armB={-5,3}, wide=1 },
    { hip={1,0}, legF={4,4}, legB={-2,9}, armF={5,2}, armB={-5,4}, wide=2 },
    { hip={1,0}, chest={2,-6}, legF={-1,8}, legB={-3,9}, armF={4,4}, armB={-4,3}, wide=1 },
    { legF={4,9}, legB={-3,9}, armF={3,5}, armB={-3,5} } }, { fps = 10 }),
  skill_feint = K(5, {
    { hip={-1,1}, chest={-2,-6}, legB={-4,9}, armF={2,4}, armB={-5,4} },
    { hip={-1,1}, chest={-3,-5}, head={-1,-5}, legF={1,9}, legB={-5,8}, armF={3,3}, armB={-6,3}, wide=1 },
    { hip={1,0}, chest={2,-6}, legF={5,8}, legB={-2,9}, armF={-3,4}, armB={4,3} },
    { hip={1,0}, chest={3,-5}, head={1,-5}, legF={6,8}, legB={-3,9}, armF={-4,3}, armB={5,3}, wide=1 },
    { legF={4,9}, legB={-3,9} } }, { fps = 10 }),
  skill_roll = K(5, {
    { legF={5,7}, armF={3,4}, armB={-4,4} },
    { legF={5,6}, legB={-2,9}, armF={4,3}, armB={-5,4}, wide=2 },
    { legF={4,6}, legB={-1,9}, armF={4,3}, armB={-5,4}, wide=3 },
    { legF={4,7}, legB={-2,9}, armF={3,4}, armB={-4,4}, wide=2 },
    { legF={3,9}, legB={-2,9} } }, { fps = 10 }),
  skill_dragback = K(5, {
    { chest={1,-6}, legF={6,7}, armF={3,4}, armB={-4,4} },
    { chest={0,-6}, legF={6,5}, legB={-2,9}, armF={4,3}, armB={-4,3} },
    { chest={-1,-6}, legF={1,6}, legB={-2,9}, armF={4,4}, armB={-3,4} },
    { hip={-1,0}, chest={-2,-6}, legF={-3,8}, legB={-1,9}, armF={4,4}, armB={-4,3} },
    { legF={2,9}, legB={-2,9} } }, { fps = 10 }),
  skill_turn = K(5, {
    { hip={0,2}, chest={1,-5}, legF={4,7}, legB={-3,8}, armF={3,3}, armB={-3,3} },
    { hip={0,2}, chest={-2,-5}, head={-1,-5}, legF={-2,7}, legB={-3,7}, armF={4,2}, armB={-4,3}, wide=2 },
    { hip={0,2}, chest={-2,-5}, head={-1,-5}, legF={-4,7}, legB={2,8}, armF={4,2}, armB={-4,2}, wide=2 },
    { hip={0,1}, chest={2,-5}, legF={3,8}, legB={-2,8}, armF={-3,4}, armB={3,4} },
    { legF={3,9}, legB={-3,9} } }, { fps = 10 }),
  skill_knock = K(5, {
    { legF={-2,8}, legB={2,9}, armF={-3,4}, armB={3,4} },
    { chest={1,-6}, legF={6,7}, legB={-2,9}, armF={-4,3}, armB={4,3} },
    { chest={2,-6}, legF={5,8}, legB={-4,8}, armF={-4,3}, armB={5,2} },
    { chest={2,-6}, legF={1,9}, legB={-5,7}, armF={3,3}, armB={-4,4} },
    { chest={2,-6}, legF={5,7}, legB={-3,9}, armF={-4,3}, armB={4,3} } }, { fps = 10 }),
  pass = K(6, {
    { hip={0,0}, chest={1,-6}, legF={-3,8}, legB={0,9}, armF={3,3}, armB={-3,4} },
    { hip={1,0}, chest={1,-6}, legF={5,8}, legB={-1,9}, armF={-2,4}, armB={3,3}, wide=1 },
    { hip={1,0}, chest={1,-6}, legF={6,6}, legB={-1,9}, armF={-3,3}, armB={3,3}, wide=1 },
    { hip={0,0}, chest={0,-6}, legF={3,9}, legB={-1,9} } }, { fps = 14 }),
  lob = K(7, {
    { hip={-1,1}, chest={0,-6}, legF={-4,8}, legB={0,9}, armF={4,2}, armB={-3,3} },
    { hip={-1,1}, chest={-2,-6}, head={-1,-5}, legF={-5,6}, legB={0,9}, armF={4,1}, armB={-4,2} },
    { hip={0,0}, chest={-2,-6}, head={-1,-5}, legF={6,7}, legB={-1,9}, armF={-4,1}, armB={4,-1}, wide=1 },
    { hip={1,-1}, chest={-3,-5}, head={-1,-5}, legF={7,1}, legB={-1,9}, armF={-5,0}, armB={5,-2}, wide=1 },
    { hip={0,0}, chest={-1,-6}, legF={4,7}, legB={-1,9} } }, { fps = 12 }),
  stand_tackle = K(6, {
    { hip={0,1}, chest={2,-5}, head={1,-5}, legF={2,8}, legB={-3,9}, armF={4,2}, armB={-4,3} },
    { hip={2,2}, chest={3,-5}, head={2,-4}, legF={8,7}, legB={-5,8}, armF={-4,2}, armB={5,1}, wide=2 },
    { hip={2,2}, chest={3,-5}, head={2,-4}, legF={8,7}, legB={-5,8}, armF={-4,2}, armB={5,1}, wide=2 },
    { hip={1,1}, chest={1,-6}, legF={4,8}, legB={-2,9}, armF={2,4}, armB={-2,4} } }, { fps = 12 }),
  kick = K(8, {
    { hip={-1,0}, legF={-4,8}, armF={4,2}, armB={-4,3} },
    { hip={-2,0}, chest={-1,-6}, legF={-7,3}, armF={4,2}, armB={-4,3} },
    { hip={0,0}, chest={-1,-6}, legF={8,3}, legB={-1,9}, armF={-4,3}, armB={4,0} },
    { hip={1,-1}, chest={-2,-5}, legF={8,-4}, legB={-1,9}, armF={-4,3}, armB={4,0} },
    { hip={1,0}, legF={4,8} } }, { fps = 12 }),
  slide = K(9, {
    { hip={0,1}, chest={1,-6}, head={1,-5}, legF={4,7}, legB={-4,9}, armF={3,3}, armB={-3,3} },
    { hip={-1,4}, chest={-3,-5}, head={-1,-5}, legF={7,5}, legB={0,4}, armF={3,-1}, armB={-4,4}, dust=1 },
    { hip={-2,6}, chest={-5,-3}, head={-2,-4}, legF={9,2}, legB={3,3}, armF={3,-3}, armB={-5,3}, dust=3 },
    { hip={-2,6}, chest={-5,-3}, head={-2,-4}, legF={9,3}, legB={3,3}, armF={4,-2}, armB={-5,3}, dust=3 },
    { hip={0,3}, chest={0,-5}, legF={5,6}, legB={-3,7}, armF={3,2}, armB={-2,4}, dust=1 },
    { } }, { fps = 10 }),
  header = K(8, {
    { hip={0,3}, chest={0,-5}, legF={3,7}, legB={-3,7}, armF={3,3}, armB={-3,3} },
    { hip={0,-7}, chest={-2,-6}, head={-1,-5}, legF={2,6}, legB={-3,8}, armF={3,-3}, armB={-3,-2} },
    { hip={0,-7}, chest={2,-5}, head={2,-4}, legF={2,6}, legB={-3,8}, armF={4,-1}, armB={-3,-3} },
    { hip={0,-5}, chest={1,-5}, head={1,-4}, legF={2,7}, legB={-2,8}, armF={3,0}, armB={-3,0} },
    { hip={0,2}, chest={0,-5}, legF={3,7}, legB={-3,7}, armF={3,3}, armB={-3,3} } }),
  bicycle = K(8, {
    { hip={0,1}, chest={0,-6}, legF={3,7}, legB={-3,8}, armF={3,4}, armB={-3,4} },
    { hip={0,-1}, chest={-2,-4}, head={-1,-4}, legF={7,2}, legB={-7,5}, armF={5,1}, armB={-5,1}, wide=1 },
    { hip={0,-3}, chest={-2,-3}, head={-1,-3}, legF={9,-4}, legB={-8,4}, armF={6,-2}, armB={-6,-2}, wide=2 },
    { hip={0,-2}, chest={0,-4}, head={0,-4}, legF={-7,4}, legB={8,-4}, armF={5,1}, armB={-5,1}, wide=2 },
    { hip={0,1}, chest={1,-5}, legF={4,8}, legB={-4,8}, armF={4,3}, armB={-4,3} },
  }, { fps = 12, loop = false }),
  keeper_dive = K(8, {
    { hip={0,2}, chest={1,-5}, head={1,-4}, legF={4,7}, legB={-3,7}, armF={4,2}, armB={3,3}, wide=2 },
    { hip={2,-2}, chest={5,-3}, head={3,-4}, legF={-4,6}, legB={-7,4}, armF={7,-3}, armB={6,-1} },
    { hip={3,-3}, chest={6,-2}, head={3,-3}, legF={-8,3}, legB={-8,5}, armF={8,-2}, armB={7,0} },
    { hip={3,5}, chest={7,0}, head={3,-3}, legF={-8,2}, legB={-8,3}, armF={8,2}, armB={7,3}, dust=3 } }),
  throw_in = K(8, {
    { armF={2,-4}, armB={-1,-4} },
    { chest={-2,-6}, head={-1,-5}, armF={-3,-5}, armB={-4,-5}, legF={3,8}, legB={-4,9} },
    { chest={2,-5}, head={1,-5}, armF={5,-4}, armB={4,-5}, legF={5,8}, legB={-4,9} },
    { chest={2,-5}, armF={5,-1}, armB={4,0}, legF={5,8} } }),
  celebrate_slide = K(8, {
    { hip={0,1}, chest={1,-6}, legF={4,7}, legB={-4,9}, armF={3,3}, armB={-3,3} },
    { hip={0,5}, chest={-1,-5}, head={-1,-5}, legF={7,3}, legB={-2,4}, armF={4,-6}, armB={-4,-6}, dust=2 },
    { hip={0,7}, chest={-1,-5}, head={-1,-5}, legF={6,2}, legB={-4,2}, armF={5,-6}, armB={-5,-6}, dust=3 },
    { hip={0,7}, chest={-2,-4}, head={-1,-5}, legF={6,2}, legB={-4,2}, armF={6,-5}, armB={-6,-5}, dust=3 },
    { hip={0,7}, chest={-2,-4}, head={-1,-5}, legF={6,2}, legB={-4,2}, armF={5,-6}, armB={-5,-6}, dust=2 } }, { fps = 8 }),
  -- CR7 SIUUU: leap -> mid-air spin -> wide power landing with arms thrust down & out!
  celebrate_siuuu = K(10, {
    { hip={0,2}, chest={1,-5}, legF={4,7}, legB={-4,7}, armF={3,2}, armB={-3,2} },
    { hip={0,-8}, chest={0,-6}, head={0,-5}, legF={2,6}, legB={-2,7}, armF={4,-6}, armB={-4,-6} },
    { hip={0,-11}, chest={-1,-6}, head={-1,-5}, legF={-2,5}, legB={2,6}, armF={-4,-5}, armB={4,-5} },
    { hip={0,3}, chest={0,-5}, head={0,-5}, legF={6,7}, legB={-6,7}, armF={8,4}, armB={-8,4}, wide=4, dust=3 },
    { hip={0,2}, chest={-1,-5}, head={0,-5}, legF={6,7}, legB={-6,7}, armF={8,3}, armB={-8,3}, wide=4 },
    { hip={0,2}, chest={-1,-5}, head={0,-5}, legF={6,7}, legB={-6,7}, armF={8,3}, armB={-8,3}, wide=4 } }, { fps = 9 }),
  -- Aeroplane / Wing Run: arms stretched wide banking left & right while running
  celebrate_airplane = K(6, {
    { hip={0,-1}, chest={2,-5}, head={1,-4}, legF={5,7}, legB={-5,8}, armF={8,-1}, armB={-8,-1}, wide=5 },
    { hip={0,1},  chest={1,-6}, head={1,-5}, legF={-1,8}, legB={1,8}, armF={8,-3}, armB={-8,1},  wide=5 },
    { hip={0,-1}, chest={2,-5}, head={1,-4}, legF={-5,8}, legB={5,7}, armF={8,1},  armB={-8,-3}, wide=5 },
    { hip={0,1},  chest={1,-6}, head={1,-5}, legF={1,8},  legB={-1,8},armF={8,-1}, armB={-8,-1}, wide=5 } }, { loop = true, fps = 10 }),
  -- Acrobatic Backflip: crouch -> high tucked flip -> stick landing arms up!
  celebrate_backflip = K(10, {
    { hip={0,3},   chest={1,-4}, legF={3,6}, legB={-3,6}, armF={-3,3}, armB={-2,3} },
    { hip={0,-7},  chest={-2,-6}, head={-2,-5}, legF={3,5}, legB={-2,6}, armF={-4,-6}, armB={-3,-6} },
    { hip={0,-11}, chest={-4,-2}, head={-4,-1}, legF={4,-3}, legB={3,-4}, armF={2,-2}, armB={1,-2} },
    { hip={0,-9},  chest={2,2},   head={3,2},   legF={-3,-5}, legB={-2,-4}, armF={3,1}, armB={2,1} },
    { hip={0,-4},  chest={1,-5},  head={1,-4},  legF={3,6}, legB={-3,6}, armF={4,-5}, armB={-4,-5} },
    { hip={0,2},   chest={0,-5},  head={0,-5},  legF={5,7}, legB={-5,7}, armF={5,-7}, armB={-5,-7}, dust=3 },
    { hip={0,0},   chest={0,-5},  head={0,-5},  legF={4,8}, legB={-4,8}, armF={5,-7}, armB={-5,-7} } }, { fps = 10 }),
  -- Ice Cold shiver (Palmer style): rubbing arms crossed over chest
  celebrate_cold = K(4, {
    { hip={0,0}, chest={0,-5}, head={0,-5}, legF={3,8}, legB={-3,8}, armF={-2,1}, armB={2,0} },
    { hip={0,0}, chest={1,-5}, head={1,-5}, legF={3,8}, legB={-3,8}, armF={-1,0}, armB={1,1} },
    { hip={0,0}, chest={0,-5}, head={0,-5}, legF={3,8}, legB={-3,8}, armF={-2,1}, armB={2,0} },
    { hip={0,0}, chest={-1,-5},head={-1,-5},legF={3,8}, legB={-3,8}, armF={-1,0}, armB={1,1} } }, { loop = true, fps = 8 }),
}

---------------------------------------------------------------- BASKETBALL
S.basketball = {
  dribble = K(4, {
    { chest={1,-5}, armF={5,2}, armB={-2,4}, legF={4,8}, legB={-3,8} },
    { chest={1,-5}, armF={5,4}, armB={-2,4}, legF={4,8}, legB={-3,8} },
    { chest={1,-5}, armF={5,5}, armB={-2,4}, legF={4,8}, legB={-3,8} },
    { chest={1,-5}, armF={5,3}, armB={-2,4}, legF={4,8}, legB={-3,8} } }, { loop=true, fps=8 }),
  shoot = K(8, {
    { armF={3,0}, armB={2,1} },
    { hip={0,3}, chest={1,-5}, armF={2,-3}, armB={1,-2}, legF={5,6}, legB={-2,6} },
    { hip={0,-6}, chest={0,-6}, armF={3,-7}, armB={1,-5}, legF={3,6}, legB={-2,7} },
    { hip={0,-8}, armF={4,-7}, armB={0,-3}, legF={3,6}, legB={-2,7} },
    { hip={0,2}, chest={1,-5}, armF={5,-5}, armB={0,3} } }, { fps = 10 }),
  dunk = K(8, {
    { hip={0,1}, chest={1,-6}, legF={4,7}, legB={-4,9}, armF={3,3}, armB={-3,3} },
    { hip={0,-6}, chest={1,-6}, legF={4,5}, legB={-3,7}, armF={3,-6}, armB={1,-6} },
    { hip={0,-11}, chest={1,-6}, legF={5,4}, legB={-4,6}, armF={5,-6}, armB={3,-5} },
    { hip={0,-10}, chest={1,-6}, legF={4,5}, legB={-3,6}, armF={6,-4}, armB={2,-5} },
    { hip={0,2}, legF={4,7}, legB={-3,7}, armF={3,3}, armB={-3,3} } }, { fps = 10 }),
  defend = K(4, {
    { hip={0,2}, chest={1,-5}, legF={5,8}, legB={-5,8}, armF={5,-3}, armB={-4,-4}, wide=3 },
    { hip={0,3}, chest={1,-5}, legF={5,7}, legB={-5,7}, armF={5,-4}, armB={-4,-3}, wide=3 } }, { loop=true, fps=6 }),
  chest_pass = K(6, {
    { armF={3,1}, armB={2,2} },
    { chest={-1,-5}, armF={1,2}, armB={0,2}, legF={4,8}, legB={-3,8} },
    { chest={2,-6}, armF={6,0}, armB={5,1}, legF={5,8} },
    { chest={2,-6}, armF={6,-1}, armB={5,0}, legF={5,8} } }, { fps = 10 }),
  layup = K(8, {
    { hip={0,1}, chest={1,-6}, legF={4,7}, legB={-4,9}, armF={3,3}, armB={-3,3} },
    { hip={0,-4}, chest={1,-6}, legF={6,-2}, legB={-3,8}, armF={3,-4}, armB={1,-5} },
    { hip={0,-9}, chest={1,-6}, legF={6,-1}, legB={-3,7}, armF={4,-7}, armB={2,-5} },
    { hip={0,-8}, chest={1,-6}, legF={4,5}, legB={-3,7}, armF={5,-8}, armB={2,-4} },
    { hip={0,2}, legF={4,7}, legB={-3,7}, armF={4,-4}, armB={-3,3} } }, { fps = 10 }),
}

Poses.sports = { "football", "basketball" }
Poses.library = S

function Poses.names(sport)
  local list, seen = {}, {}
  local function addAll(tbl)
    local ks = {}; for k in pairs(tbl) do ks[#ks+1] = k end; table.sort(ks)
    for _, k in ipairs(ks) do if not seen[k] then seen[k] = true; list[#list+1] = k end end
  end
  addAll(S[sport] or {}); addAll(S.common)
  return list
end
function Poses.get(sport, name) return (S[sport] and S[sport][name]) or S.common[name] end

return Poses
