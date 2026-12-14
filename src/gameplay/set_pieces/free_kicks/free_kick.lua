-- src/gameplay/set_pieces/free_kicks/free_kick.lua
-- Responsibility: Free-kick execution interface (setup and kick dispatch).
-- Owns: Preparing free-kick state on a Match and delegating curved/direct kicks.
-- Does NOT own: AI wall/runner decisions (src/ai/scenarios/set_pieces/free_kick_ai.lua).
-- Dependencies: src/gameplay/match/match.lua, src/gameplay/ball/shooting/curved_shot.lua

local Match      = require("src.gameplay.match.match")
local CurvedShot = require("src.gameplay.ball.shooting.curved_shot")

local FreeKick = {}

--- Initialize a real free kick on the given Match instance.
function FreeKick.setup(match, attackingTeam, x, y)
  if Match.startSetPiece then
    Match.startSetPiece(match, "freekick", attackingTeam, x, y)
  else
    match.phase = "setpiece"
    match.setPiece = { kind = "freekick", team = attackingTeam, x = x, y = y }
    match.ball.x, match.ball.y, match.ball.z = x, y, 0
    match.ball.vx, match.ball.vy, match.ball.vz = 0, 0, 0
    match.ball.owner = nil
  end
end

--- Execute a direct curved free kick on the match ball.
function FreeKick.executeDirect(match, dirX, dirY, power, curveDirection, curveStat)
  local params = CurvedShot.compute(dirX, dirY, power, curveDirection, curveStat)
  local b = match.ball
  b.owner = nil
  b.vx, b.vy, b.vz, b.spin = params.vx, params.vy, params.vz, params.spin
  match.phase = "play"
  return params
end

return FreeKick
