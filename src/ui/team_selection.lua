-- team_selection.lua — Kick-Off team picking state. Pure (no love.*), so Dev Mode and tests can drive a copy.
-- s = { user = team|nil, opp = team|nil, side = "team"|"opponent" }
-- One tap = that team goes to the active side, at once. Picking your team moves on to the opponent slot
-- if it is still empty. Nothing here confirms by itself; confirm only works with both sides chosen.
local S = {}

S.ALLOW_MIRROR = true   -- Kick-Off allows the same nation on both sides (the opponent is a copy at kick-off)

function S.new() return { user = nil, opp = nil, side = "team" } end

function S.pick(s, t)
  if not t then return s end
  if s.side == "team" then
    s.user = t
    if not s.opp then s.side = "opponent" end
  else
    s.opp = t
  end
  return s
end

function S.setSide(s, side) s.side = (side == "opponent") and "opponent" or "team"; return s end

function S.canConfirm(s, allowMirror)
  if allowMirror == nil then allowMirror = S.ALLOW_MIRROR end
  if not (s.user and s.opp) then return false, "PICK BOTH TEAMS" end
  if s.user == s.opp and not allowMirror then return false, "PICK TWO DIFFERENT TEAMS" end
  return true
end

return S
