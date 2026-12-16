-- Broadcast pacing: every dead-ball window and presentation duration (seconds) in one place.
-- Gameplay reads the foul window (dead ball, clock frozen); presentation reads the rest.
-- Starting values; tune them by playing.
local P = {
  -- foul: recognition -> reaction -> referee/card -> [replay] -> set piece
  foulRecognition = 0.40,
  foulReaction    = { 0.60, 0.90, 0.90 },   -- by severity 1 (minor) / 2 (yellow) / 3 (red)
  foulReferee     = { 0.40, 0.70, 0.60 },   -- red adds the red-card moment (match_moments, 3 s)
  penaltyExtra    = 0.30,
  foulReplayTail  = 0.35,                   -- replay keeps this much after contact
  foulReplaySlow  = 0.45,                   -- replay speed around contact (1.0 before it)

  -- shots
  shotAnticipation = 0.25,                  -- camera emphasis on the kicker before the ball leaves
  shotTrackMax     = 2.60,                  -- tracking never lasts longer than this
  shotLookAhead    = 0.32,                  -- camera leads the ball by velocity * this
  saveHold         = 0.90,                  -- stay on the keeper after a save
  missHold         = 0.60,
  goalNetHold      = 1.00,                  -- every goal: hold on the ball in the net before the celebration
  powerSlowmo      = 0.60,                  -- live time scale while a power shot flies at goal
  powerSlowmoMax   = 0.90,                  -- real seconds of slow motion, at most
}

-- Total dead-ball window before the replay / set piece for one foul.
function P.foulWindow(severity, isPenalty)
  local s = math.max(1, math.min(3, severity or 1))
  return P.foulRecognition + P.foulReaction[s] + P.foulReferee[s] + (isPenalty and P.penaltyExtra or 0)
end

return P
