-- player_ai.lua — The AI decision API (AI.<function>) used by the match AI controller
-- (src/ai/controllers/match_ai.lua), the set-piece system and dev tools. Pure Lua, no love.*.
-- Each decision area lives in its own module under src/ai/decisions/ and installs itself here:
--   positioning      sub-roles, shape graph, defensive line, tactical targets
--   match_awareness  possession context, transitions, opponent adaptation
--   passing          lane risk, pass scoring, best / safe pass
--   shooting         xG and shot decisions
--   attacking        dribble direction
--   defending        when to press / challenge
--   set_pieces       corners and free kicks (setup, delivery, taker choice)
--   powers           when an AI team uses an equipped power (World Cup only)
-- AI only decides. Every action goes through Match methods (passTo, shootBall, tackle, ...), the same ones
-- human players use.
local AI = {}

for _, path in ipairs({
  "src.ai.decisions.positioning",
  "src.ai.decisions.match_awareness",
  "src.ai.decisions.passing",
  "src.ai.decisions.shooting",
  "src.ai.decisions.set_pieces",
  "src.ai.decisions.attacking",
  "src.ai.decisions.defending",
  "src.ai.decisions.powers",
}) do require(path).install(AI) end

return AI
