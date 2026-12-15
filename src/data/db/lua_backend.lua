-- lua_backend.lua — Storage backend: turns the in-memory database into a Lua-literal text file
-- and back. Player attributes are stored as rows under a `columns` header (like a table
-- schema), so adding an attribute later is a column migration, not a format change.
--
-- This is the only file that knows the on-disk format. A SQLite backend would replace
-- encode/decode/fs here and keep src/data/db/store.lua's API unchanged.
local B = {}

local function isArray(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n == #t
end

local function ser(v, out)
  local tv = type(v)
  if tv == "number" then
    out[#out + 1] = (v % 1 == 0) and string.format("%d", v) or string.format("%.17g", v)
  elseif tv == "string" then out[#out + 1] = string.format("%q", v)
  elseif tv == "boolean" then out[#out + 1] = tostring(v)
  elseif tv == "table" then
    out[#out + 1] = "{"
    if isArray(v) then
      for i = 1, #v do ser(v[i], out); out[#out + 1] = "," end
    else
      local keys = {}
      for k in pairs(v) do keys[#keys + 1] = k end
      table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
      for _, k in ipairs(keys) do
        if type(k) == "string" and k:match("^[%a_][%w_]*$") then out[#out + 1] = k .. "="
        else out[#out + 1] = "["; ser(k, out); out[#out + 1] = "]=" end
        ser(v[k], out); out[#out + 1] = ","
      end
    end
    out[#out + 1] = "}"
  else error("lua_backend: cannot store a " .. tv) end
end

-- db = { schemaVersion, teams = {row...}, players = {row with .attrs...} }, columns = attr keys
function B.encode(db, columns)
  local rows = {}
  for i, p in ipairs(db.players) do
    local r = {}
    for k, v in pairs(p) do if k ~= "attrs" then r[k] = v end end
    local a = {}
    for c, key in ipairs(columns) do a[c] = p.attrs[key] or 0 end
    r.a = a
    rows[i] = r
  end
  local out = { "return " }
  ser({ schemaVersion = db.schemaVersion, columns = columns, teams = db.teams, players = rows }, out)
  out[#out + 1] = "\n"
  return table.concat(out)
end

-- Returns db or nil, error. Runs the chunk as text-only with an empty environment.
function B.decode(str)
  if type(str) ~= "string" or str == "" then return nil, "empty file" end
  if str:byte(1) == 27 then return nil, "binary chunk refused" end
  local f, err
  if setfenv and loadstring then
    f, err = loadstring(str, "players_db")
    if f then setfenv(f, {}) end
  else
    f, err = load(str, "players_db", "t", {})
  end
  if not f then return nil, "parse error: " .. tostring(err) end
  local ok, raw = pcall(f)
  if not ok then return nil, "load error: " .. tostring(raw) end
  if type(raw) ~= "table" or type(raw.columns) ~= "table" or type(raw.teams) ~= "table" or type(raw.players) ~= "table" then
    return nil, "missing tables"
  end
  local players = {}
  for i, r in ipairs(raw.players) do
    if type(r) == "table" then
      local attrs = {}
      for c, key in ipairs(raw.columns) do attrs[key] = type(r.a) == "table" and r.a[c] or nil end
      r.a = nil
      r.attrs = attrs
      players[#players + 1] = r
    end
  end
  return { schemaVersion = tonumber(raw.schemaVersion) or 0, teams = raw.teams, players = players }
end

-- File-system adapters. The game passes love.filesystem; tests use memory.
function B.memoryFs(files)
  files = files or {}
  return {
    files = files,
    read = function(name) return files[name] end,
    write = function(name, data) files[name] = data; return true end,
  }
end

return B
