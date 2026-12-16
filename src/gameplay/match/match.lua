-- Match simulation (no drawing). 11v11 arcade football with 5 tactical AI styles, set pieces & 3D goal/net physics.
-- Team 1 attacks RIGHT (goal at x=W), team 2 attacks LEFT. The human (if any) is team 1.

-- Todo:
-- 1. Make sure that the human can be in the away team too

local M                                   = {}
M.__index                                 = M

M.BALANCE                                 = {
    playerSpeed = 0.92,
    sprintBonus = 0.28,
    acceleration = 6.6,
    turnRate = 12.5,
    aiSpeed = 0.90,
    aiDecision = 1.02,
    keeperReaction = 3.0,
    recovery = 1.04,
    groundPass = 1.00,
    throughPass = 0.89,
    loftPass = 0.82,
    shotSpeed = 0.98,
    groundFriction = 1.45,
    groundLinearDrag = 12,
    airResistance = 0.14,
    airLinearDrag = 2
}

local AI                                  = require("src.ai.core.player_ai")
local Env                                 = require("src.data.environment")
local Attr                                = require("src.gameplay.players.attributes.attributes")
local Str                                 = require("src.ai.core.strengths")
local SubsAI                              = require("src.ai.core.subs_ai")
local Skills                              = require("src.gameplay.players.skills.skill_moves")
local Catalog                             = require("src.gameplay.players.attributes.catalog")
local Offside                             = require("src.gameplay.rules.offside.offside")
local BallPhysics                         = require("src.physics.ball.ball_physics")
local Shooting                            = require("src.gameplay.ball.shooting")
local Pitch                               = require("src.gameplay.match.pitch")
local Vec                                 = require("src.physics.vectors.vector2d")
local Roll                                = require("src.physics.ball.ground_roll")
local W, H                                = Pitch.W, Pitch.H
local GOAL_HALF, GOAL_H, GOAL_D           = Pitch.GOAL_HALF, Pitch.GOAL_H, Pitch.GOAL_D
local PEN_W, PEN_HALF                     = Pitch.PEN_W, Pitch.PEN_HALF
local POST_R, BAR_R                       = Pitch.POST_R, Pitch.BAR_R
local DEF_HEAD_H, DEF_BODY_R              = Pitch.DEF_HEAD_H, Pitch.DEF_BODY_R
local TEAM_SIZE                           = Pitch.TEAM_SIZE

M.W, M.H, M.GOAL_HALF, M.GOAL_H, M.GOAL_D = W, H, GOAL_HALF, GOAL_H, GOAL_D
M.PEN_W, M.PEN_HALF, M.TEAM_SIZE          = PEN_W, PEN_HALF, TEAM_SIZE
M.DEF_HEAD_H, M.DEF_BODY_R                = DEF_HEAD_H, DEF_BODY_R

-- 12 selectable real-world formations (each has 11 {x, y} coords + 11 roles)
M.FORMATION_KEYS                          = {
    "4-4-2", "4-3-3", "4-2-3-1", "3-5-2", "3-4-3", "5-3-2",
    "5-4-1", "4-1-4-1", "4-4-2 D", "4-5-1", "4-2-4", "3-4-1-2",
}

M.FORMATIONS                              = {
    ["4-4-2"] = {
        pos = { { 0.025, 0.50 }, { 0.17, 0.16 }, { 0.15, 0.38 }, { 0.15, 0.62 }, { 0.17, 0.84 },
            { 0.35,  0.15 }, { 0.33, 0.38 }, { 0.33, 0.62 }, { 0.35, 0.85 }, { 0.47, 0.37 }, { 0.47, 0.63 } },
        roles = { "GK", "DEF", "DEF", "DEF", "DEF", "MID", "MID", "MID", "MID", "FWD", "FWD" },
    },
    ["4-3-3"] = {
        pos = { { 0.025, 0.50 }, { 0.17, 0.16 }, { 0.15, 0.38 }, { 0.15, 0.62 }, { 0.17, 0.84 },
            { 0.33,  0.26 }, { 0.30, 0.50 }, { 0.33, 0.74 }, { 0.46, 0.18 }, { 0.48, 0.50 }, { 0.46, 0.82 } },
        roles = { "GK", "DEF", "DEF", "DEF", "DEF", "MID", "MID", "MID", "FWD", "FWD", "FWD" },
    },
    ["4-2-3-1"] = {
        pos = { { 0.025, 0.50 }, { 0.17, 0.15 }, { 0.15, 0.38 }, { 0.15, 0.62 }, { 0.17, 0.85 },
            { 0.28,  0.36 }, { 0.28, 0.64 }, { 0.40, 0.18 }, { 0.40, 0.50 }, { 0.40, 0.82 }, { 0.49, 0.50 } },
        roles = { "GK", "DEF", "DEF", "DEF", "DEF", "MID", "MID", "MID", "MID", "MID", "FWD" },
    },
    ["3-5-2"] = {
        pos = { { 0.025, 0.50 }, { 0.16, 0.26 }, { 0.14, 0.50 }, { 0.16, 0.74 },
            { 0.33,  0.12 }, { 0.30, 0.34 }, { 0.32, 0.50 }, { 0.30, 0.66 }, { 0.33, 0.88 }, { 0.47, 0.36 }, { 0.47, 0.64 } },
        roles = { "GK", "DEF", "DEF", "DEF", "MID", "MID", "MID", "MID", "MID", "FWD", "FWD" },
    },
    ["3-4-3"] = {
        pos = { { 0.025, 0.50 }, { 0.16, 0.25 }, { 0.14, 0.50 }, { 0.16, 0.75 },
            { 0.33,  0.14 }, { 0.31, 0.38 }, { 0.31, 0.62 }, { 0.33, 0.86 }, { 0.46, 0.18 }, { 0.48, 0.50 }, { 0.46, 0.82 } },
        roles = { "GK", "DEF", "DEF", "DEF", "MID", "MID", "MID", "MID", "FWD", "FWD", "FWD" },
    },
    ["5-3-2"] = {
        pos = { { 0.025, 0.50 }, { 0.19, 0.12 }, { 0.15, 0.31 }, { 0.14, 0.50 }, { 0.15, 0.69 }, { 0.19, 0.88 },
            { 0.33,  0.28 }, { 0.31, 0.50 }, { 0.33, 0.72 }, { 0.47, 0.37 }, { 0.47, 0.63 } },
        roles = { "GK", "DEF", "DEF", "DEF", "DEF", "DEF", "MID", "MID", "MID", "FWD", "FWD" },
    },
    ["5-4-1"] = {
        pos = { { 0.025, 0.50 }, { 0.19, 0.12 }, { 0.15, 0.31 }, { 0.14, 0.50 }, { 0.15, 0.69 }, { 0.19, 0.88 },
            { 0.34,  0.16 }, { 0.32, 0.38 }, { 0.32, 0.62 }, { 0.34, 0.84 }, { 0.48, 0.50 } },
        roles = { "GK", "DEF", "DEF", "DEF", "DEF", "DEF", "MID", "MID", "MID", "MID", "FWD" },
    },
    ["4-1-4-1"] = {
        pos = { { 0.025, 0.50 }, { 0.17, 0.15 }, { 0.15, 0.38 }, { 0.15, 0.62 }, { 0.17, 0.85 },
            { 0.26,  0.50 }, { 0.38, 0.15 }, { 0.37, 0.38 }, { 0.37, 0.62 }, { 0.38, 0.85 }, { 0.49, 0.50 } },
        roles = { "GK", "DEF", "DEF", "DEF", "DEF", "MID", "MID", "MID", "MID", "MID", "FWD" },
    },
    ["4-4-2 D"] = {
        pos = { { 0.025, 0.50 }, { 0.17, 0.15 }, { 0.15, 0.38 }, { 0.15, 0.62 }, { 0.17, 0.85 },
            { 0.27,  0.50 }, { 0.34, 0.26 }, { 0.34, 0.74 }, { 0.41, 0.50 }, { 0.48, 0.35 }, { 0.48, 0.65 } },
        roles = { "GK", "DEF", "DEF", "DEF", "DEF", "MID", "MID", "MID", "MID", "FWD", "FWD" },
    },
    ["4-5-1"] = {
        pos = { { 0.025, 0.50 }, { 0.17, 0.15 }, { 0.15, 0.38 }, { 0.15, 0.62 }, { 0.17, 0.85 },
            { 0.34,  0.12 }, { 0.32, 0.32 }, { 0.30, 0.50 }, { 0.32, 0.68 }, { 0.34, 0.88 }, { 0.48, 0.50 } },
        roles = { "GK", "DEF", "DEF", "DEF", "DEF", "MID", "MID", "MID", "MID", "MID", "FWD" },
    },
    ["4-2-4"] = {
        pos = { { 0.025, 0.50 }, { 0.17, 0.16 }, { 0.15, 0.38 }, { 0.15, 0.62 }, { 0.17, 0.84 },
            { 0.31,  0.36 }, { 0.31, 0.64 }, { 0.45, 0.14 }, { 0.48, 0.38 }, { 0.48, 0.62 }, { 0.45, 0.86 } },
        roles = { "GK", "DEF", "DEF", "DEF", "DEF", "MID", "MID", "FWD", "FWD", "FWD", "FWD" },
    },
    ["3-4-1-2"] = {
        pos = { { 0.025, 0.50 }, { 0.16, 0.26 }, { 0.14, 0.50 }, { 0.16, 0.74 },
            { 0.31,  0.14 }, { 0.29, 0.38 }, { 0.29, 0.62 }, { 0.31, 0.86 }, { 0.40, 0.50 }, { 0.48, 0.35 }, { 0.48, 0.65 } },
        roles = { "GK", "DEF", "DEF", "DEF", "MID", "MID", "MID", "MID", "MID", "FWD", "FWD" },
    },
}
local FORM                                = M.FORMATIONS["4-4-2"].pos
local ROLES                               = M.FORMATIONS["4-4-2"].roles

M.DIFF_KEYS                               = { "easy", "normal", "pro", "world_class" }
M.DIFFICULTIES                            = {
    easy        = { name = "Easy", spd = 0.94, tackle = 0.60, react = 0.28, shotErr = 1.45, passSpeed = 0.92, iq = 0.65, thinkInt = 0.22 },
    normal      = { name = "Normal", spd = 0.98, tackle = 0.85, react = 0.22, shotErr = 1.10, passSpeed = 1.00, iq = 0.90, thinkInt = 0.14 },
    pro         = { name = "Pro", spd = 1.01, tackle = 1.10, react = 0.16, shotErr = 0.85, passSpeed = 1.04, iq = 1.15, thinkInt = 0.09 },
    world_class = { name = "World Class", spd = 1.04, tackle = 1.30, react = 0.11, shotErr = 0.65, passSpeed = 1.08, iq = 1.35, thinkInt = 0.06 },
    -- Training Ground only (not in DIFF_KEYS): defenders shadow and block but never commit to a tackle.
    training_passive = { name = "Passive", spd = 0.86, tackle = 0, react = 0.34, shotErr = 1.6, passSpeed = 0.90, iq = 0.55, thinkInt = 0.28 },
}

M.TACTIC_KEYS                             = { "counter", "park_bus", "tiki_taka", "gegenpress", "long_ball" }
-- 5 distinct tactical styles assigned per team

M.TACTICS                                 = {
    counter = {
        name = "Counter",
        defLine = -0.10,
        atkPush = 0.16,
        pressers = 1,
        pressRange = 210,
        passFreq = 0.75,
        throughFreq = 0.72,
        longFreq = 0.32,
        tackleAgg = 0.90,
    },
    park_bus = {
        name = "Park Bus",
        defLine = -0.20,
        atkPush = -0.02,
        pressers = 1,
        pressRange = 150,
        passFreq = 0.55,
        throughFreq = 0.30,
        longFreq = 0.55,
        tackleAgg = 1.15,
    },
    tiki_taka = {
        name = "Tiki-Taka",
        defLine = 0.08,
        atkPush = 0.14,
        pressers = 2,
        pressRange = 225,
        passFreq = 1.65,
        throughFreq = 0.85,
        longFreq = 0.05,
        tackleAgg = 0.85,
    },
    gegenpress = {
        name = "Gegenpress",
        defLine = 0.14,
        atkPush = 0.18,
        pressers = 3,
        pressRange = 310,
        passFreq = 1.05,
        throughFreq = 0.65,
        longFreq = 0.18,
        tackleAgg = 1.35,
    },
    long_ball = {
        name = "Long Ball",
        defLine = -0.04,
        atkPush = 0.22,
        pressers = 1,
        pressRange = 195,
        passFreq = 0.60,
        throughFreq = 0.38,
        longFreq = 0.92,
        tackleAgg = 1.00,
    },
}

local rand                                = math.random
local atan2                               = math.atan2 or function(y, x) return math.atan(y, x) end

local clamp                               = require("src.physics.interpolation.interpolation").clamp
local len, norm, dist                     = Vec.length, Vec.normalize, Vec.distance
local groundTravel                        = Roll.travel
local function groundPassSpeed(distance) return Roll.speedFor(distance) * M.BALANCE.groundPass end

function M:atkDir(team)
    local base = (team == 1) and 1 or -1
    return self.swapEnds and -base or base
end

function M:ownGoalX(team) return (self:atkDir(team) > 0) and 0 or W end

function M:oppGoalX(team) return (self:atkDir(team) > 0) and W or 0 end

local inOwnBox                            = Pitch.inOwnBox

local function newStats()
    return {
        shots = 0,
        shotsOnTarget = 0,
        goals = 0,
        lobs = 0,
        passes = 0,
        passesCompleted = 0,
        tackles = 0,
        saves = 0,
        fouls = 0,
        yellowCards = 0,
        redCards = 0,
        offsides = 0,
        corners = 0,
        throwIns = 0,
        penalties = 0,
        injuries = 0
    }
end

local function newPlayer(side, slot, role, team, info)
    local pasStat = (info and info.pas) or (66 + team.rating.spd * 4)
    local defStat = (info and info.def) or (66 + team.rating.def * 4)
    local shtStat = (info and info.sht) or (66 + team.rating.sht * 4)
    local divStat = (info and info.div) or (66 + team.rating.def * 5)
    local attrs = (info and info.attrs) or Attr.generate(role, team.rating, (team.id or side) * 31 + slot, slot)
    return {
        team = side,
        slot = slot,
        actorSlot = slot,
        squadSlot = (info and info.squadSlot) or slot,
        pid = info and info.id, -- stable database player id (specialist assignments)
        role = role,
        name = (info and info.name) or (team.short .. " #" .. slot),
        ovr = info and info.ovr, -- database overall (for HUD/management screens)
        num = (info and info.num) or slot,
        powerup = info and info.powerup or nil,
        powerUsed = false,
        passes = 0,
        pas = pasStat,
        defStat = defStat,
        shtStat = shtStat,
        div = divStat,
        attrs = attrs,
        spd = ((info and info.spd) or (84 + 3.6 * team.rating.spd)) * M.BALANCE.playerSpeed,
        sht = clamp((shtStat - 50) / 9, 1, 5.5),
        def = clamp(((role == "GK" and divStat or defStat) - 50) / 9, 1, 5.5),
        x = 0,
        y = 0,
        vx = 0,
        vy = 0,
        dirx = (side == 1) and 1 or -1,
        diry = 0,
        state = "idle",
        t = 0,
        anim = (slot > TEAM_SIZE) and 0 or rand() * 2,
        noPickup = 0,
        slideCool = 0,
        stunT = 0,
        gain = 0,
        aiT = 0,
        charge = 0,
        passCharge = 0,
        throughCharge = 0,
        hold = 0,
        sdx = 1,
        sdy = 0,
        ddx = 0,
        ddy = 1,
        diveSpeed = 160,
        runTarget = nil,
        stamina = 1.0,
        yellowCards = 0,
        dismissed = false,
        injuryT = 0,
        cardT = 0,
    }
end

-- Human control. Team 1 is human when humans >= 1; team 2 as well when humans == 2 (LAN PvP).
-- Team 1's controlled player is self.ctrl, team 2's is self.ctrl2.
function M:isHumanTeam(team) return team <= self.humans end
function M:ctrlOf(team) if team == 1 then return self.ctrl end return self.ctrl2 end
function M:setCtrl(team, p) if team == 1 then self.ctrl = p else self.ctrl2 = p end end
function M:isCtrl(p)
    return p ~= nil and self.humans > 0 and (p == self.ctrl or (self.humans > 1 and p == self.ctrl2))
end

function M:diffFor(team)
    if self:isHumanTeam(team) then return M.DIFFICULTIES.normal end
    return M.DIFFICULTIES[self.difficulty or "normal"] or M.DIFFICULTIES.normal
end

function M:movementTuning(p, human)
    local ep = self.envPhys
    local spMul = ep and ep.playerSpeed or 1
    local acMul = ep and ep.playerAccel or 1
    local tnMul = ep and ep.playerTurn or 1
    if not (self.humans > 0 and not self:isHumanTeam(p.team) and not human) then
        return 1 * spMul, M.BALANCE.acceleration * acMul, M.BALANCE.turnRate * tnMul
    end
    local df = self:diffFor(p.team)
    local pace = clamp(0.78 + 0.10 * clamp((df.iq or 0.9) / 1.35, 0, 1)
        + ((p.spd or 95) - 95) * 0.0012, 0.78, 0.90)
    local acceleration = 3.0 + (df.iq or 0.9) * 0.25
    local turnRate = 4.2 + (df.iq or 0.9) * 0.9
    return pace * spMul, acceleration * acMul, turnRate * tnMul
end

M.HALF_OPTIONS = {
    { mins = 2, secs = 120, lbl = "2 MIN" },
    { mins = 4, secs = 240, lbl = "4 MIN" },
    { mins = 6, secs = 360, lbl = "6 MIN" },
}

M.DRAW_RULE_KEYS = { "draw", "et_pens", "pens" }
M.DRAW_RULES = {
    draw    = { name = "DRAW ALLOWED" },
    et_pens = { name = "EXTRA TIME + PENS" },
    pens    = { name = "DIRECT PENALTIES" },
}

function M.new(tA, tB, opts)
    opts = opts or {}
    local self = setmetatable({}, M)
    self.teams, self.humans, self.half = { tA, tB }, opts.humans or 0, opts.half or 60
    self.knockout = opts.knockout
    self.drawRule = opts.drawRule or (opts.knockout and "et_pens" or "draw")
    self.difficulty = opts.difficulty or "normal"
    self.weather = opts.weather or "sunny"
    self.venue = opts.venue or "packed_stadium"
    self.envPhys = Env.physics(self.weather, self.venue)
    self.powerupsEnabled = opts.powerups or false
    self.selectedAbility = opts.selectedAbility or nil
    self.abilityUsed, self.powerKickPasses = false, 0
    -- Arcade powers (World Cup only; main.lua passes loadouts). opts.powers = { [1] = slots, [2] = slots }.
    if opts.powers then self:setupPowers(opts.powers); self.powerPersona = opts.powerPersona or {} end
    self.freezeRemaining, self.powerKickCinematic = 0, 0
    self.specialShotKind = nil
    self.scheduledDuration = self.half * 2
    self.halftimeAt = self.half
    self.etHalf = self.half / 3 -- 15 match-minutes per extra-time half
    self.swapEnds = false
    self.score, self.clock, self.period, self.limit = { 0, 0 }, 0, 1, self.half
    self.stoppageMin = rand(1, 2)
    self.stoppageSec = self.stoppageMin * (self.half / 45)
    self.shootout = nil
    self.stats = { newStats(), newStats() }
    self.goalLog = {} -- { team, scorerName, scorerTeamId, assistName, assistTeamId, ownGoal, minute }
    self.events = {}
    self.audioEvents = {}
    self.tikiUses = { 0, 0 }
    self.timerUsed = { opts.timerUsed1 or false, opts.timerUsed2 or false }
    self.timeWarp = false
    self.players, self.chasers = {}, { {}, {} }
    self.ball = { x = W / 2, y = H / 2, z = 0, vx = 0, vy = 0, vz = 0, rot = 0, spin = 0 }
    self.net = { { bulge = 0, v = 0, y = H / 2, z = 12 }, { bulge = 0, v = 0, y = H / 2, z = 12 } }
    self.confettiSeq = 0
    self.lockT, self.time = 0, 0
    self.bench, self.substitutionsUsed, self.substitutedOut = { {}, {} }, { 0, 0 }, { {}, {} }
    self.shape = {}            -- [team] = per-slot {x, y} overriding the formation (manual positions, 10-man reshape)
    self.subQueue = { {}, {} } -- substitutions confirmed during play, made at the next stoppage
    self.subEvents = {}        -- { team, out, inn } for the substitution notice
    for side = 1, 2 do
        local team = self.teams[side]
        local form = self:formationOf(side)
        for i = 1, TEAM_SIZE do
            local info, role = team.squad and team.squad[i], form.roles[i]
            self.players[#self.players + 1] = newPlayer(side, i, role, team, info)
        end
        for i = TEAM_SIZE + 1, TEAM_SIZE + 5 do
            local info = team.squad and team.squad[i]
            local benchInfo = info or
                {
                    name = team.short .. " Reserve " .. (i - TEAM_SIZE),
                    num = 30 + i - TEAM_SIZE - 1,
                    role = ({ "GK", "DEF", "DEF", "MID", "FWD" })[i - TEAM_SIZE]
                }
            self.bench[side][#self.bench[side] + 1] = newPlayer(side, i, benchInfo.role, team, benchInfo)
        end
    end
    self.initKickoff = opts.kickoff or 1
    self.fastSim = opts.fastSim or false
    self.roundName = opts.roundName or "FRIENDLY"
    self.broadcast = opts.broadcast or nil
    self.closeChanceSeq = 0
    self.lastCloseChance = nil
    self.outOfPlay = nil
    self.outOfPlayState = "BALL_IN_PLAY"
    self.outOfPlaySeq = 0
    if opts.intro then
        self:startIntro()
    else
        self:resetKickoff(self.initKickoff)
    end
    self:captainOf(1); self:captainOf(2)
    return self
end

M.INTRO_DUR = 15.0

function M:startIntro()
    self.phase = "intro"
    self.introT = 0
    self.phaseT = M.INTRO_DUR
    self.banner = nil
    local b = self.ball
    b.x, b.y, b.z, b.vx, b.vy, b.vz, b.owner, b.spin, b.arc = W / 2, H / 2, 0, 0, 0, 0, nil, 0, nil
    for _, p in ipairs(self.players) do
        local colX = (p.team == 1) and (W / 2 - 14) or (W / 2 + 14)
        p.x = colX
        p.y = -32 - p.slot * 16
        p.vx, p.vy = 0, 0
        p.dirx, p.diry = 0, 1
        p.state, p.t, p.anim = "idle", 0, 0
        p.celeAnim = nil
    end
end

function M:skipIntro()
    if self.phase ~= "intro" then return end
    self:resetKickoff(self.initKickoff or 1)
end

function M:updateIntro(dt)
    self.introT = (self.introT or 0) + dt
    self.phaseT = math.max(0, M.INTRO_DUR - self.introT)
    if self.introT >= M.INTRO_DUR then
        self:resetKickoff(self.initKickoff or 1)
        return
    end
    local t = self.introT
    -- 4.0s .. 8.5s: Teams march out of the top-center tunnel and fan into pre-match lineup rows!
    for _, p in ipairs(self.players) do
        p.anim = p.anim + dt
        local colX = (p.team == 1) and (W / 2 - 14) or (W / 2 + 14)
        local lineX = (p.team == 1) and (W / 2 - 28 - (p.slot - 1) * 18) or (W / 2 + 28 + (p.slot - 1) * 18)
        local lineY = H / 2 - 22
        if t < 4.0 then
            p.x, p.y = colX, -32 - p.slot * 16
            p.state, p.dirx, p.diry = "idle", 0, 1
        else
            local walkT = t - 4.0
            local delay = (p.slot - 1) * 0.14
            if walkT < delay then
                p.x, p.y = colX, -32 - p.slot * 16
                p.state, p.dirx, p.diry = "idle", 0, 1
            else
                -- Waypoint 1: emerge straight out of tunnel to (colX, lineY), Waypoint 2: fan to (lineX, lineY)
                local tx, ty = (p.y < lineY - 8) and colX or lineX, lineY
                local dx, dy = tx - p.x, ty - p.y
                local d = len(dx, dy)
                if d > 3 then
                    local spd = 128
                    local step = math.min(d, spd * dt)
                    p.x, p.y = p.x + dx / d * step, p.y + dy / d * step
                    p.dirx, p.diry = dx / d, dy / d
                    p.state = "run"
                else
                    p.x, p.y = lineX, lineY
                    p.dirx, p.diry = 0, 1 -- face broadcast camera for anthem/lineup!
                    p.state = "idle"
                end
            end
        end
    end
end

function M:get(team, slot)
    for _, p in ipairs(self.players) do if p.team == team and p.slot == slot then return p end end
end

-- Players still in the game (sent-off / training-parked players excluded). Used by repositioning loops.
function M:onPitch()
    local out = {}
    for _, p in ipairs(self.players) do if not p.dismissed then out[#out + 1] = p end end
    return out
end

function M:activeCount(team)
    local n = 0
    for slot = 1, TEAM_SIZE do
        local p = self:get(team, slot)
        if p and not p.dismissed then n = n + 1 end
    end
    return n
end

function M:home(p)
    local f = self:shapeOf(p.team)[p.slot]
    return ((self:atkDir(p.team) > 0) and f[1] or (1 - f[1])) * W, f[2] * H
end

function M:say(text, dur) self.banner = { text = text, t = dur or 2 } end

function M:queueAudio(name, volume, source, extra)
    local ev = {
        name = name, volume = volume, x = source and source.x or nil, y = source and source.y or nil,
    }
    if extra then for k, v in pairs(extra) do ev[k] = v end end
    self.audioEvents[#self.audioEvents + 1] = ev
    if #self.audioEvents > 24 then table.remove(self.audioEvents, 1) end
end

function M:recordEvent(kind, text, team, source)
    self.events[#self.events + 1] = { kind = kind, text = text, team = team, clock = self.clock }
    if #self.events > 32 then table.remove(self.events, 1) end
    local cue = ({ goal = "goal", foul = "foul_whistle", save = "save" })[kind]
    if cue then
        local extra = nil
        if kind == "goal" then
            local b = self.ball
            local spd = b and len(b.vx or 0, b.vy or 0) or 320
            extra = { team = team, power = clamp(spd / 480, 0.28, 1.0) }
        end
        self:queueAudio(cue, kind == "save" and 0.7 or 0.9, source, extra)
        if kind == "goal" then
            self:queueAudio("celebration", 0.9, source)
            self:queueAudio("net", 0.8, source)
        end
    end
end

function M:recordCompletedPass(passer, receiver)
    if not passer or not receiver or passer == receiver or passer.team ~= receiver.team then return false end
    local team = receiver.team
    if self.stats[team] then self.stats[team].passesCompleted = self.stats[team].passesCompleted + 1 end
    passer.passes = (passer.passes or 0) + 1
    -- Track final qualifying pass for accurate assist attribution!
    receiver.lastPasser = passer
    receiver.lastPassTime = self.time
    self:queueAudio("crowd_applause", 0.28, receiver)
    if self.powers then self:notePowerPass(team) end
    if team == 1 and (self.selectedAbility == "power_kick" or self.selectedAbility == "power_shot") then
        self.powerKickPasses = math.min(5, self.powerKickPasses + 1)
        if self.powerKickPasses == 5 then self:say("POWER SHOT READY!", 1.8) end
    end
    return true
end

function M:opponentActive()
    local b = self.ball
    if b.owner and b.owner.team == 2 then return b.owner end
    local best, bd
    for slot = 1, TEAM_SIZE do
        local p = self:get(2, slot)
        local d = (p and not p.dismissed) and dist(p, b)
        if d and (not bd or d < bd) then best, bd = p, d end
    end
    return best
end

-- Match clock breakdown with realistic stoppage time (45+2, 90+3, 105+1, 120+2)
function M:clockInfo()
    local minPerSec = 45 / self.half
    local regBase = (self.period == 1 and 45) or (self.period == 2 and 90) or (self.period == 3 and 105) or 120
    local over = math.max(0, self.clock - self.limit)
    if over > 0 then
        return regBase, math.max(1, math.ceil(over * minPerSec)), self.stoppageMin or 0
    end
    local mins = math.floor(self.clock * minPerSec)
    return math.min(regBase, mins), 0, 0
end

function M:endPeriod()
    if self.period == 1 then
        self:queueAudio("halftime", 0.8)
        self.period, self.limit = 2, self.scheduledDuration
        self.stoppageMin = rand(2, 4)
        self.stoppageSec = self.stoppageMin * (self.half / 45)
        self.phase, self.phaseT, self.after = "break", 2.6, function()
            self.swapEnds = true
            self:resetKickoff(2)
        end
        self:say("HALF TIME", 2.4)
    elseif self.period == 2 then
        if self.score[1] ~= self.score[2] or self.drawRule == "draw" then
            self.phase = "over"
            self:say((self.score[1] == self.score[2]) and "FULL TIME - DRAW" or "FULL TIME", 99)
            self:queueAudio("fulltime", 0.94)
        elseif self.drawRule == "pens" then
            self:startShootout()
        else
            -- Extra Time: 2 x 15-minute halves!
            self:queueAudio("whistle", 0.85)
            self.period = 3
            self.clock = self.scheduledDuration
            self.limit = self.scheduledDuration + self.etHalf
            self.stoppageMin = rand(1, 2)
            self.stoppageSec = self.stoppageMin * (self.half / 45)
            self.phase, self.phaseT, self.after = "break", 2.4, function()
                self.swapEnds = false
                self:resetKickoff(1)
            end
            self:say("EXTRA TIME", 2.2)
        end
    elseif self.period == 3 then
        self:queueAudio("halftime", 0.8)
        self.period = 4
        self.clock = self.scheduledDuration + self.etHalf
        self.limit = self.scheduledDuration + self.etHalf * 2
        self.stoppageMin = rand(1, 2)
        self.stoppageSec = self.stoppageMin * (self.half / 45)
        self.phase, self.phaseT, self.after = "break", 2.2, function()
            self.swapEnds = true
            self:resetKickoff(2)
        end
        self:say("ET HALF TIME", 2.0)
    else
        if self.score[1] ~= self.score[2] then
            self.phase = "over"; self:say("FULL TIME (AET)", 99)
            self:queueAudio("fulltime", 0.94)
        else
            self:startShootout()
        end
    end
end

function M:update(dt, input, input2)
    input = input or {}
    input2 = input2 or {}   -- team 2's human input (LAN PvP only, humans == 2)
    self.time = self.time + dt
    for _, p in ipairs(self.players) do p.cardT = math.max(0, (p.cardT or 0) - dt) end
    if self.updateWalkOffs then self:updateWalkOffs(dt) end
    if self.redCardShow then
        self.redCardShow.t = self.redCardShow.t - dt
        if self.redCardShow.t <= 0 then self.redCardShow = nil end
    end
    self:updateSubstitutions()
    if self.banner then
        self.banner.t = self.banner.t - dt; if self.banner.t <= 0 then self.banner = nil end
    end
    local ph = self.phase
    if self.powers then self:updatePowers(dt); self:aiPowers(dt) end
    if self.freezeRemaining > 0 then
        self.freezeRemaining = math.max(0, self.freezeRemaining - dt)
        if self.freezeRemaining == 0 then
            for _, q in ipairs(self.players) do
                if q.team == 2 and q.state == "frozen" then
                    q.state, q.t, q.vx, q.vy = "idle", 0, 0, 0
                    q.aiT, q.runTarget, q.reactT = 0, nil, 0
                end
            end
        end
    end
    if ph == "over" then
        -- On-pitch post-match celebrations! Winners celebrate with confetti; losers react with disappointment.
        local s1, s2 = self.score[1] or 0, self.score[2] or 0
        local so = self.shootout
        local winTeam = (so and so.done and so.winner) or (s1 > s2 and 1 or (s2 > s1 and 2 or 0))
        if winTeam ~= 0 and not self.fastSim then
            if (self.postCeleT or 0) == 0 and winTeam == 1 then
                self.confettiSeq = (self.confettiSeq or 0) + 1
            end
            self.postCeleT = (self.postCeleT or 0) + dt
            -- Continuous victory confetti bursts over the celebrating team!
            if self.postCeleT < 5.0 and math.floor(self.postCeleT * 4) > math.floor((self.postCeleT - dt) * 4) then
                self.confetti = self.confetti or {}
                local tObj = self.teams and self.teams[winTeam]
                local c1 = tObj and tObj.kit and tObj.kit.shirt or { 1, 0.85, 0.2 }
                for _ = 1, 12 do
                    self.confetti[#self.confetti + 1] = {
                        x = W / 2 + (rand() - 0.5) * 320,
                        y = H / 2 - 80 + (rand() - 0.5) * 140,
                        vx = (rand() - 0.5) * 65,
                        vy = -35 - rand() * 55,
                        c = (rand() < 0.5) and c1 or { 1, 0.90, 0.25 },
                        life = 2.4 + rand() * 1.4,
                    }
                end
            end
            for _, p in ipairs(self.players) do
                p.anim, p.t = p.anim + dt, p.t + dt
                if not p.dismissed then
                    if p.team == winTeam then
                        -- Winners jog toward center circle & perform celebratory jumps/poses!
                        local tx = W / 2 + ((p.slot % 5) - 2) * 36
                        local ty = H / 2 + (math.floor((p.slot - 1) / 5) - 1) * 32
                        local dx, dy = tx - p.x, ty - p.y
                        local d = len(dx, dy)
                        if d > 22 then
                            p.x = clamp(p.x + (dx / d) * 95 * dt, 16, W - 16)
                            p.y = clamp(p.y + (dy / d) * 95 * dt, 16, H - 16)
                            p.dirx, p.diry = dx / d, dy / d
                            p.state = "run"
                        else
                            p.state = "cele"
                            p.celePose = true
                            p.celeAnim = p.celeAnim or
                                (({ "celebrate_siuuu", "celebrate_slide", "celebrate_airplane", "celebrate_backflip" })[(p.slot % 4) + 1])
                            p.dirx, p.diry = 0, 1
                        end
                    else
                        -- Losing players slow down with disappointed posture
                        p.vx, p.vy = 0, 0
                        p.state = "idle"
                        p.dirx, p.diry = 0, 1
                    end
                end
            end
        else
            for _, p in ipairs(self.players) do p.anim = p.anim + dt end
        end
        -- Tick confetti particles during post-match celebration
        if self.confetti then
            for i = #self.confetti, 1, -1 do
                local c = self.confetti[i]
                c.x = c.x + (c.vx or 0) * dt
                c.y = c.y + (c.vy or 0) * dt
                c.vy = (c.vy or 0) + 65 * dt
                c.life = (c.life or 0) - dt
                if c.life <= 0 then table.remove(self.confetti, i) end
            end
        end
        return
    end
    if ph == "play" then
        if not self.trainingMode then
            self.clock = self.clock + dt * (self.timeWarp and 4 or 1)
        end
        if self.powerKickCinematic > 0 then self.powerKickCinematic = math.max(0, self.powerKickCinematic - dt) end
        self.gkRush = (self.humans > 0 and input.gkRush and not (self.ball.owner and self.ball.owner.team == 1)) or false
        self.gkRush2 = (self.humans > 1 and input2.gkRush and not (self.ball.owner and self.ball.owner.team == 2)) or false
        if self.humans > 1 then
            self:selectControlled(input2, dt, 2)
            if input2.specialist and self.powers then   -- PvP joiner: host validates through the same path
                local ok, why = self:usePower(2, input2.specialist)
                if not ok then self:specNote(2, "fail", why) end
            end
        end
        if self.humans > 0 then
            self:selectControlled(input, dt)
            -- Human powerup activation (disabled when powerupsEnabled is false)
            if input.ability then self:activateAbility() end
            if input.specialist and self.powers then
                local ok, why = self:usePower(1, input.specialist)
                if not ok then self:say(why, 1.4) end
            end
            if self.powerupsEnabled and input.power then
                if self.ctrl and self.ball.owner == self.ctrl and self:canPowerShot(self.ctrl) then
                    self:triggerPowerShot(self.ctrl)
                elseif self:canTikiTaka(1) then
                    self:triggerTikiTaka(1)
                elseif self:canTimeWarp(1) then
                    self:triggerTimeWarp(1)
                end
            end
        end
        if self.phase ~= "play" then return end
        AI.updateContext(self, dt)
        self:computeChasers()
        for _, p in ipairs(self.players) do self:updatePlayer(p, dt, (p.team == 2 and self.humans > 1) and input2 or input) end
        self:separate()
        for _, p in ipairs(self.players) do
          if not p.dismissed then
            local minX, maxX = 10, W - 10
            local minY, maxY = 10, H - 10
            if p.role == "GK" then
                local leftG = self:atkDir(p.team) > 0
                minX, maxX = leftG and 10 or (W - PEN_W + 6), leftG and (PEN_W - 6) or (W - 10)
                minY, maxY = H / 2 - PEN_HALF + 8, H / 2 + PEN_HALF - 8
            end
            if p.x < minX then p.x, p.vx = minX, 0 elseif p.x > maxX then p.x, p.vx = maxX, 0 end
            if p.y < minY then p.y, p.vy = minY, 0 elseif p.y > maxY then p.y, p.vy = maxY, 0 end
          end
        end
        self:updateBall(dt)
        if self.ball.reboundT and self.ball.reboundT > 0 then self.ball.reboundT = math.max(0, self.ball.reboundT - dt) end
        if not self.trainingMode and self.phase == "play" and self.clock >= (self.limit + (self.stoppageSec or 0)) then
            self:endPeriod()
        end
    elseif ph == "shootout" then
        self:updateShootout(dt, input)
    elseif ph == "intro" then
        self:updateIntro(dt)
    elseif ph == "tikitaka" then
        self:updateTikiTaka(dt)
    elseif ph == "out_of_play" then
        self:updateOutOfPlay(dt)
    elseif ph == "setpiece" then
        self:updateSetPiece(dt, (self.setpiece and self.setpiece.team == 2 and self.humans > 1) and input2 or input)
    else
        local sp = self.scorerPlayer
        local corner = self.celeCorner
        for _, p in ipairs(self:onPitch()) do
            p.anim, p.t = p.anim + dt, p.t + dt
            if ph == "goal" and p == sp and corner then
                local dx, dy = corner.x - p.x, corner.y - p.y
                local d = len(dx, dy)
                if not p.celePose then
                    -- Sprint / wing-run toward the corner flag!
                    local spd = (p.celeAnim == "celebrate_airplane") and 140 or 165
                    if d > 36 and p.t < (p.celeRunT or 0.72) then
                        p.x = clamp(p.x + (dx / d) * spd * dt, 16, W - 16)
                        p.y = clamp(p.y + (dy / d) * spd * dt, 16, H - 16)
                        p.dirx, p.diry = dx / d, dy / d
                    else
                        -- Trigger iconic pose right near the corner flag!
                        p.celePose = true
                        p.state, p.t = "cele", 0
                        if p.celeAnim == "celebrate_slide" then
                            local nd = math.max(1, d)
                            p.vx, p.vy = (dx / nd) * 145, (dy / nd) * 145
                            p.dirx, p.diry = dx / nd, (dy / nd) * 0.35
                        elseif p.celeAnim == "celebrate_airplane" then
                            local nd = math.max(1, d)
                            p.vx, p.vy = (dx / nd) * 110, (dy / nd) * 110
                        else
                            -- SIUUU, Backflip, Ice Cold: face broadcast camera!
                            p.vx, p.vy = 0, 0
                            p.dirx, p.diry = 0, 1
                        end
                    end
                else
                    if p.vx ~= 0 or p.vy ~= 0 then
                        p.x = clamp(p.x + p.vx * dt, 16, W - 16)
                        p.y = clamp(p.y + p.vy * dt, 16, H - 16)
                        if p.celeAnim == "celebrate_slide" then
                            local damp = math.max(0, 1 - 1.75 * dt)
                            p.vx, p.vy = p.vx * damp, p.vy * damp
                        elseif p.celeAnim == "celebrate_airplane" then
                            p.vy = p.vy + math.sin(p.t * 6) * 130 * dt
                            p.dirx, p.diry = p.vx, p.vy * 0.25
                        end
                    end
                end
            elseif ph == "goal" and sp and p.team == sp.team and p.role ~= "GK" and dist(p, sp) > 36 and dist(p, sp) < 280 then
                -- Nearby teammates jog toward the scorer at the corner flag to celebrate!
                local dx, dy = sp.x - p.x, sp.y - p.y
                local d = math.max(1, len(dx, dy))
                p.x = clamp(p.x + (dx / d) * 85 * dt, 16, W - 16)
                p.y = clamp(p.y + (dy / d) * 85 * dt, 16, H - 16)
                p.dirx, p.diry = dx / d, dy / d
            end
        end
        if ph == "goal" then self:updateBall(dt) end
        self.phaseT = self.phaseT - dt
        if self.phaseT <= 0 then
            if ph == "kickoff" then
                self:startKickoffRestart(self.kickTeam)
            elseif ph == "goal" then
                if self.trainingMode and self.onTrainingGoalReset then
                    self.onTrainingGoalReset(self)
                else
                    self:resetKickoff(3 - self.scorer)
                end
            elseif ph == "break" then
                local f = self.after; self.after = nil; if f then f() end
            end
        end
    end
end

--- Converts elapsed real-world match seconds into the displayed football minute.
---
--- Formula:
---   displayedMinute = floor((elapsedRealSeconds / (2 * realHalfDurationSeconds)) * 90)
---
--- Example: with a 4-minute real half (self.half = 240s), 1 real minute equals 11.25 match minutes,
--- so halftime occurs cleanly at 45' and full time at 90' (plus stoppage time).
---
--- @return number Current displayed match minute (0..120+).
function M:minute()
    return math.floor(self.clock / (2 * self.half) * 90)
end

-- The rest of the Match class lives in one module per responsibility; each adds its methods to M.
for _, path in ipairs({
    "src.gameplay.tactics.team_shape",        -- formations, tactic tweaks, shape
    "src.gameplay.match.discipline",          -- fouls, cards, send-offs, captain
    "src.gameplay.match.substitutions",       -- subs window / queue / swap
    "src.gameplay.abilities.abilities",       -- power-ups and team specials
    "src.gameplay.abilities.powers.power_runtime", -- arcade power loadouts: the one activation path
    "src.gameplay.ball.ball_actions",         -- kicks, passes, shots, headers
    "src.gameplay.ball.pass_targeting",       -- assisted pass targets
    "src.gameplay.players.tackling",          -- tackles
    "src.gameplay.match.restarts",            -- kick-offs, ball out of play
    "src.gameplay.match.set_pieces",          -- free kicks, corners, penalties...
    "src.ai.controllers.match_ai",            -- AI controller for non-human players
    "src.gameplay.players.player_movement",   -- per-frame player update
    "src.gameplay.players.player_control",    -- controlled-player switching
    "src.gameplay.ball.ball_update",          -- per-frame ball, goals
    "src.gameplay.match.shootout",            -- penalty shoot-out
}) do require(path).install(M) end

return M
