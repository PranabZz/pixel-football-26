-- data/save_file.lua — Safe read/write of one Lua-table save file in LÖVE's save folder.
-- write: keeps the previous good file as <name>.bak first, so a write cut short (app killed) never loses data.
-- read: runs the file in an empty environment (no globals, so a save cannot call os/io), falls back to .bak.
-- Pure Lua; file access is injected (`fs` = { read(name) -> string|nil, write(name, text) -> bool }),
-- defaulting to love.filesystem when LÖVE is present. Headless with no fs: read returns nil, write returns false.
local S = {}

function S.loveFs()
  local lf = love and love.filesystem
  if not (lf and lf.read and lf.write) then return nil end
  return {
    read = function(name) if lf.getInfo(name) then return lf.read(name) end end,
    write = function(name, text) return lf.write(name, text) end,
    exists = function(name) return lf.getInfo(name) ~= nil end,
  }
end

function S.decode(text, label)
  if type(text) ~= "string" then return nil end
  local fn
  if setfenv and loadstring then
    fn = loadstring(text, label)
    if fn then setfenv(fn, {}) end
  else
    fn = load(text, label, "t", {})
  end
  if not fn then return nil end
  local ok, t = pcall(fn)
  if ok and type(t) == "table" then return t end
  return nil
end

-- Returns the decoded table (main file, else the backup) or nil.
function S.read(name, fs)
  fs = fs or S.loveFs()
  if not fs then return nil end
  local ok, text = pcall(fs.read, name)
  local t = ok and S.decode(text, name) or nil
  if t then return t end
  ok, text = pcall(fs.read, name .. ".bak")
  return ok and S.decode(text, name) or nil
end

-- Cheap existence check (no decode): for menus that ask every frame.
function S.exists(name, fs)
  fs = fs or S.loveFs()
  if not fs then return false end
  if fs.exists then return fs.exists(name) end
  local ok, text = pcall(fs.read, name)
  return ok and text ~= nil
end

function S.write(name, text, fs)
  fs = fs or S.loveFs()
  if not fs then return false end
  local ok, prev = pcall(fs.read, name)
  if ok and S.decode(prev, name) then pcall(fs.write, name .. ".bak", prev) end
  local okW, res = pcall(fs.write, name, text)
  return okW and res ~= false
end

-- Plain serializer: sorted string keys, then array items. Numbers, booleans, strings, nested tables.
local function ser(v, ind)
  local tv = type(v)
  if tv == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "0" end
    return (v == math.floor(v)) and string.format("%d", v) or string.format("%.6g", v)
  end
  if tv == "boolean" then return tostring(v) end
  if tv == "string" then return string.format("%q", v) end
  if tv ~= "table" then return "nil" end
  local keys, out = {}, { "{\n" }
  for k in pairs(v) do if type(k) == "string" then keys[#keys + 1] = k end end
  table.sort(keys)
  for _, k in ipairs(keys) do out[#out + 1] = string.format("%s  [%q] = %s,\n", ind, k, ser(v[k], ind .. "  ")) end
  for i = 1, #v do out[#out + 1] = string.format("%s  %s,\n", ind, ser(v[i], ind .. "  ")) end
  out[#out + 1] = ind .. "}"
  return table.concat(out)
end
function S.serialize(t) return "return " .. ser(t, "") .. "\n" end

return S
