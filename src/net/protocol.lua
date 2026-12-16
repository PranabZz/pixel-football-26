-- net/protocol.lua — Local Wi-Fi PvP: constants + wire format. A message is one short text line
-- "type|key=value|key=value" (values %XX-escaped). Received data is only pattern-matched, never executed.
local P = {}

P.GAME = "PXC8"
P.VERSION = 2             -- bump when the message set changes; peers with a different version are refused
P.PORT = 27960            -- ENet game port (host)
P.DISCOVERY_PORT = 27961  -- UDP "who is hosting?" port
P.MAX_LEN = 4096          -- a match snapshot is ~1.6 KB
P.TIMEOUT = 6             -- seconds without any message from the partner -> link lost
P.CONNECT_TIMEOUT = 6     -- seconds for the first connection + handshake
P.RECONNECT_WINDOW = 20   -- seconds a lost partner may come back (same token) before the slot reopens
P.RETRY_EVERY = 2         -- client re-dial interval while lost
P.PING_EVERY = 1

-- Message types the session accepts. Lobby: pick (my nation), start (host -> joiner: teams + venue).
-- Match: ready (joiner loaded), input (joiner -> host), snap (host -> joiner state), leave (back to lobby).
P.TYPES = { hello = true, welcome = true, reject = true, ping = true, pong = true, bye = true, chat = true,
  pick = true, start = true, ready = true, input = true, snap = true, leave = true }

local function esc(s) return (tostring(s):gsub("[%%|=\r\n]", function(c) return ("%%%02X"):format(c:byte()) end)) end
local function unesc(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end

function P.encode(t, fields)
  local keys, parts = {}, { t }
  for k in pairs(fields or {}) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do parts[#parts + 1] = esc(k) .. "=" .. esc(fields[k]) end
  return table.concat(parts, "|")
end

-- Returns type, fields (all values strings) or nil for anything malformed / unknown / oversized.
function P.decode(s, types)
  if type(s) ~= "string" or #s == 0 or #s > P.MAX_LEN then return nil end
  local t, rest = s:match("^([%a_]+)(.*)$")
  if not t or not (types or P.TYPES)[t] then return nil end
  local f, n = {}, 0
  for kv in rest:gmatch("|([^|]*)") do
    local k, v = kv:match("^([^=]+)=(.*)$")
    if not k then return nil end
    n = n + 1
    if n > 32 then return nil end
    f[unesc(k)] = unesc(v)
  end
  return t, f
end

-- Dotted IPv4 only (no hostnames: resolving one would block the frame).
function P.validIp(ip)
  local a, b, c, d = tostring(ip or ""):match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
  if not a then return false end
  for _, x in ipairs({ a, b, c, d }) do if tonumber(x) > 255 then return false end end
  return true
end

return P
