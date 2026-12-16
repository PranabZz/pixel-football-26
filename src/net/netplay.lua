-- net/netplay.lua — LAN PvP match sync. Pure Lua, no love.*.
-- Host-authoritative: the host runs the real Match (humans = 2, team 2 = the joiner) and streams
-- snapshots; the joiner sends only its controller input and draws what it receives (its own Match
-- object is a display copy that never runs update). Received data is pattern-checked, never executed.
local N = {}

N.SNAP_EVERY = 1 / 30      -- host -> joiner state rate (seconds)
N.MAX_AUDIO = 16           -- sound events per snapshot

local function ident(s) return type(s) == "string" and #s <= 32 and s:match("^[%a_][%w_]*$") ~= nil end
N.ident = ident

local function fin(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end
local function num(v, q)   -- compact number: q = 10 -> 1 decimal, 100 -> 2 decimals
  if not fin(v) then return "0" end
  local r = math.floor(v * q + 0.5) / q
  if r == math.floor(r) then return ("%d"):format(r) end
  return tostring(r)
end

---------------------------------------------------------------- input (joiner -> host)
-- One message per frame. true -> "T", numbers as numbers, short identifiers as "s<name>",
-- skillDir {x, y} -> sdx/sdy. false/nil fields are simply absent.
function N.encodeInput(input)
  local f = {}
  for k, v in pairs(input or {}) do
    if ident(k) then
      if v == true then f[k] = "T"
      elseif fin(v) then f[k] = num(v, 1000)
      elseif type(v) == "string" and ident(v) then f[k] = "s" .. v
      elseif k == "skillDir" and type(v) == "table" then f.sdx, f.sdy = num(v[1] or 0, 1000), num(v[2] or 0, 1000) end
    end
  end
  return f
end

local function clamp1(v) return math.max(-1, math.min(1, v)) end

function N.decodeInput(f)
  local input = {}
  for k, v in pairs(f or {}) do
    if ident(k) and type(v) == "string" then
      if v == "T" then input[k] = true
      elseif v:sub(1, 1) == "s" then if ident(v:sub(2)) then input[k] = v:sub(2) end
      else
        local n = tonumber(v)
        if fin(n) and math.abs(n) <= 4 then input[k] = n end
      end
    end
  end
  if type(input.sdx) == "number" then input.skillDir = { clamp1(input.sdx), clamp1(tonumber(input.sdy) or 0) } end
  input.sdx, input.sdy = nil, nil
  if type(input.mx) == "number" then input.mx = clamp1(input.mx) else input.mx = nil end
  if type(input.my) == "number" then input.my = clamp1(input.my) else input.my = nil end
  return input
end

-- Host side: several input messages can arrive per frame (or none). Held keys use the latest message;
-- one-frame edges (presses, releases, switch, skill flick) are kept until the host consumes them.
local EDGE = { passPressed = true, passUp = true, shootPressed = true, shootUp = true, throughUp = true,
  pass = true, lob = true, through = true, switch = true, tacklePressed = true, skillDir = true,
  skillDevice = true, shootMode = true, specialist = true }

function N.newInputBox() return { held = {}, edges = {} } end

function N.pushInput(box, input)
  local held = {}
  for k, v in pairs(input) do
    if EDGE[k] then box.edges[k] = v else held[k] = v end
  end
  box.held = held
end

function N.takeInput(box)
  local out = {}
  for k, v in pairs(box.held) do out[k] = v end
  for k, v in pairs(box.edges) do out[k] = v end
  box.edges = {}
  return out
end

function N.clearInput(box) box.held, box.edges = {}, {} end

---------------------------------------------------------------- snapshot (host -> joiner)
-- h = match header, p = players (";"-separated, "," fields), a = sound events, b/bt = banner.
-- Token types: n = number, s = identifier or "-" (nil).
local HEAD = { "s", "n", "n", "n", "n", "n", "n", "n", "n", "n", "n", "n", "n", "n", "n", "n", "n", "n", "s", "n", "n", "n", "s", "n", "s" }
local PLAY = { "n", "n", "n", "s", "n", "n", "n", "n", "s", "s", "n", "n", "n", "n" }

local function str(v) return ident(v) and v or "-" end
local function indexOf(list, x)
  if x == nil then return 0 end
  for i, q in ipairs(list) do if q == x then return i end end
  return 0
end

local function viewDir(p)
  if p.state == "slide" or p.state == "stand_tackle" then return p.sdx or p.dirx, p.sdy or p.diry end
  if p.state == "dive" then return p.ddx or p.dirx, p.ddy or p.diry end
  return p.dirx, p.diry
end

function N.encodeSnapshot(m, audio)
  local b, sp = m.ball, m.setpiece
  local h = {
    str(m.phase), num(m.clock, 100), num(m.score[1], 1), num(m.score[2], 1), num(m.period or 1, 1),
    num(m.introT or 0, 100), num(m.time, 100), num(m.goalSequence or 0, 1), num(m.scorer or 0, 1),
    num(b.x, 10), num(b.y, 10), num(b.z or 0, 10), num(b.vx or 0, 10), num(b.vy or 0, 10), num(b.rot or 0, 100),
    num(indexOf(m.players, b.owner), 1), num(indexOf(m.players, m.ctrl), 1), num(indexOf(m.players, m.ctrl2), 1),
    str(sp and sp.kind), num(sp and sp.team or 0, 1), num(sp and sp.aimX or 0, 100), num(sp and sp.aimY or 0, 100),
    str(sp and sp.stage), num(sp and sp.power or 0, 100), str(b.specialShot),
  }
  local ps = {}
  for i, p in ipairs(m.players) do
    local dx, dy = viewDir(p)
    local flags = (p.dismissed and 1 or 0) + (p.keeperHands and 2 or 0) + (p.offPitch and 4 or 0) + (p.cardRed and 8 or 0)
    ps[i] = table.concat({
      num(p.x, 10), num(p.y, 10), num(p.z or 0, 10), str(p.state), num(p.anim or 0, 100), num(p.t or 0, 100),
      num(dx or 0, 100), num(dy or 1, 100), str(p.kickAnim), str(p.celeAnim), num(flags, 1),
      num(p.cardT or 0, 10), num(math.max(p.charge or 0, p.passCharge or 0, p.throughCharge or 0), 100),
      num(p.stamina or 1, 100),
    }, ",")
  end
  local f = { h = table.concat(h, ","), p = table.concat(ps, ";") }
  if m.banner and m.banner.text then f.b, f.bt = tostring(m.banner.text):sub(1, 64), num(m.banner.t or 1, 10) end
  if audio and #audio > 0 then
    local as = {}
    for i = 1, math.min(#audio, N.MAX_AUDIO) do
      local e = audio[i]
      if ident(e.name) then
        as[#as + 1] = table.concat({ e.name, num(e.volume or 0.7, 100), e.x and num(e.x, 1) or "-",
          e.y and num(e.y, 1) or "-", num(e.team or 0, 1), num(e.power or 0, 100), num(e.pitch or 1, 100) }, ",")
      end
    end
    f.a = table.concat(as, ";")
  end
  return f
end

local function split(s, sep)
  local out = {}
  for part in (s .. sep):gmatch("(.-)" .. sep) do out[#out + 1] = part end
  return out
end

local function parse(row, types)
  local t = split(row, ",")
  if #t ~= #types then return nil end
  for i, ty in ipairs(types) do
    if ty == "n" then
      local n = tonumber(t[i]); if not fin(n) then return nil end
      t[i] = n
    else
      if t[i] == "-" then t[i] = false elseif not ident(t[i]) then return nil end
    end
  end
  return t
end

-- Returns a decoded snapshot table, or nil if anything is malformed (the snapshot is then dropped).
function N.decodeSnapshot(f, nPlayers)
  if type(f) ~= "table" or type(f.h) ~= "string" or type(f.p) ~= "string" then return nil end
  local h = parse(f.h, HEAD)
  if not h then return nil end
  local rows = split(f.p, ";")
  if #rows ~= nPlayers then return nil end
  local ps = {}
  for i, r in ipairs(rows) do ps[i] = parse(r, PLAY); if not ps[i] then return nil end end
  local audio = {}
  if type(f.a) == "string" and f.a ~= "" then
    for _, r in ipairs(split(f.a, ";")) do
      local t = split(r, ",")
      if #t == 7 and ident(t[1]) then
        audio[#audio + 1] = { name = t[1], volume = tonumber(t[2]) or 0.7, x = tonumber(t[3]), y = tonumber(t[4]),
          team = tonumber(t[5]) or 0, power = tonumber(t[6]), pitch = tonumber(t[7]) or 1 }
      end
      if #audio >= N.MAX_AUDIO then break end
    end
  end
  local banner = type(f.b) == "string" and { text = f.b:sub(1, 64), t = tonumber(f.bt) or 1 } or nil
  return { h = h, p = ps, audio = audio, banner = banner }
end

-- Joiner: write a decoded snapshot into the display Match. myTeam = the joiner's side (2); set-piece
-- team is stored relative (1 = mine) because HUD/touch/render treat team 1 as "you".
function N.applySnapshot(m, s, myTeam)
  local h = s.h
  m.phase, m.clock, m.score[1], m.score[2], m.period = h[1] or "play", h[2], h[3], h[4], h[5]
  m.introT, m.time, m.goalSequence, m.scorer = h[6], h[7], h[8], (h[9] ~= 0) and h[9] or nil
  local b = m.ball
  b._nx, b._ny, b.z, b.vx, b.vy, b.rot = h[10], h[11], h[12], h[13], h[14], h[15]
  b.owner = m.players[h[16]]
  m.ctrl = m.players[(myTeam == 1) and h[17] or h[18]]
  if h[19] then
    local team = (h[20] == myTeam) and 1 or 2
    m.setpiece = { kind = h[19], team = team, aimX = h[21], aimY = h[22], stage = h[23] or nil, power = h[24],
      x = h[10], y = h[11] }
  else
    m.setpiece = nil
  end
  b.specialShot = h[25] or nil
  for i, p in ipairs(m.players) do
    local r = s.p[i]
    p._nx, p._ny, p.z = r[1], r[2], r[3]
    p.state, p.anim, p.t = r[4] or "idle", r[5], r[6]
    p.dirx, p.diry = r[7], r[8]
    p.sdx, p.sdy, p.ddx, p.ddy = r[7], r[8], r[7], r[8]
    p.kickAnim, p.celeAnim = r[9] or nil, r[10] or nil
    local fl = r[11]
    p.dismissed, p.keeperHands = fl % 2 == 1, math.floor(fl / 2) % 2 == 1
    p.offPitch, p.cardRed = math.floor(fl / 4) % 2 == 1, math.floor(fl / 8) % 2 == 1
    p.cardT, p.charge, p.stamina = r[12], r[13], r[14]
    if p.skill then p.skill = nil end
    if p.state == "skill" then p.state = "run" end   -- skill-move timing is host-only
  end
  m.banner = s.banner
  m.audioEvents = m.audioEvents or {}
  for _, e in ipairs(s.audio) do m.audioEvents[#m.audioEvents + 1] = e end
  m._netSynced = true
end

-- Joiner, every frame: ease positions toward the latest snapshot (30 Hz in, 60 fps out).
function N.smooth(m, dt)
  local k = math.min(1, dt * 22)
  local function ease(o)
    if not o._nx then return end
    local dx, dy = o._nx - o.x, o._ny - o.y
    if dx * dx + dy * dy > 48 * 48 then o.x, o.y = o._nx, o._ny   -- restarts / teleports: jump
    else o.x, o.y = o.x + dx * k, o.y + dy * k end
  end
  ease(m.ball)
  for _, p in ipairs(m.players) do ease(p) end
end

return N
