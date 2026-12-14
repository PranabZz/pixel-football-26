-- src/ai/core/ai_manager.lua
-- Responsibility: Central scenario-based AI router.
-- Owns: Identifying the current match situation (goalkeeper, set_piece, attack,
--       defend, transition) and delegating to the matching scenario module.
-- Does NOT own: Executing gameplay physics or rendering.
-- Dependencies: src/ai/scenarios/*

local AttackingDecisions  = require("src.ai.scenarios.attack.attacking_decisions")
local DefensiveDecisions  = require("src.ai.scenarios.defend.defensive_decisions")
local FreeKickAI          = require("src.ai.scenarios.set_pieces.free_kick_ai")
local TransitionDecisions = require("src.ai.scenarios.transition.transition_decisions")
local GoalkeeperDecisions = require("src.ai.scenarios.goalkeeper.goalkeeper_decisions")

local AIManager = {}

--- Identify the active AI scenario for a player and return its decision.
--- @param match table Active Match instance.
--- @param player table AI-controlled player entity.
--- @return table decision { scenario, action, score, reason }
function AIManager.evaluatePlayer(match, player)
  if not match or not player then
    return { scenario = "none", action = "idle", reason = "No active match or player." }
  end

  if player.role == "GK" then
    local d = GoalkeeperDecisions.evaluate(match, player)
    d.scenario = "goalkeeper"
    return d
  end

  if match.phase == "setpiece" and match.setPiece and match.setPiece.kind == "freekick" then
    local d = FreeKickAI.evaluate(match, match.setPiece.team or 1)
    d.scenario = "set_piece"
    return d
  end

  local owner = match.ball and match.ball.owner
  if not owner then
    local d = TransitionDecisions.evaluate(match, player)
    d.scenario = "transition"
    return d
  elseif owner.team == player.team then
    local d = AttackingDecisions.evaluate(match, player)
    d.scenario = "attack"
    return d
  else
    local d = DefensiveDecisions.evaluate(match, player)
    d.scenario = "defend"
    return d
  end
end

return AIManager
