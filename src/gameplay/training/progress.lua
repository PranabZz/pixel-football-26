-- Training progress: lessons completed, skill-game bests/medals/times, drill counts, accuracy totals.
-- Saved to its own file in the LÖVE save folder (never the player DB or competition saves).
-- Pure Lua: file access goes through love.filesystem only when LÖVE is present; headless = in memory.
local P = {}
P.FILE = "training_progress.lua"

local mem = nil

function P.new()
  return { version = 2, completed = {}, games = {}, drills = {},
           stats = { passAtt = 0, passComp = 0, shots = 0, onTarget = 0, goals = 0 } }
end

-- Fill missing fields (also upgrades the v1 file, which only had `completed`).
function P.normalize(t)
  local n = P.new()
  if type(t) ~= "table" then return n end
  for k, v in pairs(n) do if type(t[k]) ~= type(v) then t[k] = v end end
  for k, v in pairs(n.stats) do if type(t.stats[k]) ~= "number" then t.stats[k] = v end end
  t.version = 2
  return t
end

local function ser(v, ind)
  local tv = type(v)
  if tv == "number" then return (v == math.floor(v)) and string.format("%d", v) or string.format("%.3f", v) end
  if tv == "boolean" then return tostring(v) end
  if tv == "string" then return string.format("%q", v) end
  if tv ~= "table" then return "nil" end
  local keys = {}
  for k in pairs(v) do if type(k) == "string" then keys[#keys + 1] = k end end
  table.sort(keys)
  local out = { "{\n" }
  for _, k in ipairs(keys) do
    out[#out + 1] = string.format("%s  [%q] = %s,\n", ind, k, ser(v[k], ind .. "  "))
  end
  out[#out + 1] = ind .. "}"
  return table.concat(out)
end
function P.serialize(t) return "return " .. ser(t, "") .. "\n" end

function P.load()
  local fs = love and love.filesystem
  if fs and fs.getInfo and fs.getInfo(P.FILE) then
    local ok, chunk = pcall(fs.load, P.FILE)
    if ok and chunk then
      local ok2, data = pcall(chunk)
      if ok2 and type(data) == "table" then mem = P.normalize(data); return mem end
    end
  end
  mem = mem or P.new()
  return mem
end

function P.save(t)
  mem = P.normalize(t or mem)
  local fs = love and love.filesystem
  if fs and fs.write then pcall(fs.write, P.FILE, P.serialize(mem)) end
  return true
end

-- Record a finished skill game. Returns true if it is a new best score.
function P.recordGame(t, id, score, medal, timeTaken)
  local g = t.games[id] or { best = 0, plays = 0 }
  t.games[id] = g
  g.plays = g.plays + 1
  local rank = { bronze = 1, silver = 2, gold = 3 }
  if medal and (rank[medal] or 0) > (rank[g.medal] or 0) then g.medal = medal end
  if timeTaken and (not g.bestTime or timeTaken < g.bestTime) then g.bestTime = timeTaken end
  local newBest = score > (g.best or 0)
  if newBest then g.best = score end
  return newBest
end

function P.recordDrill(t, id, success)
  local d = t.drills[id] or { att = 0, succ = 0 }
  t.drills[id] = d
  d.att = d.att + 1
  if success then d.succ = d.succ + 1 end
end

function P.medalCount(t)
  local n = 0
  for _, g in pairs(t.games) do if g.medal then n = n + 1 end end
  return n
end

return P
