-- TEAM panel: the XI on the tactical pitch plus a squad list (position, stamina, cards). Pick two outfield
-- players to swap their positions (match:swapSlots — each takes the other's role and spot).
local Match = require("src.gameplay.match.match")
local C     = require("src.ui.pause.common")
local PV    = require("src.ui.pause.pitch_view")

local T = {}

function T.open(match, st) st.pick, st.cur, st.msg = nil, 2, nil end

local function choose(match, st, slot)
  local p = match:get(1, slot)
  if slot == 1 or not p or p.dismissed then st.msg = "PICK AN OUTFIELD PLAYER"; return end
  if not st.pick then st.pick, st.msg = slot, "NOW PICK WHO TO SWAP WITH"
  elseif st.pick == slot then st.pick, st.msg = nil, nil
  else
    local a = match:get(1, st.pick)
    match:swapSlots(1, st.pick, slot)
    st.msg = C.short(a.name) .. " <> " .. C.short(p.name)
    st.pick = nil
  end
end

function T.draw(match, st, x, y, w, h, ctx)
  local col = C.col
  local pv = PV.new(x, y, 140, h)
  PV.drawPitch(pv)
  local shape = match:shapeOf(1)
  for slot = 1, Match.TEAM_SIZE do
    local p = match:get(1, slot)
    if p and not p.dismissed then
      local fx, fy = shape[slot][1], shape[slot][2]
      PV.drawToken(pv, { fx = fx, fy = fy, num = p.num, name = p.name, col = (slot == 1) and ctx.gkCol or ctx.teamCol,
        textCol = ctx.textCol, sel = st.pick == slot, captain = match:captainOf(1) == p })
      local sx, sy = PV.toScreen(pv, fx, fy)
      C.hit(sx - 9, sy - 9, 18, 18, function() choose(match, st, slot) end)
    end
  end
  -- list
  local lx, lw = x + 146, w - 146
  C.text("POS  NO  PLAYER", lx, y, col.text2)
  C.text("OVR STA", lx, y, col.text2, "right", lw)
  local rh = 14
  for slot = 1, Match.TEAM_SIZE do
    local p = match:get(1, slot)
    local ry = y + 10 + (slot - 1) * rh
    local on = st.pick == slot
    C.set(on and col.hover or ((slot % 2 == 0) and col.surface or col.base)); C.rect(lx, ry, lw, rh - 1)
    if st.cur == slot then C.set(col.gold); C.rect(lx, ry, 2, rh - 1) end
    local gone = p.dismissed
    C.text(p.role, lx + 4, ry + 3, col.text2)
    C.text(tostring(p.num), lx + 26, ry + 3, col.gold, "right", 14)
    local cap = match:captainOf(1) == p and " [C]" or ""
    C.text(C.fit(C.short(p.name, 11) .. cap, lw - 100), lx + 46, ry + 3, gone and col.muted or (on and col.gold or col.text))
    if gone then C.text("SENT OFF", lx, ry + 3, col.redHi, "right", lw - 4)
    else
      local ov = C.ovr(p, p.role)
      C.text(tostring(ov), lx + lw - 56, ry + 3, C.ratingCol(ov), "right", 18)
      C.bar(lx + lw - 32, ry + 4, 28, 4, p.stamina or 1)
      if (p.yellowCards or 0) > 0 then C.set({ 1, 0.85, 0.2, 1 }); C.rect(lx + lw - 70, ry + 2, 4, 7) end
      C.hit(lx, ry, lw, rh - 1, function() st.cur = slot; choose(match, st, slot) end)
    end
  end
  C.text(st.msg or "PICK 2 PLAYERS TO SWAP", lx, y + h - 8, st.msg and col.gold or col.muted)
end

function T.key(match, st, k)
  if k == "up" or k == "down" then
    st.cur = (st.cur - 1 + (k == "down" and 1 or -1)) % Match.TEAM_SIZE + 1
  elseif k == "return" or k == "kpenter" or k == "space" then choose(match, st, st.cur)
  else return false end
  return true
end

return T
