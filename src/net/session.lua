-- net/session.lua — One Local Wi-Fi PvP link over ENet (bundled with LÖVE): host or client, a version
-- handshake, heartbeat ping, timeouts, and reconnect within P.RECONNECT_WINDOW using a session token.
-- No love.*: enet + clock are injectable, so tests drive it with an in-memory fake network.
--
-- state: idle | hosting (waiting for a player) | connecting | connected | lost (reconnecting) | failed
-- reason (set on failed / after an opponent leaves): port, network, address, timeout, unreachable,
--   version, full, lost, left
local P = require("src.net.protocol")

local S = {}
S.__index = S

function S.new(opts)
  opts = opts or {}
  local self = setmetatable({
    enet = opts.enet, clock = opts.clock, name = (opts.name or "PLAYER"):sub(1, 16),
    state = "idle", inbox = {}, version = opts.version or P.VERSION,
  }, S)
  self.enet = self.enet or require("enet")
  self.clock = self.clock or require("socket").gettime
  return self
end

function S:now() return self.clock() end

local function try(fn, ...) local ok, a = pcall(fn, ...); if ok then return a end end

function S:fail(reason)
  self:dropPeer()
  if self.h and self.role == "client" then try(self.h.destroy, self.h); self.h = nil end
  self.state, self.reason = "failed", reason
  return false
end

function S:dropPeer()
  if self.peer then try(self.peer.disconnect, self.peer); self.peer = nil end
end

function S:raw(peer, t, fields, unreliable)
  -- reliable traffic on channel 0, unreliable (pings, snapshots) on channel 1 so it never waits behind it
  if peer then try(peer.send, peer, P.encode(t, fields), unreliable and 1 or 0, unreliable and "unreliable" or "reliable") end
end

---------------------------------------------------------------- start
function S:host(port)
  self:close()
  self.role, self.port, self.reason, self.opponent, self.peerToken = "host", port or P.PORT, nil, nil, nil
  self.h = try(self.enet.host_create, "*:" .. self.port, 4, 2)   -- 4 peers: extra joiners get a polite "full"
  if not self.h then return self:fail("port") end
  self.state = "hosting"
  return true
end

function S:join(ip, port)
  self:close()
  self.role, self.reason, self.opponent = "client", nil, nil
  if not P.validIp(ip) then return self:fail("address") end
  self.addr = ip .. ":" .. (port or P.PORT)
  self.token = tostring(math.random(100000000, 999999999))   -- proves "same player" when reconnecting
  self.h = try(self.enet.host_create)
  if not self.h then return self:fail("network") end
  self.state = "connecting"
  return self:dial()
end

function S:dial()
  self.peer = try(self.h.connect, self.h, self.addr, 2)
  self.dialT = self:now()
  if not self.peer then return self:fail("address") end
  return true
end

---------------------------------------------------------------- traffic
function S:connected(peer, opponent, now)
  self.peer, self.opponent, self.state, self.reason = peer, opponent, "connected", nil
  self.lastHeard, self.lastPing, self.since = now, now - P.PING_EVERY, self.since or now
end

function S:lose(now)
  self.peer = nil
  self.state, self.lostT, self.dialT = "lost", now, now
end

function S:onEvent(ev, now)
  local partner = (ev.peer == self.peer)
  if ev.type == "connect" then
    if self.role == "client" and partner then self:raw(ev.peer, "hello", { v = self.version, name = self.name, token = self.token }) end
  elseif ev.type == "disconnect" then
    if not partner then return end
    if self.state == "connected" then self:lose(now)
    elseif self.state == "connecting" then self.peer = nil; self:fail("unreachable")
    elseif self.state == "lost" then self.peer = nil end
  elseif ev.type == "receive" then
    local t, f = P.decode(ev.data)
    if not t then return end
    if self.role == "host" and t == "hello" then return self:onHello(ev.peer, f, now) end
    if not partner then return end
    self.lastHeard = now
    if t == "welcome" and self.role == "client" then self:connected(ev.peer, f.name, now)
    elseif t == "reject" then self.peer = nil; try(ev.peer.disconnect, ev.peer); self:fail(f.reason or "full")
    elseif t == "ping" then self:raw(ev.peer, "pong", { t = f.t }, true)
    elseif t == "pong" then local t0 = tonumber(f.t); if t0 then self.rtt = math.max(0, now - t0) end
    elseif t == "bye" then self:onBye()
    elseif self.state == "connected" then self.inbox[#self.inbox + 1] = { type = t, fields = f } end
  end
end

function S:onHello(peer, f, now)
  local function reject(reason) self:raw(peer, "reject", { reason = reason }); try(peer.disconnect_later, peer) end
  if tonumber(f.v) ~= self.version then return reject("version") end
  if self.state == "hosting" or (self.state == "lost" and f.token == self.peerToken) then
    self.peerToken = f.token
    if self.state == "hosting" then self.since = nil end
    self:connected(peer, (f.name or "PLAYER"):sub(1, 16), now)
    self:raw(peer, "welcome", { v = self.version, name = self.name })
  else
    reject("full")
  end
end

-- The partner left on purpose: host reopens the slot, client stops.
function S:onBye()
  self:dropPeer()
  if self.role == "host" then self.state, self.reason, self.opponent, self.peerToken = "hosting", "left", nil, nil
  else self:fail("left") end
end

function S:update()
  if not self.h then return end
  local now = self:now()
  for _ = 1, 64 do
    local ev = try(self.h.service, self.h, 0)
    if not ev then break end
    self:onEvent(ev, now)
    if not self.h then return end
  end
  if self.state == "connecting" and now - self.dialT > P.CONNECT_TIMEOUT then
    self:fail("timeout")
  elseif self.state == "connected" then
    if now - self.lastHeard > P.TIMEOUT then self:dropPeer(); self:lose(now)
    elseif now - self.lastPing >= P.PING_EVERY then self.lastPing = now; self:raw(self.peer, "ping", { t = now }, true) end
  elseif self.state == "lost" then
    if now - self.lostT > P.RECONNECT_WINDOW then
      if self.role == "host" then self.state, self.reason, self.opponent, self.peerToken = "hosting", "lost", nil, nil
      else self:fail("lost") end
    elseif self.role == "client" and now - self.dialT >= P.RETRY_EVERY then
      self:dropPeer(); self:dial()
    end
  end
  if self.h then try(self.h.flush, self.h) end
end

---------------------------------------------------------------- app API
function S:send(t, fields, unreliable)
  if self.state ~= "connected" or not P.TYPES[t] then return false end
  self:raw(self.peer, t, fields, unreliable)
  return true
end

function S:receive() return table.remove(self.inbox, 1) end

function S:secondsLeft()   -- reconnect countdown while lost
  return self.state == "lost" and math.max(0, math.ceil(P.RECONNECT_WINDOW - (self:now() - self.lostT))) or nil
end

-- Leave on purpose (tells the partner) and release the port.
function S:close()
  if self.peer and self.state == "connected" then self:raw(self.peer, "bye", {}) end
  self:dropPeer()
  if self.h then try(self.h.flush, self.h); try(self.h.destroy, self.h); self.h = nil end
  self.state, self.inbox, self.rtt, self.since = "idle", {}, nil, nil
end

return S
