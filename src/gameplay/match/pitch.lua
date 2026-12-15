-- pitch.lua — Pitch and goal geometry shared by every match system (sizes in world pixels).
-- Team 1 attacks right (goal at x = W), team 2 attacks left; Match:atkDir handles swapped ends.
local Pitch = {}

Pitch.W, Pitch.H = 1120, 660
Pitch.GOAL_HALF, Pitch.GOAL_H, Pitch.GOAL_D = 50, 30, 24
Pitch.PEN_W, Pitch.PEN_HALF = 148, 132
Pitch.POST_R, Pitch.BAR_R = 4.5, 4.8
Pitch.DEF_HEAD_H, Pitch.DEF_BODY_R = 19.5, 6.5
Pitch.TEAM_SIZE = 11

-- Is (x, y) inside p's own penalty area (with a 4 px margin)?
function Pitch.inOwnBox(match, p, x, y)
  local leftGoal = (match:atkDir(p.team) > 0)
  local W, H = Pitch.W, Pitch.H
  local inX = leftGoal and (x >= 0 and x <= Pitch.PEN_W - 4) or (x >= W - Pitch.PEN_W + 4 and x <= W)
  return inX and math.abs(y - H / 2) <= Pitch.PEN_HALF - 4
end

return Pitch
