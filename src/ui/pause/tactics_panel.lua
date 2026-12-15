-- TACTICS panel: team style plus the adjustments the AI really uses (Match.TACTIC_MODS). The right column
-- shows the live numbers the AI reads (match:tacticOf), so every change is visible and real.
local Match = require("src.gameplay.match.match")
local C     = require("src.ui.pause.common")

local T = {}

function T.open(match, st) st.cur = 1 end

local function rows(match)
  local list = { { label = "STYLE", get = function()
    local key = match.teams[1].tactic or "counter"
    return (Match.TACTICS[key] or Match.TACTICS.counter).name:upper()
  end, step = function(dir)
    local keys, i = Match.TACTIC_KEYS, 1
    for k, v in ipairs(keys) do if v == match.teams[1].tactic then i = k end end
    match.teams[1].tactic = keys[(i - 1 + dir) % #keys + 1]
    match._tacCache = nil
  end } }
  for _, m in ipairs(Match.TACTIC_MODS) do
    list[#list + 1] = { label = m.label, get = function() return m.levels[match:tacticMod(1, m.key)] end,
      step = function(dir) match:setTacticMod(1, m.key, match:tacticMod(1, m.key) + dir) end }
  end
  return list
end

function T.draw(match, st, x, y, w, h)
  local col = C.col
  local lw = 196
  for i, r in ipairs(rows(match)) do
    local ry = y + (i - 1) * 24
    local focus = st.cur == i
    C.set(focus and col.hover or col.surface); C.rect(x, ry, lw, 21)
    if focus then C.set(col.gold); C.rect(x, ry, 2, 21) end
    C.text(r.label, x + 6, ry + 7, focus and col.gold or col.text2)
    C.button(x + 96, ry + 2, 18, 17, "<", function() st.cur = i; r.step(-1) end)
    C.text(r.get(), x + 116, ry + 7, col.text, "center", 58)
    C.button(x + lw - 22, ry + 2, 18, 17, ">", function() st.cur = i; r.step(1) end)
  end
  -- live values
  local t = match:tacticOf(1)
  local vx = x + lw + 8
  local vw = w - lw - 8
  C.text("WHAT THE AI USES", vx, y, col.text2)
  local lines = {
    { "LINE HEIGHT", ("%+d%%"):format(math.floor(t.defLine * 100 + 0.5)) },
    { "ATTACK PUSH", ("%+d%%"):format(math.floor(t.atkPush * 100 + 0.5)) },
    { "PRESSERS", tostring(t.pressers) },
    { "PRESS RANGE", tostring(math.floor(t.pressRange)) },
    { "SHORT PASS", ("%.2f"):format(t.passFreq) },
    { "THROUGH BALL", ("%.2f"):format(t.throughFreq) },
    { "LONG BALL", ("%.2f"):format(t.longFreq) },
    { "TACKLE AGGR", ("%.2f"):format(t.tackleAgg) },
  }
  for i, l in ipairs(lines) do
    local ly = y + 12 + (i - 1) * 13
    C.text(l[1], vx, ly, col.muted)
    C.text(l[2], vx, ly, col.text, "right", vw)
  end
  C.text("APPLIED LIVE", vx, y + 12 + #lines * 13 + 6, col.greenHi)
end

function T.key(match, st, k)
  local list = rows(match)
  if k == "up" or k == "down" then st.cur = (st.cur - 1 + (k == "down" and 1 or -1)) % #list + 1
  elseif k == "left" or k == "right" then list[st.cur].step(k == "right" and 1 or -1)
  else return false end
  return true
end

return T
