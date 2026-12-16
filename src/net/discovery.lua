-- net/discovery.lua — Find LAN hosts without typing an IP. The host answers UDP "find" queries on
-- P.DISCOVERY_PORT; the joiner sends them to the broadcast addresses AND to every address of its /24
-- (unicast sweep: works when a phone/hotspot drops broadcast packets). Pure Lua over an injected
-- luasocket; replies are parsed with protocol.decode only.
local P = require("src.net.protocol")
local D = {}

local Q = { find = true, here = true }

-- IPv4 sockets: LuaSocket's "*" can bind IPv6, which then cannot send to IPv4 addresses.
local function udp4(socket) return (socket.udp4 or socket.udp)() end

function D.isPrivate(ip)
  local a, b = tostring(ip):match("^(%d+)%.(%d+)%.")
  a, b = tonumber(a), tonumber(b)
  return a == 10 or (a == 192 and b == 168) or (a == 172 and b and b >= 16 and b <= 31) or false
end

-- This device's private IPv4 addresses. Each probe picks the interface the OS would route through
-- (setpeername on UDP sends nothing). Several probes so a hotspot interface shows up next to Wi-Fi / mobile data.
D.PROBES = { "8.8.8.8", "192.168.43.2", "192.168.1.2", "192.168.0.2", "10.0.0.2", "172.20.10.2" }
function D.localAddresses(socket)
  local out, seen = {}, {}
  for _, probe in ipairs(D.PROBES) do
    local u = udp4(socket)
    if u then
      if u:setpeername(probe, 9) then
        local ip = u:getsockname()
        if ip and D.isPrivate(ip) and not seen[ip] then seen[ip] = true; out[#out + 1] = ip end
      end
      u:close()
    end
  end
  return out
end

function D.broadcasts(ips)
  local out, seen = { "255.255.255.255", "127.0.0.1" }, {}
  for _, ip in ipairs(ips) do
    local net = ip:match("^(%d+%.%d+%.%d+)%.%d+$")
    if net and not seen[net] then seen[net] = true; out[#out + 1] = net .. ".255" end
  end
  return out
end

function D.sweep(ip)
  local net, out = ip:match("^(%d+%.%d+%.%d+)%.%d+$"), {}
  if net then for i = 1, 254 do out[i] = net .. "." .. i end end
  return out
end

local function query() return P.encode("find", { g = P.GAME, v = P.VERSION }) end

-- Host side: reply text for one received datagram, or nil.
function D.answer(msg, info)
  local t, f = P.decode(msg, Q)
  if t ~= "find" or f.g ~= P.GAME then return nil end
  return P.encode("here", { g = P.GAME, v = P.VERSION, name = info.name, port = info.port, busy = info.busy and 1 or 0 })
end

-- Joiner side: host record from a reply, or nil.
function D.parseReply(msg, ip)
  local t, f = P.decode(msg, Q)
  if t ~= "here" or f.g ~= P.GAME or not P.validIp(ip) then return nil end
  local port = tonumber(f.port)
  if not port or port < 1 or port > 65535 then return nil end
  return { ip = ip, port = math.floor(port), name = (f.name or "HOST"):sub(1, 16), version = tonumber(f.v),
    compatible = tonumber(f.v) == P.VERSION, busy = f.busy == "1" }
end

local function drain(sock, fn)
  for _ = 1, 64 do
    local msg, ip, port = sock:receivefrom()
    if msg then fn(msg, ip, port)
    elseif ip == "timeout" or ip == nil then break end   -- other errors (e.g. ICMP refused on Windows): keep reading
  end
end

function D.newResponder(socket, info)
  local u = udp4(socket)
  if not u then return nil, "socket" end
  u:settimeout(0)
  local ok, err = u:setsockname("0.0.0.0", P.DISCOVERY_PORT)
  if not ok then u:close(); return nil, err end
  return { sock = u, info = info }
end

function D.pollResponder(r)
  drain(r.sock, function(msg, ip, port)
    local reply = D.answer(msg, r.info)
    if reply then r.sock:sendto(reply, ip, port) end
  end)
end

function D.newScanner(socket)
  local u = udp4(socket)
  if not u then return nil end
  u:settimeout(0)
  u:setoption("broadcast", true)
  u:setsockname("0.0.0.0", 0)
  return { sock = u, hosts = {} }
end

function D.scan(s, ips, sweep)
  local q = query()
  for _, a in ipairs(D.broadcasts(ips)) do s.sock:sendto(q, a, P.DISCOVERY_PORT) end
  if sweep then
    for _, ip in ipairs(ips) do for _, a in ipairs(D.sweep(ip)) do s.sock:sendto(q, a, P.DISCOVERY_PORT) end end
  end
end

-- Reads replies; returns hosts seen in the last 5 s, sorted by name. One entry per host name+port
-- (the same machine can answer from 127.0.0.1 and its LAN address: the LAN address wins).
function D.pollScanner(s, now)
  drain(s.sock, function(msg, ip)
    local h = D.parseReply(msg, ip)
    if h then
      local key = h.name .. ":" .. h.port
      local old = s.hosts[key]
      if not (old and ip == "127.0.0.1" and old.ip ~= "127.0.0.1") then s.hosts[key] = h end
      s.hosts[key].seen = now
    end
  end)
  local list = {}
  for key, h in pairs(s.hosts) do
    if now - h.seen > 5 then s.hosts[key] = nil else list[#list + 1] = h end
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  return list
end

function D.close(x) if x and x.sock then x.sock:close(); x.sock = nil end end

return D
