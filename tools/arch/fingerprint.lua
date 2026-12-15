-- Behaviour fingerprint for structural refactors: seeded headless matches (AI v AI, a human with scripted
-- input, a shoot-out) hashed over every ball / player position. A pure code move must keep it IDENTICAL.
--   luajit tools/arch/fingerprint.lua            -> prints the hash
--   luajit tools/arch/fingerprint.lua --save     -> writes tools/arch/fingerprint.txt (the baseline)
--   luajit tools/arch/fingerprint.lua --check    -> exit 1 if it differs from the baseline
package.path = "./?.lua;./?/init.lua;" .. package.path
require("src.data.roster").boot()
local Match = require("src.gameplay.match.match")
local Teams = require("src.data.nations").all()

local h = 5381
local function mix(v)
  v = math.floor((v or 0) * 1000 + 0.5)
  h = (h * 33 + v) % 4294967296
end
local function snap(m)
  mix(m.ball.x); mix(m.ball.y); mix(m.ball.z or 0)
  for _, p in ipairs(m.players) do mix(p.x); mix(p.y) end
  mix(m.score[1]); mix(m.score[2])
end

for n = 1, 6 do
  math.randomseed(1000 + n)
  local a, b = Teams[n], Teams[n + 7]
  local m = Match.new(a, b, { humans = (n % 2), half = 30, knockout = n == 3, kickoff = (n % 2) + 1 })
  m.phase = (m.phase == "intro") and "play" or m.phase
  if m.skipIntro then m:skipIntro() end
  for f = 1, 60 * 70 do
    local input = {}
    if m.humans > 0 then                       -- scripted human: run, sprint, pass, shoot, skill
      local t = f % 240
      input.mx, input.my = (t < 120) and 1 or 0.4, (t % 60 < 30) and 0.3 or -0.3
      input.sprint = t % 90 < 40
      input.passPressed, input.passDown, input.passUp = t == 95, t >= 95 and t < 100, t == 100
      input.shootPressed, input.shootDown, input.shootUp = t == 185, t >= 185 and t < 200, t == 200
      input.tacklePressed = t == 220
      if t == 150 then input.skillDir = { 1, 0 }; input.skillDevice = "test" end
    end
    m:update(1 / 60, input)
    if f % 30 == 0 then snap(m) end
    if m.phase == "over" then break end
  end
  snap(m)
end

local out = string.format("%08x", h)
local arg1 = arg and arg[1]
if arg1 == "--save" then
  local fh = assert(io.open("tools/arch/fingerprint.txt", "w")); fh:write(out, "\n"); fh:close()
  print("saved " .. out)
elseif arg1 == "--check" then
  local fh = io.open("tools/arch/fingerprint.txt", "r")
  local want = fh and fh:read("*l"); if fh then fh:close() end
  print(out == want and ("fingerprint OK " .. out) or ("FINGERPRINT CHANGED " .. out .. " (baseline " .. tostring(want) .. ")"))
  os.exit(out == want and 0 or 1)
else
  print(out)
end
