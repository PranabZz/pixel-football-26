--- FIFA Law 11 Offside Detection System.
---
--- Determines which attacking players are in an offside position at the exact moment
--- a teammate deliberately plays the ball during open play.
---
--- Coordinate system:
---   - Pitch width  (W) = 1120 world units (0 = left goal line, W = right goal line).
---   - Halfway line     = W / 2 (560 world units).
---   - attackDirection  = +1 when attacking toward x = W (right), -1 when attacking toward x = 0 (left).
---
--- FIFA Law 11 summary:
---   An attacker is in an offside position if ALL THREE conditions hold at the moment the ball is played:
---     1. The attacker is strictly inside the opponent's half of the pitch.
---     2. The attacker is strictly closer to the opponent's goal line than the ball.
---     3. The attacker is strictly closer to the opponent's goal line than the second-last opponent
---        (usually the last outfield defender, since the goalkeeper is typically the last opponent).
---
---   Exceptions handled by callers:
---     - Set-piece deliveries (goal kicks, throw-ins, corners) are exempt because they occur
---       in the `"setpiece"` phase rather than `"play"`.
---     - A player level with either the ball or the second-last opponent (within LEVEL_TOLERANCE) is onside.

local Offside = {}

--- Small positional tolerance (in world units) so players level with the ball
--- or second-last defender are treated as onside rather than flagged by float rounding.
Offside.LEVEL_TOLERANCE = 1.0

--- Calculates the x-coordinate of the second-last opponent (the offside line).
---
--- How it works:
---   Collects the x-positions of all active (non-dismissed) players on `defendingTeam`,
---   sorts them from closest to their own goal line outward, and returns the 2nd entry.
---   If fewer than 2 defenders exist, falls back to the halfway line.
---
--- @param match table Active Match instance.
--- @param defendingTeam number Team index (1 or 2) currently defending.
--- @return number World x-coordinate of the offside line.
function Offside.secondLastDefenderX(match, defendingTeam)
  local defendingRightGoal = (match:atkDir(defendingTeam) < 0)
  local positions = {}

  for _, player in ipairs(match.players) do
    if player.team == defendingTeam and not player.dismissed then
      positions[#positions + 1] = player.x
    end
  end

  if #positions < 2 then
    return match.W * 0.5
  end

  if defendingRightGoal then
    -- Defending x = W: largest x values are closest to the goal line.
    table.sort(positions, function(a, b) return a > b end)
  else
    -- Defending x = 0: smallest x values are closest to the goal line.
    table.sort(positions, function(a, b) return a < b end)
  end

  return positions[2]
end

--- Checks whether a single attacking teammate is in an offside position.
---
--- Formula (when attacking right, attackDirection = +1):
---   inOpponentHalf = player.x > pitchHalfX
---   aheadOfBall    = player.x > ballX + LEVEL_TOLERANCE
---   aheadOfLine    = player.x > offsideLineX + LEVEL_TOLERANCE
---   isOffside      = inOpponentHalf and aheadOfBall and aheadOfLine
---
--- (Inequalities flip symmetrically when attacking left, attackDirection = -1.)
---
--- @param player table Candidate attacking player.
--- @param attackDirection number +1 (attacking right) or -1 (attacking left).
--- @param pitchHalfX number World x-coordinate of the halfway line (W / 2).
--- @param ballX number World x-coordinate of the ball at the moment of contact.
--- @param offsideLineX number World x-coordinate of the second-last opponent.
--- @return boolean True if the player is in an offside position.
function Offside.isPlayerOffside(player, attackDirection, pitchHalfX, ballX, offsideLineX)
  local tol = Offside.LEVEL_TOLERANCE

  if attackDirection > 0 then
    local inOpponentHalf = player.x > pitchHalfX
    local aheadOfBall    = player.x > ballX + tol
    local aheadOfLine    = player.x > offsideLineX + tol
    return inOpponentHalf and aheadOfBall and aheadOfLine
  else
    local inOpponentHalf = player.x < pitchHalfX
    local aheadOfBall    = player.x < ballX - tol
    local aheadOfLine    = player.x < offsideLineX - tol
    return inOpponentHalf and aheadOfBall and aheadOfLine
  end
end

--- Captures a snapshot table of every attacking teammate who is offside when `passer`
--- plays the ball during open play.
---
--- Side effects: none (returns a lookup table `{ [player] = true }` or `nil` if nobody is offside).
--- The caller stores this table on `match.ball.offsidePlayers` and checks it if an offside-flagged
--- player later becomes actively involved by touching the ball.
---
--- @param match table Active Match instance.
--- @param passer table Player who just played the ball.
--- @param ballX number Ball world x-coordinate at the instant of contact.
--- @return table|nil Map of `{ [player] = true }` for offside teammates, or nil if all are onside.
function Offside.snapshotPass(match, passer, ballX)
  if match.phase ~= "play" or match.offsideOff then   -- offsideOff: Training Ground drills only
    return nil
  end

  local attackDirection = match:atkDir(passer.team)
  local defendingTeam   = 3 - passer.team
  local pitchHalfX      = match.W * 0.5
  local offsideLineX    = Offside.secondLastDefenderX(match, defendingTeam)

  local flaggedPlayers = {}
  local hasFlagged = false

  for slot = 2, match.TEAM_SIZE do
    local teammate = match:get(passer.team, slot)
    if teammate and teammate ~= passer and not teammate.dismissed then
      if Offside.isPlayerOffside(teammate, attackDirection, pitchHalfX, ballX, offsideLineX) then
        flaggedPlayers[teammate] = true
        hasFlagged = true
      end
    end
  end

  return hasFlagged and flaggedPlayers or nil
end

return Offside
