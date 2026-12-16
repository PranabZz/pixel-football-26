-- net/lobby.lua — Local Wi-Fi PvP lobby: host (session + discovery responder) or browse/join
-- (discovery scanner + session). No love.*; socket/enet/clock injectable. The UI reads it, never the reverse.
local P = require("src.net.protocol")
local D = require("src.net.discovery")
local Session = require("src.net.session")

local L = {}
L.__index = L

function L.new(opts)
  opts = opts or {}
  local self = setmetatable({ mode = nil, hosts = {}, ips = {} }, L)
  self.socket = opts.socket or require("socket")
  self.clock = opts.clock or self.socket.gettime
  self.session = Session.new({ enet = opts.enet, clock = self.clock, name = opts.name })
  return self
end

function L:refreshAddresses() self.ips = D.localAddresses(self.socket); return self.ips end

function L:host()
  self:stop()
  self.mode = "host"
  self:refreshAddresses()
  if not self.session:host() then return false end
  self.responder = D.newResponder(self.socket, { name = self.session.name, port = self.session.port })
  self.discoverable = self.responder ~= nil   -- false: discovery port busy; joining by IP still works
  return true
end

function L:browse()
  self:stop()
  self.mode, self.hosts = "join", {}
  self:refreshAddresses()
  self.scanner = D.newScanner(self.socket)
  self.nextScan, self.nextSweep = 0, 0
end

function L:join(ip, port)
  self.lastIp, self.lastPort = ip, port
  return self.session:join(ip, port)
end

function L:retry()
  if self.mode == "host" then return self:host() end
  if self.lastIp then return self:join(self.lastIp, self.lastPort) end
end

function L:update()
  local now = self.clock()
  if self.responder then
    self.responder.info.busy = self.session.state ~= "hosting"
    D.pollResponder(self.responder)
  end
  if self.scanner and self.session.state ~= "connected" then
    if now >= self.nextScan then
      local sweep = now >= self.nextSweep
      D.scan(self.scanner, self.ips, sweep)
      self.nextScan = now + 1
      if sweep then self.nextSweep = now + 4 end
    end
    self.hosts = D.pollScanner(self.scanner, now)
  end
  self.session:update()
end

-- Leave everything: tells a connected partner, frees both ports.
function L:stop()
  self.session:close()
  D.close(self.responder); D.close(self.scanner)
  self.responder, self.scanner, self.mode, self.discoverable = nil, nil, nil, nil
end

return L
