-- SUBSTITUTIONS panel: pick a player on the pitch, pick a bench player, see the comparison, confirm.
-- Confirming calls match:requestSubstitution (made now at a stoppage, otherwise at the next one).
local Match = require("src.gameplay.match.match")
local C     = require("src.ui.pause.common")
local Pix   = require("src.ui.pixfont")

local S = {}

function S.open(match, st)
  st.out, st.bench, st.focus, st.cur, st.msg = nil, nil, 1, 2, nil
end

local function outPlayer(match, st) return st.out and match:get(1, st.out) end
local function benchPlayer(match, st) return st.bench and match.bench[1][st.bench] end

local function confirm(match, st)
  local o, b = outPlayer(match, st), benchPlayer(match, st)
  if not o or not b then st.msg = "PICK A PLAYER AND A SUB"; return end
  local ok, res = match:requestSubstitution(1, st.out, st.bench)
  if ok then
    st.msg = (res == "queued") and (C.short(b.name) .. " ON AT THE NEXT STOPPAGE") or (C.short(b.name) .. " IS ON")
    st.out, st.bench = nil, nil
  else
    st.msg = tostring(res):upper()
  end
end

local function queuedIn(match, b)
  for _, q in ipairs(match.subQueue[1]) do if q.inn == b then return true end end
end
local function queuedOut(match, slot)
  for _, q in ipairs(match.subQueue[1]) do if q.outSlot == slot then return true end end
end

function S.draw(match, st, x, y, w, h, ctx)
  local col = C.col
  local lw = 160
  local left = match:subsLeft(1)
  -- left: players on the pitch
  C.text("ON THE PITCH", x, y, col.text2)
  C.text("STA", x + lw - 34, y, col.muted)
  local rh = 13
  for slot = 1, Match.TEAM_SIZE do
    local p = match:get(1, slot)
    local ry = y + 10 + (slot - 1) * rh
    local selected = st.out == slot
    local focus = st.focus == 1 and st.cur == slot
    local gone = p.dismissed
    C.set(selected and col.hover or ((slot % 2 == 0) and col.surface or col.base)); C.rect(x, ry, lw, rh - 1)
    if focus then C.set(col.gold); C.rect(x, ry, 2, rh - 1) end
    local tc = gone and col.muted or (selected and col.gold or col.text)
    C.text(p.role or "", x + 4, ry + 3, col.text2)
    C.text(tostring(p.num or ""), x + 26, ry + 3, col.gold, "right", 14)
    C.text(C.fit(C.short(p.name, 10) .. (match:captainOf(1) == p and " [C]" or ""), 74), x + 44, ry + 3, tc)
    if gone then C.text("SENT OFF", x + lw - 48, ry + 3, col.redHi)
    elseif queuedOut(match, slot) then C.text("OFF NEXT", x + lw - 48, ry + 3, col.gold)
    else
      C.bar(x + lw - 34, ry + 4, 28, 4, p.stamina or 1)
      if (p.yellowCards or 0) > 0 then C.set({ 1, 0.85, 0.2, 1 }); C.rect(x + 118, ry + 2, 4, 7) end
    end
    if not gone and slot then
      C.hit(x, ry, lw, rh - 1, function() st.out, st.focus, st.cur, st.msg = slot, 1, slot, nil end)
    end
  end
  -- right: bench
  local bx, bw = x + lw + 6, w - lw - 6
  C.text("BENCH", bx, y, col.text2)
  C.text(("SUBS LEFT %d"):format(math.max(0, left)), bx, y, left > 0 and col.greenHi or col.redHi, "right", bw)
  local o = outPlayer(match, st)
  local bh = 21
  for i, b in ipairs(match.bench[1]) do
    local ry = y + 10 + (i - 1) * bh
    local selected = st.bench == i
    local focus = st.focus == 2 and st.cur == i
    local fits = o and b.role == o.role
    C.set(selected and col.hover or col.surface); C.rect(bx, ry, bw, bh - 2)
    if fits then C.set(col.greenHi); C.rect(bx, ry, 2, bh - 2) end
    if focus then C.set(col.gold); C.rect(bx, ry, 2, bh - 2) end
    local role = o and o.role or b.role
    local ov = C.ovr(b, role)
    C.text(b.role or "", bx + 5, ry + 3, col.text2)
    C.text(tostring(b.num or ""), bx + 28, ry + 3, col.gold, "right", 14)
    C.text(C.fit(C.short(b.name, 10), bw - 80), bx + 46, ry + 3, selected and col.gold or col.text)
    C.text(tostring(ov), bx + bw - 22, ry + 3, C.ratingCol(ov), "right", 18)
    C.text(queuedIn(match, b) and "ON NEXT STOPPAGE" or (fits and "SAME POSITION" or (o and "OUT OF POSITION" or "")),
      bx + 46, ry + 12, queuedIn(match, b) and col.gold or (fits and col.greenHi or col.muted))
    if not queuedIn(match, b) then
      C.hit(bx, ry, bw, bh - 2, function() st.bench, st.focus, st.cur, st.msg = i, 2, i, nil end)
    end
  end
  if #match.bench[1] == 0 then C.text("NO PLAYERS LEFT", bx, y + 14, col.muted) end
  -- preview + confirm
  local py = y + 10 + 5 * bh + 2
  local b = benchPlayer(match, st)
  local ph = y + h - py
  Pix.box(bx, py, bw, ph, col.raised, col.line)
  if o and b then
    local oo, bo = C.ovr(o, o.role), C.ovr(b, o.role)
    C.text("OFF", bx + 4, py + 4, col.redHi); C.text(C.fit(o.num .. " " .. C.short(o.name, 9), 62), bx + 26, py + 4, col.text)
    C.text("ON", bx + 4, py + 14, col.greenHi); C.text(C.fit(b.num .. " " .. C.short(b.name, 9), 62), bx + 26, py + 14, col.text)
    C.text(("OVR %d>%d"):format(oo, bo), bx + 90, py + 4, (bo >= oo) and col.greenHi or col.redHi)
    C.text(("STA %d>%d"):format(math.floor((o.stamina or 1) * 100), math.floor((b.stamina or 1) * 100)), bx + 90, py + 14, col.greenHi)
    local stop = match:substitutionWindow()
    C.button(bx + 4, py + ph - 20, bw - 8, 16, stop and "CONFIRM SUB" or "SUB AT NEXT STOPPAGE",
      function() confirm(match, st) end, { kind = "primary", disabled = left <= 0 })
  else
    Pix.printWrapped(st.msg or (left <= 0 and "NO SUBSTITUTIONS LEFT" or "1. PICK A PLAYER ON THE PITCH  2. PICK A SUB"),
      bx + 4, py + 5, 1, st.msg and col.gold or col.text2, "left", bw - 8, 4)
  end
  if #match.subQueue[1] > 0 then
    C.button(x, y + h - 14, lw, 14, "CANCEL QUEUED SUBS (" .. #match.subQueue[1] .. ")", function()
      while #match.subQueue[1] > 0 do match:cancelQueuedSubstitution(1, 1) end
      st.msg = "QUEUED SUBS CANCELLED" end)
  end
end

function S.key(match, st, k)
  if k == "tab" or k == "left" or k == "right" then
    st.focus = (st.focus == 1) and 2 or 1
    st.cur = (st.focus == 1) and (st.out or 2) or (st.bench or 1)
  elseif k == "up" or k == "down" then
    local n = (st.focus == 1) and Match.TEAM_SIZE or math.max(1, #match.bench[1])
    st.cur = (st.cur - 1 + (k == "down" and 1 or -1)) % n + 1
  elseif k == "return" or k == "kpenter" or k == "space" then
    if st.focus == 1 then
      local p = match:get(1, st.cur)
      if p and not p.dismissed then st.out, st.focus, st.cur = st.cur, 2, st.bench or 1 end
    elseif st.bench == st.cur and st.out then confirm(match, st)
    elseif match.bench[1][st.cur] then st.bench = st.cur end
  elseif k == "c" then confirm(match, st)
  else return false end
  return true
end

return S
