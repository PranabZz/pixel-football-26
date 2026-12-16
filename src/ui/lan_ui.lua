-- lan_ui.lua — Regional / Local PvP (1280x720 HD UI): Host Match, Join Match, Local Network
-- discovery, touch-friendly IP keypad, live connection status, and Lobby.
local T      = require("src.ui.theme")
local Typo   = require("src.ui.typography")
local Anim   = require("src.ui.anim")
local Icons  = require("src.ui.icons")
local UI     = require("src.ui.components")
local MenuUI = require("src.ui.menu_ui")
local P      = require("src.net.protocol")
local Lobby  = require("src.net.lobby")
local Nations = require("src.data.nations")

-- myNation = index into Nations.all(); oppNation = the opponent's nation id (from its "pick" message).
-- onStart(info) is set by main.lua: called on both devices when the host starts the match.
local LUI = { sel = 1, ip = "", pick = 1, myNation = 1, oppNation = nil, onStart = nil }
local C = T.col
local lg = love and love.graphics

local REASON = {
  port = "Port 27960 is in use — is another copy hosting?",
  network = "Network unavailable — check Wi-Fi or hotspot.",
  address = "Not a valid IPv4 address.",
  timeout = "No answer — verify same Wi-Fi/hotspot and host is open.",
  unreachable = "Host not reachable on this network.",
  version = "The other device runs a different game version.",
  full = "That host already has a connected player.",
  lost = "Connection lost.",
  left = "The other player left the lobby.",
}
LUI.REASON = REASON

local function dots(t)
  return ("..."):sub(1, math.floor((t or Anim.time()) * 2) % 4)
end

function LUI.open(name)
  if not LUI.lobby then LUI.lobby = Lobby.new({ name = name }) end
  LUI.sel = 1
end

local function nationList() return Nations.all() end
local function myTeam() local all = nationList(); return all[(LUI.myNation - 1) % #all + 1] end
local function teamById(id) for _, t in ipairs(nationList()) do if t.id == id then return t end end end
LUI.teamById = teamById

local function sendPick() if LUI.lobby then LUI.lobby.session:send("pick", { id = myTeam().id }) end end

-- Host only: both sides picked -> tell the joiner, then start locally. Venue rolled once by the host.
function LUI.start()
  local lb = LUI.lobby
  if not (lb and lb.mode == "host" and lb.session.state == "connected" and LUI.oppNation) then return false end
  local info = { home = myTeam().id, away = LUI.oppNation, half = 120, w = math.random(1, 99), v = math.random(1, 99),
    s = math.random(1, 99), l = math.random(1, 99) }
  lb.session:send("start", info)
  if LUI.onStart then LUI.onStart(info) end
  return true
end

-- Lobby messages (main.lua handles the in-match ones while a match runs).
function LUI.handle(msg)
  local f = msg.fields
  if msg.type == "pick" then
    local id = tonumber(f.id)
    if id and teamById(id) then LUI.oppNation = id end
  elseif msg.type == "start" and LUI.lobby and LUI.lobby.mode ~= "host" then
    local info = {}
    for _, k in ipairs({ "home", "away", "half", "w", "v", "s", "l" }) do info[k] = tonumber(f[k]) end
    if info.home and info.away and teamById(info.home) and teamById(info.away) and LUI.onStart then
      info.half = math.max(60, math.min(600, info.half or 120))
      LUI.onStart(info)
    end
  end
end

function LUI.update()
  local lb = LUI.lobby
  if not lb then return end
  lb:update()
  local st = lb.session.state
  if st == "connected" and not LUI.picked then LUI.picked = true; sendPick() end   -- (re)connected: share my pick
  if st ~= "connected" and st ~= "lost" then LUI.picked, LUI.oppNation = false, nil end
  if st == "connected" then
    for _ = 1, 32 do
      local msg = lb.session:receive()
      if not msg then break end
      LUI.handle(msg)
    end
  end
end

function LUI.close()
  if LUI.lobby then LUI.lobby:stop() end
end

local function screen()
  local lb = LUI.lobby
  local st = lb and lb.session.state
  if not lb or not lb.mode then return "menu" end
  if st == "connected" or st == "lost" then return "lobby" end
  if st == "failed" then return "failed" end
  return lb.mode
end
LUI.screen = screen

local function joinTyped()
  local lb = LUI.lobby
  local h = lb.hosts[LUI.pick]
  if LUI.ip ~= "" then lb:join(LUI.ip) elseif h then lb:join(h.ip, h.port) end
end

function LUI.key(k)
  local lb, sc = LUI.lobby, screen()
  if sc == "menu" then
    if k == "escape" then return "back" end
    if k == "up" or k == "down" or k == "left" or k == "right" then LUI.sel = 3 - LUI.sel
    elseif k == "return" or k == "kpenter" or k == "space" then
      if LUI.sel == 1 then lb:host() else LUI.ip, LUI.pick = "", 1; lb:browse() end
    end
  elseif sc == "failed" then
    if k == "escape" then lb:stop()
    elseif k == "return" or k == "kpenter" or k == "r" then lb:retry() end
  elseif sc == "lobby" then
    if k == "escape" then lb:stop()
    elseif k == "left" or k == "right" then
      LUI.myNation = LUI.myNation + ((k == "right") and 1 or -1); sendPick()
    elseif k == "return" or k == "kpenter" or k == "space" then LUI.start() end
  elseif sc == "host" then
    if k == "escape" then lb:stop() end
  elseif sc == "join" then
    local ch = k:match("^kp(%d)$") or k:match("^(%d)$") or ((k == "." or k == "kp.") and ".")
    if k == "escape" then lb:stop()
    elseif lb.session.state == "connecting" then return nil
    elseif ch then if #LUI.ip < 15 then LUI.ip = LUI.ip .. ch end
    elseif k == "backspace" then LUI.ip = LUI.ip:sub(1, -2)
    elseif k == "up" then LUI.pick = math.max(1, LUI.pick - 1); LUI.ip = ""
    elseif k == "down" then LUI.pick = math.min(math.max(1, #lb.hosts), LUI.pick + 1); LUI.ip = ""
    elseif k == "return" or k == "kpenter" then joinTyped() end
  end
  return nil
end

local function drawMenu()
  local top = UI.header("MULTIPLAYER  ·  LOCAL WI-FI OR HOTSPOT", "REGIONAL PVP", {
    icon = "pvp", accent = T.mode.pvp, rightPill = "1V1 LOCAL NETWORK",
  })
  local pad = T.padX
  local bottom = UI.contentBottom()
  local bodyH = bottom - top

  local leftW = 680
  local items = {
    { title = "HOST MATCH", sub = "Open a local match room and wait for another player on the same Wi-Fi or phone hotspot.", icon = "facilities", acc = C.greenHi },
    { title = "JOIN MATCH", sub = "Discover nearby hosts automatically or type the host's IPv4 address directly.", icon = "recruitment", acc = T.mode.pvp },
  }
  local ch = math.floor((bodyH - 20) / 2)
  for i, it in ipairs(items) do
    local y = top + (i - 1) * (ch + 20)
    local act = (LUI.sel == i)
    UI.panel(pad, y, leftW, ch, {
      fill = act and C.cardHover or C.card, border = act and C.gold or C.lineHi, accent = it.acc, focus = act, radius = 16, spine = "left",
    })
    Icons.badge(it.icon, pad + 26, y + math.floor((ch - 60) / 2), 60, it.acc, { radius = 14, iconSize = 48 })
    Typo.draw(it.title, pad + 106, y + 36, "h1", act and C.goldHi or C.text, { bold = true })
    Typo.wrap(it.sub, pad + 106, y + 74, leftW - 140, "body", C.text2, { maxLines = 3 })
    UI.button("lan_m" .. i, pad + leftW - 180, y + ch - 58, 154, 40, i == 1 and "HOST ROOM" or "FIND MATCH",
      function() LUI.sel = i; LUI.key("return") end, { style = i == 1 and "primary" or "secondary", focused = act })
  end

  local rx = pad + leftW + 24
  local rw = UI.W - pad - rx
  UI.panel(rx, top, rw, bodyH, {
    fill = C.card, border = C.lineHi, title = "HOW LOCAL PVP WORKS", icon = "pvp", accent = T.mode.pvp, radius = 16,
  })
  local steps = {
    { "1. CONNECT TO SAME NETWORK", "Join the same Wi-Fi router, or enable a phone hotspot and connect the second device." },
    { "2. HOST OR JOIN", "One player opens a room via HOST MATCH; the other joins automatically or enters the IP." },
    { "3. ZERO INTERNET NEEDED", "Low-latency peer-to-peer local network play over UDP port " .. P.PORT .. "." },
  }
  local sy = top + 64
  for _, s in ipairs(steps) do
    Typo.draw(s[1], rx + 24, sy, "label", T.mode.pvp, { bold = true })
    Typo.wrap(s[2], rx + 24, sy + 22, rw - 48, "body", C.text2, { maxLines = 3 })
    sy = sy + 104
  end

  UI.footer(
    { { "UP/DN", "CHOOSE" }, { "ENTER", "OPEN" }, { "ESC", "BACK" } },
    { "MENU", function() love.keypressed("escape") end },
    { "OPEN", function() love.keypressed("return") end }
  )
end

local function drawHost(t)
  local lb = LUI.lobby
  local top = UI.header("REGIONAL PVP  ·  HOSTING ROOM", "WAITING FOR OPPONENT" .. dots(t), {
    icon = "pvp", accent = C.greenHi, rightPill = "YOU: " .. lb.session.name,
  })
  local pad = T.padX
  local bottom = UI.contentBottom()
  local bodyH = bottom - top
  local cw = math.floor((UI.W - pad * 2 - 24) / 2)

  UI.panel(pad, top, cw, bodyH, { fill = C.card, border = C.greenHi, accent = C.greenHi, title = "YOUR NETWORK ADDRESS", icon = "pvp", radius = 16 })
  if #lb.ips == 0 then
    Typo.draw("NO WI-FI ADDRESS FOUND", pad + 24, top + 74, "h2", C.redHi, { bold = true })
    Typo.wrap("Connect to a Wi-Fi network or turn on a mobile hotspot, then reopen Host Match.", pad + 24, top + 112, cw - 48, "body", C.text2)
  else
    Typo.draw("SHARE THIS IP WITH YOUR OPPONENT", pad + 24, top + 68, "label", C.text2)
    for i, ip in ipairs(lb.ips) do
      if i > 3 then break end
      local iy = top + 102 + (i - 1) * 56
      if lg then UI.set(C.base, 0.8); lg.rectangle("fill", pad + 24, iy, cw - 48, 46, 10, 10) end
      Typo.draw(ip, pad + 40, iy + 10, "numLg", C.goldHi, { bold = true })
    end
    Typo.draw("UDP PORT " .. P.PORT .. "  ·  BROADCASTING ON LAN", pad + 24, top + bodyH - 46, "micro", C.greenHi)
  end

  UI.panel(pad + cw + 24, top, cw, bodyH, { fill = C.card, border = C.lineHi, title = "CONNECTION STATUS", icon = "fixtures", accent = T.mode.pvp, radius = 16 })
  local pulse = 0.5 + 0.5 * math.sin((t or Anim.time()) * 3.5)
  if lg then
    local rcx, rcy = pad + cw + 24 + cw / 2, top + 180
    UI.set(T.mode.pvp, 0.14 + 0.16 * pulse); lg.circle("fill", rcx, rcy, 54 + pulse * 14)
    UI.set(T.mode.pvp, 0.65); lg.circle("line", rcx, rcy, 54 + pulse * 14)
    Icons.draw("pvp", rcx, rcy, 48, { tint = T.mode.pvp, centered = true })
  end
  Typo.draw("LISTENING FOR PLAYER" .. dots(t), pad + cw + 24, top + 272, "h2", C.text, { align = "center", w = cw, bold = true })
  Typo.draw("Your opponent can join from Join Match on the same network.", pad + cw + 48, top + 308, "body", C.text2, { align = "center", w = cw - 96 })

  UI.footer({ { "ESC", "CANCEL" } }, { "CANCEL", function() lb:stop() end })
end

local function drawJoin(t)
  local lb = LUI.lobby
  local connecting = (lb.session.state == "connecting")
  local top = UI.header("REGIONAL PVP  ·  FIND LOCAL HOST", connecting and ("CONNECTING" .. dots(t)) or "JOIN MATCH", {
    icon = "pvp", accent = T.mode.pvp, rightPill = #lb.hosts .. " HOSTS FOUND",
  })
  local pad = T.padX
  local bottom = UI.contentBottom()
  local bodyH = bottom - top
  local leftW = 640
  local rx = pad + leftW + 24
  local rw = UI.W - pad - rx

  -- Left: Discovered Hosts
  UI.panel(pad, top, leftW, bodyH, { fill = C.card, border = C.lineHi, title = "NEARBY HOSTS ON THIS NETWORK", icon = "recruitment", accent = T.mode.pvp, radius = 16 })
  if #lb.hosts == 0 then
    Typo.draw("SCANNING LOCAL NETWORK" .. dots(t), pad, top + 140, "h2", C.text2, { align = "center", w = leftW })
    Typo.draw("Make sure the host is open on the same Wi-Fi, or type their IP on the right.", pad + 40, top + 180, "body", C.muted, { align = "center", w = leftW - 80 })
  else
    for i, h in ipairs(lb.hosts) do
      if i > 6 then break end
      local y = top + 56 + (i - 1) * 58
      local act = (LUI.ip == "" and LUI.pick == i)
      UI.panel(pad + 18, y, leftW - 36, 50, {
        fill = act and C.cardHover or C.base, border = act and C.gold or C.line, accent = T.mode.pvp, focus = act, radius = 10, spine = "left",
      })
      Typo.draw(h.name or "HOST", pad + 36, y + 14, "h3", act and C.goldHi or C.text, { bold = true })
      Typo.draw(h.ip, pad + leftW - 220, y + 15, "numSm", C.cyan, { align = "right", w = 180 })
      MenuUI.register("lan_h" .. i, pad + 18, y, leftW - 36, 50, function() LUI.pick, LUI.ip = i, ""; lb:join(h.ip, h.port) end)
    end
  end

  -- Right: Direct IP Input + Touch Keypad
  UI.panel(rx, top, rw, bodyH, { fill = C.card, border = T.mode.pvp, accent = T.mode.pvp, title = "DIRECT IP ADDRESS", icon = "controls", radius = 16 })
  if lg then
    UI.set(C.base, 0.9); lg.rectangle("fill", rx + 20, top + 56, rw - 40, 48, 10, 10)
    UI.set(LUI.ip ~= "" and C.gold or C.lineHi); lg.rectangle("line", rx + 20.5, top + 56.5, rw - 41, 47, 10, 10)
  end
  Typo.draw(LUI.ip ~= "" and LUI.ip or "TYPE IP (E.G. 192.168.1.5)", rx + 34, top + 68, "h3", LUI.ip ~= "" and C.goldHi or C.muted)

  local keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "DEL" }
  local kw = math.floor((rw - 40 - 20) / 3)
  local kh = 52
  for i, k in ipairs(keys) do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    local kx = rx + 20 + col * (kw + 10)
    local ky = top + 122 + row * (kh + 10)
    UI.button("lan_k" .. k, kx, ky, kw, kh, k, function()
      if k == "DEL" then LUI.key("backspace") else LUI.key(k) end
    end, { style = k == "DEL" and "back" or "default" })
  end

  local canJoin = (not connecting) and (LUI.ip ~= "" or #lb.hosts > 0)
  UI.button("lan_connect", rx + 20, top + bodyH - 58, rw - 40, 44, connecting and "CONNECTING..." or "JOIN HOST",
    joinTyped, { style = "primary", enabled = canJoin, icon = "play" })

  UI.footer(
    { { "UP/DN", "PICK HOST" }, { "0-9 / .", "TYPE IP" }, { "ENTER", "JOIN" }, { "ESC", "BACK" } },
    { "BACK", function() lb:stop() end },
    { "JOIN", joinTyped, canJoin }
  )
end

local function drawSide(x, y, w, h, title, name, team, accent, mine, note)
  UI.panel(x, y, w, h, { title = title, accent = accent, focus = mine })
  Typo.draw(name or "-", x + 20, y + 44, "label", T.pal.mutedBlue, { fit = true, w = w - 40 })
  if team then
    if lg then Nations.drawFlag(team, x + 20, y + 80, 96, 64) end
    Typo.draw(team.name, x + 136, y + 84, "h2", T.pal.white, { fit = true, w = w - 236 })
    Typo.draw(team.short or "", x + 136, y + 110, "label", T.pal.mutedBlue)
    if team.ratings and team.ratings.ovr then UI.ratingBadge(x + w - 76, y + 80, team.ratings.ovr, 56) end
  else
    Typo.draw("PICKING" .. dots(), x + 20, y + 100, "h2", T.pal.mutedBlue)
  end
  if mine then
    UI.button("lan_prev", x + 20, y + h - 64, 64, 44, "<", function() LUI.key("left") end)
    UI.button("lan_next", x + w - 84, y + h - 64, 64, 44, ">", function() LUI.key("right") end)
    Typo.draw("CHANGE NATION", x + 84, y + h - 50, "label", T.pal.mutedBlue, { align = "center", w = w - 168 })
  elseif note then
    Typo.draw(note, x + 20, y + h - 50, "label", T.pal.mutedBlue, { fit = true, w = w - 40 })
  end
end

local function drawLobby(t)
  local lb = LUI.lobby
  local s = lb.session
  local lost = (s.state == "lost")
  local host = (lb.mode == "host")
  local pill = lost and ("RECONNECTING " .. math.ceil(s:secondsLeft() or 0) .. "S")
    or (s.rtt and (math.floor(s.rtt * 1000 + 0.5) .. " MS") or "CONNECTED")
  local top = UI.header("LOCAL PVP  ·  LOBBY", lost and ("RECONNECTING" .. dots(t)) or "PICK YOUR NATION", {
    accent = lost and C.amber or T.mode.pvp, rightPill = pill,
  })
  local pad = T.padX
  local cw = math.floor((UI.W - pad * 2 - 24) / 2)
  local ph = 260
  drawSide(pad, top + 10, cw, ph, host and "YOU - HOME" or "YOU - AWAY", s.name, myTeam(), C.gold, true)
  drawSide(pad + cw + 24, top + 10, cw, ph, host and "OPPONENT - AWAY" or "OPPONENT - HOME", s.opponent,
    LUI.oppNation and teamById(LUI.oppNation), lost and C.redHi or T.mode.pvp, false,
    lost and "CONNECTION INTERRUPTED" or nil)
  local msg
  if lost then msg = "WAITING FOR THE OTHER DEVICE TO RECONNECT"
  elseif host then msg = LUI.oppNation and "BOTH READY - YOU START THE MATCH" or "WAITING FOR YOUR OPPONENT TO PICK"
  else msg = "THE HOST STARTS THE MATCH" end
  Typo.draw(msg, pad, top + ph + 40, "label", T.pal.cream, { align = "center", w = UI.W - pad * 2 })
  Typo.draw("2 MIN HALVES  ·  DRAWS ALLOWED  ·  HOST RUNS THE MATCH", pad, top + ph + 64, "micro", T.pal.mutedBlue,
    { align = "center", w = UI.W - pad * 2 })

  UI.footer({ { "L/R", "NATION" }, { "ENTER", "START" }, { "ESC", "LEAVE" } }, { "LEAVE", function() lb:stop() end },
    host and { "START MATCH", function() LUI.start() end, LUI.oppNation ~= nil and not lost } or nil)
end

local function drawFailed()
  local lb = LUI.lobby
  local top = UI.header("REGIONAL PVP  ·  CONNECTION", "CONNECTION FAILED", {
    icon = "redcard", accent = C.redHi,
  })
  local pad = T.padX
  local msg = REASON[lb.session.reason] or tostring(lb.session.reason or "Unknown connection error.")
  UI.panel(pad + 180, top + 70, UI.W - pad * 2 - 360, 220, { fill = C.card, border = C.redHi, accent = C.redHi, radius = 16 })
  Icons.draw("redcard", UI.W / 2 - 24, top + 98, 48, { tint = C.redHi })
  Typo.draw("UNABLE TO CONNECT", pad, top + 158, "h2", C.redHi, { align = "center", w = UI.W - pad * 2, bold = true })
  Typo.wrap(msg, pad + 220, top + 196, UI.W - pad * 2 - 440, "body", C.text, { align = "center", maxLines = 3 })

  UI.footer(
    { { "ENTER / R", "RETRY" }, { "ESC", "BACK" } },
    { "BACK", function() lb:stop() end },
    { "RETRY", function() lb:retry() end }
  )
end

function LUI.draw(t)
  Anim.enterScreen("lan_" .. screen())
  UI.background("pvp", T.mode.pvp, { dark = 0.84, atmosphere = 0.9 })
  local sc = screen()
  if sc == "menu" then drawMenu()
  elseif sc == "host" then drawHost(t)
  elseif sc == "join" then drawJoin(t)
  elseif sc == "lobby" then drawLobby(t)
  else drawFailed() end
end

return LUI
