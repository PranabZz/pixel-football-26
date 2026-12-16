-- Local Wi-Fi PvP (connection milestone): wire format, discovery, and the session state machine
-- (handshake, version / full rejects, timeouts, link loss + reconnect, deliberate leave) over a fake
-- in-memory ENet network. Real ENet is exercised in the LÖVE capture run, not here.
return function(check)
  local P = require("src.net.protocol")
  local D = require("src.net.discovery")
  local Session = require("src.net.session")

  -- fake ENet: hosts by "ip:port"; peers come in linked pairs; net.down drops all traffic silently
  local function fakeNet()
    local net = { hosts = {}, down = false, nextPort = 50000 }
    local function push(h, ev) if h and not h.dead then h.queue[#h.queue + 1] = ev end end
    local Peer = {}
    Peer.__index = Peer
    function Peer:send(data) if not net.down and not self.closed then push(self.other.host, { type = "receive", peer = self.other, data = data }) end end
    function Peer:disconnect()
      if self.closed then return end
      self.closed = true
      if not net.down and not self.other.closed then push(self.other.host, { type = "disconnect", peer = self.other }) end
    end
    Peer.disconnect_later = Peer.disconnect
    local Host = {}
    Host.__index = Host
    function Host:service() return table.remove(self.queue, 1) end
    function Host:flush() end
    function Host:destroy()
      for _, p in ipairs(self.peers) do p:disconnect() end
      self.dead = true; net.hosts[self.addr] = nil
    end
    function Host:connect(addr)
      local a = setmetatable({ host = self }, Peer)
      self.peers[#self.peers + 1] = a
      local target = net.hosts[addr]
      if target and not net.down then
        local b = setmetatable({ host = target, other = a }, Peer)
        a.other = b
        target.peers[#target.peers + 1] = b
        push(self, { type = "connect", peer = a }); push(target, { type = "connect", peer = b })
      else
        a.other = setmetatable({ host = nil, closed = true }, Peer)
      end
      return a
    end
    net.enet = {
      host_create = function(addr)
        if addr then
          addr = addr:gsub("^%*", "127.0.0.1")
          if net.hosts[addr] then return nil end
        else
          net.nextPort = net.nextPort + 1; addr = "127.0.0.1:" .. net.nextPort
        end
        local h = setmetatable({ addr = addr, queue = {}, peers = {} }, Host)
        net.hosts[addr] = h
        return h
      end,
    }
    return net
  end

  local T = 0
  local clock = function() return T end
  local function run(sessions, secs)
    local steps = math.floor(secs / 0.05 + 0.5)
    for _ = 1, steps do T = T + 0.05; for _, s in ipairs(sessions) do s:update() end end
  end

  -- 1. wire format: escaping round trip; unknown / malformed / oversized rejected; IPv4 check
  local enc = P.encode("chat", { text = "a|b=c%d\nos.exit()", n = 5 })
  local t, f = P.decode(enc)
  check("lan/protocol: escaped round trip, junk rejected, IPv4 only",
    t == "chat" and f.text == "a|b=c%d\nos.exit()" and f.n == "5"
    and P.decode("evil|x=1") == nil and P.decode("chat|novalue") == nil and P.decode(("x"):rep(2000)) == nil
    and P.decode(nil) == nil and P.validIp("192.168.43.1") and not P.validIp("300.1.1.1")
    and not P.validIp("example.com") and not P.validIp("1.2.3"))

  -- 2. discovery: answers only real queries; reply parsing; broadcast + sweep targets; private ranges
  local reply = D.answer(P.encode("find", { g = P.GAME, v = P.VERSION }), { name = "ANDROID-7F", port = P.PORT })
  local h = D.parseReply(reply, "192.168.43.1")
  local sw = D.sweep("192.168.43.17")
  local bc = D.broadcasts({ "192.168.43.17", "10.0.0.5" })
  check("lan/discovery: replies to queries only, parses hosts, sweeps the /24, knows private ranges",
    D.answer("find|g=OTHER", {}) == nil and D.answer("garbage", {}) == nil
    and h and h.ip == "192.168.43.1" and h.port == P.PORT and h.name == "ANDROID-7F" and h.compatible
    and D.parseReply(reply, "not-an-ip") == nil and #sw == 254 and sw[1] == "192.168.43.1"
    and bc[1] == "255.255.255.255" and bc[3] == "192.168.43.255" and bc[4] == "10.0.0.255"
    and D.isPrivate("172.20.10.2") and D.isPrivate("10.1.2.3") and not D.isPrivate("8.8.8.8")
    and not D.isPrivate("172.32.0.1"))

  -- 3. handshake, names, app message, ping
  local net = fakeNet()
  local host = Session.new({ enet = net.enet, clock = clock, name = "HOSTY" })
  local cli = Session.new({ enet = net.enet, clock = clock, name = "JOINY" })
  host:host(); cli:join("127.0.0.1")
  run({ host, cli }, 1.5)
  cli:send("chat", { text = "hi" })
  run({ host, cli }, 0.2)
  local msg = host:receive()
  check("lan/session: host + join connect, exchange names, deliver messages, measure ping",
    host.state == "connected" and cli.state == "connected" and host.opponent == "JOINY" and cli.opponent == "HOSTY"
    and msg and msg.type == "chat" and msg.fields.text == "hi" and cli.rtt ~= nil and host.rtt ~= nil
    and not cli:send("evil", {}))

  -- 4. a third device gets "full"; a different version gets "version"; first link survives
  local third = Session.new({ enet = net.enet, clock = clock, name = "THIRD" })
  third:join("127.0.0.1")
  run({ host, cli, third }, 0.5)
  local fourth = Session.new({ enet = net.enet, clock = clock, version = P.VERSION + 1 })
  fourth:join("127.0.0.1")
  run({ host, cli, fourth }, 0.5)
  check("lan/session: extra player refused as full, wrong version refused, first link stays up",
    third.state == "failed" and third.reason == "full" and fourth.state == "failed" and fourth.reason == "version"
    and host.state == "connected" and cli.state == "connected")

  -- 5. link drop (Wi-Fi blip): both detect loss, client redials, same token resumes the match
  net.down = true
  run({ host, cli }, P.TIMEOUT + 0.5)
  local lostBoth = host.state == "lost" and cli.state == "lost" and cli:secondsLeft() > 0
  net.down = false
  run({ host, cli }, P.RETRY_EVERY + 1)
  check("lan/session: Wi-Fi drop -> both 'lost', client reconnects with its token, link resumes",
    lostBoth and host.state == "connected" and cli.state == "connected" and host.opponent == "JOINY")

  -- 6. drop longer than the reconnect window: client gives up, host reopens the slot
  net.down = true
  run({ host, cli }, P.TIMEOUT + P.RECONNECT_WINDOW + 1)
  net.down = false
  check("lan/session: no return within the window -> client failed 'lost', host waiting again",
    cli.state == "failed" and cli.reason == "lost" and host.state == "hosting")

  -- 7. deliberate leave, connect timeout, port busy, bad address
  local c2 = Session.new({ enet = net.enet, clock = clock, name = "C2" })
  c2:join("127.0.0.1"); run({ host, c2 }, 0.5)
  local wasUp = host.state == "connected"
  c2:close(); run({ host }, 0.2)
  local nobody = Session.new({ enet = net.enet, clock = clock })
  nobody:join("192.168.1.99"); run({ nobody }, P.CONNECT_TIMEOUT + 0.5)
  local busy = Session.new({ enet = net.enet, clock = clock })
  busy:host()
  local bad = Session.new({ enet = net.enet, clock = clock })
  bad:join("my-phone")
  host:close()
  local freed = Session.new({ enet = net.enet, clock = clock })
  check("lan/session: leave reopens host slot; no host -> timeout; busy port; bad address; close frees port",
    wasUp and host.state == "idle" and nobody.state == "failed" and nobody.reason == "timeout"
    and busy.state == "failed" and busy.reason == "port" and bad.state == "failed" and bad.reason == "address"
    and freed:host())
end
