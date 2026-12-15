-- FORMATION panel: pick a formation (previewed with players gliding to their new spots), apply it to the
-- real match (match:applyFormation), drag players to adjust positions (match:setShapePos validates), reset.
local Match = require("src.gameplay.match.match")
local C     = require("src.ui.pause.common")
local PV    = require("src.ui.pause.pitch_view")

local F = {}

local function curIndex(match)
  local key = match.teams[1].formation or "4-4-2"
  for i, k in ipairs(Match.FORMATION_KEYS) do if k == key then return i end end
  return 1
end

function F.open(match, st)
  st.sel = curIndex(match)
  st.animT, st.from, st.drag, st.msg = 1, nil, nil, nil
end

local function snapshot(match)   -- screen-independent current positions per slot
  local out, shape = {}, match:shapeOf(1)
  for i = 1, Match.TEAM_SIZE do out[i] = { shape[i][1], shape[i][2] } end
  return out
end

local function propose(match, st, i)
  st.from = st.shown or snapshot(match)
  st.sel, st.animT, st.msg = i, 0, nil
end

local function apply(match, st)
  local key = Match.FORMATION_KEYS[st.sel]
  local ok = match:applyFormation(1, key)
  st.msg = ok and (key .. " APPLIED") or "FORMATION NOT SUPPORTED"
  st.from, st.animT = nil, 1
end

function F.update(st, dt) st.animT = math.min(1, (st.animT or 1) + dt * 2.6) end

function F.draw(match, st, x, y, w, h, ctx)
  local col = C.col
  local cur = curIndex(match)
  local pending = st.sel ~= cur
  -- formation list
  local lw, rh = 64, 14
  C.text("FORMATIONS", x, y, col.text2)
  for i, key in ipairs(Match.FORMATION_KEYS) do
    local by = y + 10 + (i - 1) * (rh + 1)
    C.button(x, by, lw, rh, key, function() if i ~= st.sel then propose(match, st, i) end end,
      { focus = (i == st.sel), on = (i == cur) })
  end
  -- pitch
  local pv = PV.new(x + lw + 6, y, 150, h)
  PV.drawPitch(pv)
  local target = pending and Match.FORMATIONS[Match.FORMATION_KEYS[st.sel]].pos or match:shapeOf(1)
  local from = st.from or target
  local e = st.animT or 1
  e = e * e * (3 - 2 * e)
  st.shown = {}
  local teamCol = ctx.teamCol
  for slot = 1, Match.TEAM_SIZE do
    local p = match:get(1, slot)
    if p and not p.dismissed then
      local fx = from[slot][1] + (target[slot][1] - from[slot][1]) * e
      local fy = from[slot][2] + (target[slot][2] - from[slot][2]) * e
      if st.drag and st.drag.slot == slot then fx, fy = st.drag.fx, st.drag.fy end
      st.shown[slot] = { fx, fy }
      local role = pending and Match.FORMATIONS[Match.FORMATION_KEYS[st.sel]].roles[slot] or p.role
      PV.drawToken(pv, { fx = fx, fy = fy, num = p.num, name = p.name, col = (role == "GK") and ctx.gkCol or teamCol,
        textCol = ctx.textCol, sel = st.drag and st.drag.slot == slot, ghost = pending and e < 1 })
      if not pending and slot ~= 1 then
        local sx, sy = PV.toScreen(pv, fx, fy)
        C.hit(sx - 9, sy - 9, 18, 18, function(ux, uy) st.drag = { slot = slot, fx = fx, fy = fy } end, {
          move = function(ux, uy)
            local nfx, nfy = PV.toFrac(pv, ux, uy)
            st.drag.fx, st.drag.fy = math.max(0.02, math.min(PV.DEPTH, nfx)), math.max(0.02, math.min(0.98, nfy))
          end,
          release = function()
            local ok, why = match:setShapePos(1, slot, st.drag.fx, st.drag.fy)
            st.msg = ok and (C.short(p.name) .. " MOVED") or (why or "NOT ALLOWED"):upper()
            st.drag = nil
          end })
      end
    end
  end
  -- info + actions
  local ix, iw = pv.x + pv.w + 6, x + w - (pv.x + pv.w + 6)
  C.text("CURRENT", ix, y, col.text2)
  C.text(Match.FORMATION_KEYS[cur], ix, y + 10, col.text)
  if pending then
    C.text("PROPOSED", ix, y + 26, col.text2)
    C.text(Match.FORMATION_KEYS[st.sel], ix, y + 36, col.gold)
    C.button(ix, y + 50, iw, 18, "APPLY", function() apply(match, st) end, { kind = "primary" })
    C.button(ix, y + 72, iw, 16, "CANCEL", function() st.sel, st.from, st.animT = cur, nil, 1 end)
  else
    C.button(ix, y + 50, iw, 16, "RESET POS", function()
      match:resetShape(1); st.msg = "POSITIONS RESET" end, { disabled = not match.shape[1] })
  end
  local short = match:activeCount(1) < Match.TEAM_SIZE
  local tip = pending and "PREVIEW - APPLY TO USE IT" or "DRAG A PLAYER TO MOVE HIM"
  C.lg().setColor(1, 1, 1, 1)
  local lines = { st.msg or tip, short and "10 MEN: LINES RE-SPREAD" or nil, match.shape[1] and not pending and "CUSTOM POSITIONS" or nil }
  local ly = y + 96
  for _, l in ipairs(lines) do
    require("src.ui.pixfont").printWrapped(l, ix, ly, 1, (l == st.msg) and col.gold or col.text2, "left", iw, 3)
    ly = ly + 26
  end
end

function F.key(match, st, k)
  local n = #Match.FORMATION_KEYS
  if k == "up" or k == "down" then
    propose(match, st, (st.sel - 1 + (k == "down" and 1 or -1)) % n + 1)
  elseif k == "return" or k == "kpenter" or k == "space" then
    if st.sel ~= curIndex(match) then apply(match, st) end
  elseif k == "r" then match:resetShape(1); st.msg = "POSITIONS RESET"
  else return false end
  return true
end

return F
