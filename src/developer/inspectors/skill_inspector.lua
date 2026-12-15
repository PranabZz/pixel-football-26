-- Dev Mode (F1 overlay) skill-move input visualiser: device, raw direction, double-tap / flick,
-- recognised zone, chosen move, accepted or rejected (+ why), and the carrier's live move state.
-- Pure text builder; main.lua draws the lines.
local Sk = require("src.gameplay.players.skills.skill_moves")

local I = {}

function I.lines(match, SI)
  local l, out = SI.last, {}
  out[1] = ("SKILL INPUT  device %s  double-tap %s (gap %.2fs, window %.2fs)  pad stick %.2f"):format(
    l.device or "-", l.double and "YES" or "no", math.min(9.99, l.gap or 0), SI.settings.doubleTap, l.stickMag or 0)
  local last
  for i = #(match.skillLog or {}), 1, -1 do
    local e = match.skillLog[i]
    if e.kind == "start" or e.kind == "rejected" then last = e; break end
  end
  local mv = last and Sk.MOVES[last.id]
  out[2] = ("raw %.2f,%.2f  zone %s -> %s  %s"):format(l.rawX or 0, l.rawY or 0,
    last and (last.zone and Sk.ZONES[last.zone] or "NEUTRAL") or "-", mv and mv.label or "-",
    last and (last.kind == "start" and ("ACCEPTED (" .. tostring(last.device) .. ")") or ("REJECTED: " .. last.reason)) or "")
  local c = (match.ctrl and match.ctrl.skill and match.ctrl) or (match.ball and match.ball.owner)
  local s = c and c.skill
  out[3] = s and ("carrier %s  %s %.2f/%.2fs  clean %s  fooled %d"):format(c.name or "?", s.def.label, s.t, s.dur,
    tostring(s.clean), s.fooled or 0) or "carrier: no move running"
  local hist = {}
  for _, e in ipairs(match.skillLog or {}) do
    if e.kind == "start" and e.player and e.player.team == 1 then hist[#hist + 1] = Sk.MOVES[e.id].label end
  end
  while #hist > 5 do table.remove(hist, 1) end
  out[4] = "history: " .. (#hist > 0 and table.concat(hist, " > ") or "-")
  out[5] = "pool: " .. ((last and last.pool) or "-")
  return out
end

return I
