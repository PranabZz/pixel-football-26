-- Architecture guard: every require() must resolve, no load-time require cycles, and layer rules hold.
--   luajit tools/arch/check_deps.lua      (exit 1 on any violation; also run by tests/run.lua)
-- Rules live in RULES below: { from-prefix, forbidden-prefix, why }.
local A = {}

A.BUILTIN = { enet = true, socket = true }   -- libraries LÖVE 11 ships; no install needed

A.RULES = {
  { "src.physics",      "src.",                 "physics is pure maths: it may only import other src.physics modules" },
  { "src.utilities",    "src.",                 "utilities may only import src.physics / src.utilities" },
  { "src.gameplay",     "src.ui",               "gameplay never imports UI" },
  { "src.gameplay",     "src.presentation",     "gameplay never imports rendering" },
  { "src.gameplay",     "src.input",            "gameplay receives input tables; it never reads devices" },
  { "src.gameplay",     "src.competitions",     "the match engine does not know about tournaments" },
  { "src.ai",           "src.ui",               "AI never imports UI" },
  { "src.ai",           "src.presentation",     "AI never imports rendering" },
  { "src.ai",           "src.input",            "AI never reads devices" },
  { "src.data",         "src.ui",               "data never imports UI" },
  { "src.data",         "src.presentation",     "data never imports rendering" },
  { "src.data",         "src.ai",               "data never imports AI" },
  { "src.competitions", "src.ui",               "competition logic is headless" },
  { "src.competitions", "src.presentation",     "competition logic is headless" },
  { "src.career",       "src.ui",               "career logic is headless" },
  { "src.career",       "src.presentation",     "career logic is headless" },
  { "src.career",       "src.input",            "career logic is headless" },
  { "src.net",          "src.ui",               "networking never imports UI" },
  { "src.net",          "src.presentation",     "networking never imports rendering" },
  { "src.input",        "src.gameplay",         "input produces commands; gameplay validates them" },
  { "src.input",        "src.ui",               "input reads devices; drawing the on-screen pad is UI (src/ui/hud)" },
  { "src.presentation", "src.ai",               "rendering never runs AI" },
}
-- Allowed exceptions to the prefix rules above (from-module -> to-module).
A.ALLOW = {
  ["src.physics"] = {},   -- (kept for symmetry; physics may import src.physics.*)
}

local function list()
  local files = {}
  local p = io.popen('find src engine -name "*.lua" 2>/dev/null; ls main.lua conf.lua 2>/dev/null')
  if not p then return nil end
  for line in p:lines() do files[#files + 1] = line end
  p:close()
  return files
end

local function modname(path) return (path:gsub("%.lua$", ""):gsub("/", ".")) end

function A.run()
  local files = list()
  if not files or #files == 0 then return nil, { "could not list files (no io.popen)" } end
  local mods, deps, errs = {}, {}, {}
  for _, f in ipairs(files) do mods[modname(f)] = f end
  mods["engine"] = "engine/init.lua"
  for _, f in ipairs(files) do
    local fh = io.open(f, "r")
    local src = fh:read("*a"); fh:close()
    local m = modname(f)
    deps[m] = {}
    for line in src:gmatch("[^\n]*") do
      local code = line:gsub("%-%-.*$", "")
      for r in code:gmatch('require%s*%(?%s*["\']([%w_%.]+)["\']') do
        if A.BUILTIN[r] then
          -- bundled with LÖVE 11 (not a project file)
        elseif not mods[r] then
          errs[#errs + 1] = ("%s: require('%s') does not resolve to a file"):format(f, r)
        else
          -- load-time requires only (top-level, not inside a function) count for cycles
          deps[m][#deps[m] + 1] = { to = r, top = not line:match("^%s") }
        end
        for _, rule in ipairs(A.RULES) do
          local from, bad, why = rule[1], rule[2], rule[3]
          local fromHit = m:sub(1, #from) == from
          local badHit = r:sub(1, #bad) == bad
          local sameTree = (from == "src.physics" or from == "src.utilities")
            and (r:sub(1, 11) == "src.physics" or (from == "src.utilities" and r:sub(1, 13) == "src.utilities"))
          if fromHit and badHit and not sameTree then
            errs[#errs + 1] = ("%s -> %s : %s"):format(m, r, why)
          end
        end
      end
    end
  end
  -- cycles over top-level requires
  local color, stack = {}, {}
  local function dfs(u)
    color[u] = 1; stack[#stack + 1] = u
    for _, d in ipairs(deps[u] or {}) do
      local v = d.to
      if d.top and v ~= u then
        if color[v] == 1 then
          local cyc, on = {}, false
          for _, s in ipairs(stack) do if s == v then on = true end; if on then cyc[#cyc + 1] = s end end
          cyc[#cyc + 1] = v
          errs[#errs + 1] = "require cycle: " .. table.concat(cyc, " -> ")
        elseif not color[v] then dfs(v) end
      end
    end
    stack[#stack] = nil; color[u] = 2
  end
  for m in pairs(deps) do if not color[m] then dfs(m) end end
  -- accidental globals (a missing `local` or a missing require): read from the LuaJIT bytecode listing
  for _, f in ipairs(A.globals(files)) do errs[#errs + 1] = f end
  return #errs == 0, errs
end

A.GLOBALS_OK = {}
for name in ([[_G love math string table io os pairs ipairs type tostring tonumber print require select error
  assert pcall xpcall setmetatable getmetatable rawget rawset rawequal rawlen next unpack setfenv getfenv debug
  coroutine jit bit arg package load loadstring loadfile dofile collectgarbage utf8 newproxy gcinfo]]):gmatch("%S+") do
  A.GLOBALS_OK[name] = true
end
function A.globals(files)
  local out = {}
  for _, f in ipairs(files) do
    if f ~= "conf.lua" and not f:match("^main%.lua$") then          -- main.lua defines love.* callbacks
      local p = io.popen("luajit -bl " .. f .. " 2>/dev/null")
      if p then
        local seen = {}
        for line in p:lines() do
          local op, name = line:match('(G[GS]ET)%s+.-"([%w_]+)"')
          if op and not A.GLOBALS_OK[name] and not seen[op .. name] then
            seen[op .. name] = true
            out[#out + 1] = ("%s: %s global '%s' (missing local / require?)"):format(f, op == "GSET" and "writes" or "reads", name)
          end
        end
        p:close()
      end
    end
  end
  return out
end

if arg and arg[0] and arg[0]:match("check_deps%.lua$") then
  local ok, errs = A.run()
  for _, e in ipairs(errs) do print("ARCH: " .. e) end
  print(ok and "architecture OK" or ("architecture: " .. #errs .. " violation(s)"))
  os.exit(ok and 0 or 1)
end

return A
