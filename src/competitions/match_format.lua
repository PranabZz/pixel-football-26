-- match_format.lua — The rules a match is played under, per mode. Pure (no love.*).
-- Used by the setup screen AND prepareMatch, so what the player is shown is what is played:
-- World Cup groups never get extra time, World Cup knockouts always do, league games can be drawn.
local F = {}

-- o = { kickoff = bool, league = leagueObj|nil, wc = wcObj|nil, career = careerObj|nil, halfSecs, drawRule, diffKey, defaultHalf }
function F.of(o)
  local f = { halfSecs = o.defaultHalf or 60, drawRule = "et_pens", diffKey = o.diffKey,
    roundName = "WORLD CUP", knockout = not o.kickoff and not o.league, title = "MATCH" }
  if o.wc then
    f.halfSecs = o.wc.halfSecs or 120
    f.knockout = (o.wc.stage == "knockout")
    f.drawRule = f.knockout and "et_pens" or "draw"
    f.diffKey = o.wc.difficulty or f.diffKey
    f.roundName = o.wc.currentRoundName and o.wc:currentRoundName() or (f.knockout and "KNOCKOUT" or "GROUP STAGE")
    f.title = "WORLD CUP " .. (f.knockout and "KNOCKOUT" or "GROUP STAGE")
  elseif o.career then
    local lg = o.career:userLeague()
    f.halfSecs = o.career.halfSecs or 120
    f.drawRule, f.knockout = "draw", false
    f.diffKey = o.career.difficulty or f.diffKey
    f.roundName = "MATCHWEEK " .. tostring(lg.week or 1)
    f.title = (lg.name or "DIVISION") .. " FIXTURE"
  elseif o.league then
    f.halfSecs = o.league.halfSecs or 120
    f.drawRule = "draw"
    f.diffKey = o.league.difficulty or f.diffKey
    f.roundName = "MATCHWEEK " .. tostring(o.league.week or 1)
    f.title = "WORLD LEAGUE FIXTURE"
  elseif o.kickoff then
    f.halfSecs = o.halfSecs or 120
    f.drawRule = o.drawRule or "draw"
    f.roundName = "KICK OFF"
    f.title = "FRIENDLY"
  end
  f.extraTime = f.drawRule == "et_pens"
  f.penalties = f.drawRule ~= "draw"
  return f
end

return F
