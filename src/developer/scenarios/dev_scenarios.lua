-- src/developer/dev_scenarios.lua
-- Match Testing Lab (14 real match presets) and Set-Piece Lab.
-- Every scenario initializes a real Match instance using the real gameplay
-- systems, marked with `match.isDevScenario = true` so it can never mutate
-- tournament standings, league tables, or career statistics.

local Match = require("src.gameplay.match.match")
local Teams = require("src.data.nations").all() -- national teams
local MathUtils = require("src.utilities.math_utils")

local DevScenarios = {}

-- All 14 required Match Testing Lab scenario presets.
DevScenarios.PRESETS = {
  { id = "kickoff",          name = "Normal Kickoff",             desc = "Standard center-circle kickoff with full 11v11 squads." },
  { id = "attack_half",      name = "Attacking Opponent Half",    desc = "Home team in possession advancing into the attacking third." },
  { id = "one_on_one",       name = "One-on-One vs Goalkeeper",   desc = "Striker clean through on goal facing the opposing goalkeeper." },
  { id = "defending",        name = "Defending Against Attack",   desc = "Away team driving toward your box; test tackling and shape." },
  { id = "penalty",          name = "Penalty Kick",               desc = "Live penalty kick from the 12-yard spot." },
  { id = "fk_central",       name = "Central Free Kick",          desc = "Direct free kick outside the D with defensive wall." },
  { id = "fk_left",          name = "Left Free Kick",             desc = "Wide left-wing free kick for curling crosses or shots." },
  { id = "fk_right",         name = "Right Free Kick",            desc = "Wide right-wing free kick for curling crosses or shots." },
  { id = "corner_left",      name = "Left Corner Kick",           desc = "Attacking corner from the top-right flag." },
  { id = "corner_right",     name = "Right Corner Kick",          desc = "Attacking corner from the bottom-right flag." },
  { id = "goal_kick",        name = "Goal Kick",                  desc = "Goalkeeper restart from the six-yard box." },
  { id = "throw_in",         name = "Throw-In",                   desc = "Touchline throw-in in the attacking half." },
  { id = "extra_time",       name = "Extra Time",                 desc = "Level match entering extra-time period." },
  { id = "penalty_shootout", name = "Penalty Shootout",           desc = "Deciding penalty shootout after extra time." },
}

-- All 5 Set-Piece Lab types.
DevScenarios.SET_PIECE_TYPES = {
  { id = "free_kick", name = "Free Kick", desc = "Place ball anywhere in open pitch; builds real wall & marking." },
  { id = "corner",    name = "Corner",    desc = "Place at attacking corner flag; positions box threats & keeper." },
  { id = "goal_kick", name = "Goal Kick", desc = "Restart from the defending six-yard box." },
  { id = "throw_in",  name = "Throw-In",  desc = "Restart from the top or bottom touchline." },
  { id = "penalty",   name = "Penalty",   desc = "12-yard penalty spot vs goalkeeper." },
}

-- Free-kick quick location presets for Set-Piece Lab.
DevScenarios.FK_LOCATIONS = {
  { id = "edge_d",     name = "Edge of Box (Central)", x = 855, y = 350 },
  { id = "left_arc",   name = "Left Inside Channel",   x = 870, y = 225 },
  { id = "right_arc",  name = "Right Inside Channel",  x = 870, y = 475 },
  { id = "wide_left",  name = "Wide Left Crossing",    x = 915, y = 115 },
  { id = "wide_right", name = "Wide Right Crossing",   x = 915, y = 585 },
  { id = "long_range", name = "Long Range (30m)",      x = 735, y = 350 },
}

--- Helper: find the first player matching team and optional role.
local function findPlayer(match, teamId, role)
  for i = 1, #match.players do
    local player = match.players[i]
    if player.team == teamId and (not role or player.role == role) then
      return player
    end
  end
  for i = 1, #match.players do
    if match.players[i].team == teamId then return match.players[i] end
  end
  return match.players[1]
end

--- Create and initialize a real Match configured for the requested scenario preset.
--- Never updates tournament standings, league tables, or saved career records.
--- @param presetId string One of DevScenarios.PRESETS[].id
--- @param config table Scenario configuration (homeTeamIndex, awayTeamIndex, etc.)
--- @return table match A real, playable Match instance with `match.isDevScenario = true`.
function DevScenarios.startScenario(presetId, config)
  config = config or {}
  local teamList = Teams.LIST or Teams
  local homeTeam = teamList[config.homeTeamIndex or 1] or teamList[1]
  local awayTeam = teamList[config.awayTeamIndex or 2] or teamList[2]

  local match = Match.new(homeTeam, awayTeam, {
    skipIntro = true,
    weather = config.weatherId or "sunny",
    stadium = config.stadiumId or "arena",
  })

  -- Isolation flag: guarantees no tournament/career stats are ever written.
  match.isDevScenario = true
  match.devScenarioId = presetId or "kickoff"
  match.score[1] = config.homeScore or 0
  match.score[2] = config.awayScore or 0
  if config.matchTimeSeconds and config.matchTimeSeconds > 0 then
    match.clock = config.matchTimeSeconds
  end
  if config.controlledTeam == 0 then
    match.aiOnly = true
  end

  local ball = match.ball
  local midX, midY = Match.W * 0.5, Match.H * 0.5

  if presetId == "kickoff" then
    match.phase = "play"
    ball.x, ball.y, ball.z = midX, midY, 0
    ball.vx, ball.vy, ball.vz = 0, 0, 0

  elseif presetId == "attack_half" then
    match.phase = "play"
    local striker = findPlayer(match, 1, "FWD")
    striker.x, striker.y = Match.W * 0.72, midY - 24
    ball.x, ball.y, ball.z = striker.x + 8, striker.y, 0
    ball.owner = striker
    match.ctrl = striker

  elseif presetId == "one_on_one" then
    match.phase = "play"
    local striker = findPlayer(match, 1, "FWD")
    local keeper = findPlayer(match, 2, "GK")
    striker.x, striker.y = Match.W * 0.76, midY
    keeper.x, keeper.y = Match.W - 56, midY
    -- Push opposing defenders behind the striker so it is a true 1v1
    for i = 1, #match.players do
      local p = match.players[i]
      if p.team == 2 and p.role ~= "GK" then
        p.x = math.min(p.x, Match.W * 0.60)
      end
    end
    ball.x, ball.y, ball.z = striker.x + 8, striker.y, 0
    ball.owner = striker
    match.ctrl = striker

  elseif presetId == "defending" then
    match.phase = "play"
    local awayStriker = findPlayer(match, 2, "FWD")
    awayStriker.x, awayStriker.y = Match.W * 0.30, midY + 18
    ball.x, ball.y, ball.z = awayStriker.x - 8, awayStriker.y, 0
    ball.owner = awayStriker
    local homeDef = findPlayer(match, 1, "DEF")
    homeDef.x, homeDef.y = Match.W * 0.22, midY + 10
    match.ctrl = homeDef

  elseif presetId == "penalty" then
    DevScenarios.setupSetPiece(match, "penalty", 1, Match.W - 118, midY)

  elseif presetId == "fk_central" then
    DevScenarios.setupSetPiece(match, "free_kick", 1, 855, midY)

  elseif presetId == "fk_left" then
    DevScenarios.setupSetPiece(match, "free_kick", 1, 900, 125)

  elseif presetId == "fk_right" then
    DevScenarios.setupSetPiece(match, "free_kick", 1, 900, Match.H - 125)

  elseif presetId == "corner_left" then
    DevScenarios.setupSetPiece(match, "corner", 1, Match.W - 14, 24)

  elseif presetId == "corner_right" then
    DevScenarios.setupSetPiece(match, "corner", 1, Match.W - 14, Match.H - 24)

  elseif presetId == "goal_kick" then
    DevScenarios.setupSetPiece(match, "goal_kick", 1, 56, midY)

  elseif presetId == "throw_in" then
    DevScenarios.setupSetPiece(match, "throw_in", 1, Match.W * 0.68, 22)

  elseif presetId == "extra_time" then
    match.phase = "play"
    match.half = 3
    match.clock = 90 * 60
    match.score[1] = math.max(1, config.homeScore or 1)
    match.score[2] = match.score[1]

  elseif presetId == "penalty_shootout" then
    match.score[1] = math.max(1, config.homeScore or 1)
    match.score[2] = match.score[1]
    DevScenarios.setupSetPiece(match, "penalty", 1, Match.W - 118, midY)
    match.isShootoutScenario = true
  end

  return match
end

--- Configure a real set piece on an existing Match using the real Match set-piece system.
--- @param match table Real Match instance.
--- @param setPieceType string free_kick | corner | goal_kick | throw_in | penalty
--- @param attackingTeam number 1 (Home) or 2 (Away).
--- @param x number Pitch X coordinate.
--- @param y number Pitch Y coordinate.
function DevScenarios.setupSetPiece(match, setPieceType, attackingTeam, x, y)
  if not match then return end
  local team = (attackingTeam == 2) and 2 or 1
  local clampedX = MathUtils.clamp(x or (Match.W * 0.75), 32, Match.W - 32)
  local clampedY = MathUtils.clamp(y or (Match.H * 0.5), 22, Match.H - 22)

  -- Delegate directly to Match's real set-piece setup if available
  if setPieceType == "penalty" then
    local spotX = (team == 1) and (Match.W - 118) or 118
    if Match.startSetPiece then
      Match.startSetPiece(match, "penalty", team, spotX, Match.H * 0.5)
    else
      match.phase = "setpiece"
      match.setPiece = { kind = "penalty", team = team, x = spotX, y = Match.H * 0.5 }
      match.ball.x, match.ball.y, match.ball.z = spotX, Match.H * 0.5, 0
      match.ball.vx, match.ball.vy, match.ball.vz = 0, 0, 0
      match.ball.owner = nil
    end
  elseif setPieceType == "corner" then
    local cornerX = (team == 1) and (Match.W - 14) or 14
    local cornerY = (clampedY < Match.H * 0.5) and 24 or (Match.H - 24)
    if Match.startSetPiece then
      Match.startSetPiece(match, "corner", team, cornerX, cornerY)
    else
      match.phase = "setpiece"
      match.setPiece = { kind = "corner", team = team, x = cornerX, y = cornerY }
      match.ball.x, match.ball.y, match.ball.z = cornerX, cornerY, 0
      match.ball.vx, match.ball.vy, match.ball.vz = 0, 0, 0
      match.ball.owner = nil
    end
  elseif setPieceType == "goal_kick" then
    local gkX = (team == 1) and 56 or (Match.W - 56)
    if Match.startSetPiece then
      Match.startSetPiece(match, "goalkick", team, gkX, Match.H * 0.5)
    else
      match.phase = "setpiece"
      match.setPiece = { kind = "goalkick", team = team, x = gkX, y = Match.H * 0.5 }
      match.ball.x, match.ball.y, match.ball.z = gkX, Match.H * 0.5, 0
      match.ball.vx, match.ball.vy, match.ball.vz = 0, 0, 0
      match.ball.owner = nil
    end
  elseif setPieceType == "throw_in" then
    local touchY = (clampedY < Match.H * 0.5) and 22 or (Match.H - 22)
    if Match.startSetPiece then
      Match.startSetPiece(match, "throwin", team, clampedX, touchY)
    else
      match.phase = "setpiece"
      match.setPiece = { kind = "throwin", team = team, x = clampedX, y = touchY }
      match.ball.x, match.ball.y, match.ball.z = clampedX, touchY, 0
      match.ball.vx, match.ball.vy, match.ball.vz = 0, 0, 0
      match.ball.owner = nil
    end
  else
    -- Direct free kick
    if Match.startSetPiece then
      Match.startSetPiece(match, "freekick", team, clampedX, clampedY)
    else
      match.phase = "setpiece"
      match.setPiece = { kind = "freekick", team = team, x = clampedX, y = clampedY }
      match.ball.x, match.ball.y, match.ball.z = clampedX, clampedY, 0
      match.ball.vx, match.ball.vy, match.ball.vz = 0, 0, 0
      match.ball.owner = nil
    end
  end
end

--- Inspect the current set-piece geometry (ball, wall, attackers, defenders, GK).
--- @param match table Real Match instance.
--- @return table summary
function DevScenarios.inspectSetPiece(match)
  if not match then return {} end
  local sp = match.setPiece or {}
  local wallPlayers = {}
  local attackers = {}
  local defenders = {}
  local goalkeeper = nil
  local atkTeam = sp.team or 1

  for i = 1, #match.players do
    local p = match.players[i]
    if p.team == atkTeam then
      attackers[#attackers + 1] = { name = p.name, role = p.role, x = p.x, y = p.y }
    else
      if p.role == "GK" then
        goalkeeper = { name = p.name, x = p.x, y = p.y }
      elseif p.wallIdx or p.inWall then
        wallPlayers[#wallPlayers + 1] = { name = p.name, x = p.x, y = p.y }
      else
        defenders[#defenders + 1] = { name = p.name, role = p.role, x = p.x, y = p.y }
      end
    end
  end

  local goalX = (atkTeam == 1) and Match.W or 0
  local targetAngle = MathUtils.angleBetween(match.ball.x, match.ball.y, goalX, Match.H * 0.5)

  return {
    kind = sp.kind or "none",
    attackingTeam = atkTeam,
    ballX = match.ball.x,
    ballY = match.ball.y,
    wallCount = #wallPlayers,
    wallPlayers = wallPlayers,
    attackerCount = #attackers,
    defenderCount = #defenders,
    goalkeeper = goalkeeper,
    targetAngleDeg = MathUtils.radiansToDegrees(targetAngle),
  }
end

return DevScenarios
