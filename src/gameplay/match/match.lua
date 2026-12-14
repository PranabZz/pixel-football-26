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
local Offside                             = require("src.gameplay.rules.offside.offside")
local BallPhysics                         = require("src.gameplay.ball.physics.ball_physics")
local Shooting                            = require("src.gameplay.ball.shooting.shot")
local W, H                                = 1120, 660
local GOAL_HALF, GOAL_H, GOAL_D           = 50, 30, 24
local PEN_W, PEN_HALF                     = 148, 132
local POST_R, BAR_R                       = 4.5, 4.8
local DEF_HEAD_H, DEF_BODY_R              = 19.5, 6.5
local TEAM_SIZE                           = 11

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

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
local function len(x, y) return math.sqrt(x * x + y * y) end
local function norm(x, y)
    local l = len(x, y); if l < 1e-6 then return 0, 0, 0 end; return x / l, y / l, l
end
local function dist(a, b) return len(a.x - b.x, a.y - b.y) end
local function groundTravel(v)
    local k, c = 1.45, 12
    return v / k - c / (k * k) * math.log(1 + k * v / c)
end
local function groundPassSpeed(distance)
    local lo, hi = 110, 700
    for _ = 1, 18 do
        local mid = (lo + hi) * 0.5
        if groundTravel(mid) < distance then lo = mid else hi = mid end
    end
    return hi * M.BALANCE.groundPass
end

function M:atkDir(team)
    local base = (team == 1) and 1 or -1
    return self.swapEnds and -base or base
end

function M:ownGoalX(team) return (self:atkDir(team) > 0) and 0 or W end

function M:oppGoalX(team) return (self:atkDir(team) > 0) and W or 0 end

local function inOwnBox(self, p, x, y)
    local leftGoal = (self:atkDir(p.team) > 0)
    local inX = leftGoal and (x >= 0 and x <= PEN_W - 4) or (x >= W - PEN_W + 4 and x <= W)
    return inX and math.abs(y - H / 2) <= PEN_HALF - 4
end

function M:tacticOf(team)
    local t = self.teams[team]
    local key = (t and t.tactic) or "counter"
    return M.TACTICS[key] or M.TACTICS.counter
end

function M:formationOf(team)
    local t = self.teams[team]
    local key = (t and t.formation) or "4-4-2"
    return M.FORMATIONS[key] or M.FORMATIONS["4-4-2"], key
end

function M:applyFormation(team, key)
    local f = M.FORMATIONS[key]
    if not f then return end
    self.teams[team].formation = key
    for i = 1, TEAM_SIZE do
        local p = self:get(team, i)
        if p then p.role = f.roles[i] end
    end
end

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
        role = role,
        name = (info and info.name) or (team.short .. " #" .. slot),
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

function M:diffFor(team)
    if self.humans > 0 and team == 1 then return M.DIFFICULTIES.normal end
    return M.DIFFICULTIES[self.difficulty or "normal"] or M.DIFFICULTIES.normal
end

function M:movementTuning(p, human)
    local ep = self.envPhys
    local spMul = ep and ep.playerSpeed or 1
    local acMul = ep and ep.playerAccel or 1
    local tnMul = ep and ep.playerTurn or 1
    if not (self.humans > 0 and p.team ~= 1 and not human) then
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
    self.roundName = opts.roundName or "NEPAL CUP"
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

function M:substitutionWindow()
    return self.phase ~= "play" and self.phase ~= "intro" and self.phase ~= "over" and self.phase ~= "tikitaka"
end

function M:makeSubstitution(team, outSlot, benchIndex)
    if team ~= 1 and team ~= 2 then return false, "Invalid team" end
    if not self:substitutionWindow() then return false, "Wait for a stoppage" end
    if (self.substitutionsUsed[team] or 0) >= 3 then return false, "No substitutions remaining" end
    local outgoing, incoming = self:get(team, outSlot), self.bench[team] and self.bench[team][benchIndex]
    if not outgoing or outgoing.dismissed then return false, "Player is unavailable" end
    if not incoming then return false, "Select a bench player" end
    local index
    for i, p in ipairs(self.players) do
        if p == outgoing then
            index = i; break
        end
    end
    if not index then return false, "Player is unavailable" end
    incoming.team, incoming.slot, incoming.role = team, outSlot, outgoing.role
    incoming.x, incoming.y, incoming.dirx, incoming.diry = outgoing.x, outgoing.y, outgoing.dirx, outgoing.diry
    incoming.vx, incoming.vy, incoming.state, incoming.t = 0, 0, "idle", 0
    incoming.runTarget, incoming.stunT, incoming.noPickup = nil, 0, 0
    incoming.charge, incoming.passCharge, incoming.throughCharge = 0, 0, 0
    incoming.dismissed, incoming.keeperHands, incoming.gain, incoming.aiT = false, false, 0, 0
    self.substitutedOut[team][#self.substitutedOut[team] + 1] = outgoing
    self.players[index] = incoming
    table.remove(self.bench[team], benchIndex)
    self.substitutionsUsed[team] = self.substitutionsUsed[team] + 1
    if self.ctrl == outgoing then self.ctrl = incoming end
    if self.ball.owner == outgoing then self.ball.owner = incoming end
    if self.ball.passTarget == outgoing then self.ball.passTarget = incoming end
    if self.ball.passFrom == outgoing then self.ball.passFrom = incoming end
    if self.ball.lastTouch == outgoing then self.ball.lastTouch = incoming end
    if self.ball.releaseBy == outgoing then self.ball.releaseBy = incoming end
    if self.ball.offsidePlayers and self.ball.offsidePlayers[outgoing] then
        self.ball.offsidePlayers[incoming] = self.ball.offsidePlayers[outgoing]
        self.ball.offsidePlayers[outgoing] = nil
    end
    if self.setpiece and self.setpiece.taker == outgoing then self.setpiece.taker = incoming end
    if self.setpiece and self.setpiece.wall then
        for i, p in ipairs(self.setpiece.wall) do if p == outgoing then self.setpiece.wall[i] = incoming end end
    end
    for _, teamChasers in ipairs(self.chasers) do
        for i, p in ipairs(teamChasers) do if p == outgoing then teamChasers[i] = incoming end end
    end
    return true, incoming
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
    local form = self:formationOf(p.team)
    local f = form.pos[p.slot]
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
    if team == 1 and (self.selectedAbility == "power_kick" or self.selectedAbility == "power_shot") then
        self.powerKickPasses = math.min(5, self.powerKickPasses + 1)
        if self.powerKickPasses == 5 then self:say("POWER SHOT READY!", 1.8) end
    end
    return true
end

function M:whistleFoul(offender, victim, x, y, reason, severity)
    if self.phase ~= "play" then return false end
    local team = victim.team
    self.stats[offender.team].fouls = self.stats[offender.team].fouls + 1
    self:recordEvent("foul", offender.name .. " — " .. reason, offender.team)
    local cardText
    if severity >= 3 then
        offender.dismissed, offender.cardT, offender.cardRed = true, 2.2, true
        offender.state, offender.vx, offender.vy = "dismissed", 0, 0
        self.stats[offender.team].redCards = self.stats[offender.team].redCards + 1
        cardText = "RED CARD — " .. offender.name
        self:recordEvent("red", cardText, offender.team)
    elseif severity >= 2 then
        offender.yellowCards = (offender.yellowCards or 0) + 1
        self.stats[offender.team].yellowCards = self.stats[offender.team].yellowCards + 1
        offender.cardT, offender.cardRed = 2.2, false
        cardText = "YELLOW CARD — " .. offender.name
        if offender.yellowCards >= 2 then
            offender.dismissed, offender.cardRed = true, true
            offender.state, offender.vx, offender.vy = "dismissed", 0, 0
            self.stats[offender.team].redCards = self.stats[offender.team].redCards + 1
            cardText = "SECOND YELLOW — RED CARD — " .. offender.name
            self:recordEvent("red", cardText, offender.team)
        else
            self:recordEvent("yellow", cardText, offender.team)
        end
    end

    local isPenalty = inOwnBox(self, offender, x, y)
    if isPenalty then self.stats[team].penalties = self.stats[team].penalties + 1 end
    self.foulSeq = (self.foulSeq or 0) + 1
    self.lastFoul = {
        seq = self.foulSeq,
        offenderTeam = offender.team,
        offenderSlot = offender.slot,
        offenderName = offender.name,
        victimTeam = victim.team,
        victimSlot = victim.slot,
        victimName = victim.name,
        x = x,
        y = y,
        reason = reason,
        severity = severity,
        isPenalty = isPenalty,
        cardText = cardText,
    }
    self:startSetPiece(isPenalty and "penalty" or "freekick", team, x, y,
        isPenalty and "PENALTY!" or "FREE KICK!")
    self:say(isPenalty and ("PENALTY! — " .. offender.name .. ": " .. reason)
        or (cardText and (cardText .. " — " .. reason)) or (offender.name .. " — " .. reason), 2.6)
    return true
end

-- Opponent's active player (ball carrier if team 2 has ball, else nearest opponent to ball)
function M:opponentActive()
    local b = self.ball
    if b.owner and b.owner.team == 2 then return b.owner end
    local best, bd
    for slot = 1, TEAM_SIZE do
        local p = self:get(2, slot)
        local d = dist(p, b)
        if not bd or d < bd then best, bd = p, d end
    end
    return best
end

-- Swap two players' identities/names/numbers/stamina in a team's XI (used by Team Management)
function M:swapPlayers(team, slotA, slotB)
    if slotA == slotB or slotA < 1 or slotB < 1 or slotA > TEAM_SIZE or slotB > TEAM_SIZE then return end
    local a, b = self:get(team, slotA), self:get(team, slotB)
    a.name, b.name = b.name, a.name
    a.num, b.num = b.num, a.num
    a.stamina, b.stamina = b.stamina, a.stamina
    a.powerup, b.powerup = b.powerup, a.powerup
    a.powerUsed, b.powerUsed = b.powerUsed, a.powerUsed
    a.passes, b.passes = b.passes, a.passes
    a.pas, b.pas = b.pas, a.pas
    a.defStat, b.defStat = b.defStat, a.defStat
    a.shtStat, b.shtStat = b.shtStat, a.shtStat
    a.div, b.div = b.div, a.div
    local sq = self.teams[team].squad
    if sq and sq[slotA] and sq[slotB] then
        sq[slotA], sq[slotB] = sq[slotB], sq[slotA]
    end
end

---------------------------------------------------------------- POWERUPS (3 signature abilities)
function M:hasPowerup(team, kind)
    for slot = 1, TEAM_SIZE do
        if self:get(team, slot).powerup == kind then return self:get(team, slot) end
    end
    return nil
end

-- 1. Shooting Power: once per game if this player completed > 5 passes -> shoot from anywhere & score!
function M:canPowerShot(p)
    return p and p.powerup == "power_shot" and not p.powerUsed and (p.passes or 0) > 5
end

function M:triggerPowerShot(p)
    if not self:canPowerShot(p) then return false end
    p.powerUsed = true
    local gx = self:oppGoalX(p.team)
    local side = (rand() < 0.5) and -1 or 1
    local ty = H / 2 + side * (GOAL_HALF - 12)
    local dx, dy = norm(gx - p.x, ty - p.y)
    p.dirx, p.diry = dx, dy
    p.state, p.t, p.struck, p.kickAnim = "kick", 0.12, true, "kick"
    local b = self.ball
    b.owner, b.lastTouch, b.passFrom = nil, p, nil
    b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil
    b.x, b.y, b.z = p.x + dx * 8, p.y + dy * 8, 8
    b.vx, b.vy, b.vz = dx * 760, dy * 760, 0
    b.powerShot = true
    p.noPickup = 0.45
    self.stats[p.team].shots = self.stats[p.team].shots + 1
    self:say("POWER SHOT!", 1.8)
    return true
end

-- Shared aerial eligibility evaluator (used by live human input, AI & Dev Lab Aerial Tester!)
function M:evaluateAerial(p, action)
    local b = self.ball
    if not p then return { eligible = false, reason = "no player" } end
    if p.role == "GK" then return { eligible = false, reason = "GK uses catch/punch" } end
    if p.state == "header" or p.state == "bicycle" or p.state == "stun" or p.state == "frozen" then
        return { eligible = false, reason = "busy (" .. tostring(p.state) .. ")" }
    end
    if b.owner then return { eligible = false, reason = "ball owned" } end
    local reachBonus, headErr, headPower, canBicycle, bicycleChance = Attr.aerialProfile(p)
    local reach = 28 + reachBonus
    local d = dist(p, b)
    local z = b.z or 0
    if z < 12 then return { eligible = false, reason = "too low (z<12)", ballZ = z, dist = d, reach = reach } end
    if z > 44 then return { eligible = false, reason = "too high (z>44)", ballZ = z, dist = d, reach = reach } end
    if d > reach then return { eligible = false, reason = "out of reach", ballZ = z, dist = d, reach = reach } end
    local towardX, towardY = norm(b.x - p.x, b.y - p.y)
    local faceDot = (d < 4) and 1 or ((p.dirx or 0) * towardX + (p.diry or 0) * towardY)
    if faceDot < -0.30 then
        return { eligible = false, reason = "facing away", ballZ = z, dist = d, reach = reach }
    end
    local atk = self:atkDir(p.team)
    local inBox = ((atk > 0 and p.x > W - PEN_W - 14) or (atk < 0 and p.x < PEN_W + 14))
        and math.abs(p.y - H / 2) <= PEN_HALF + 14
    local wantShot = (action == "shoot" or action == "ai")
    local bikeOk = wantShot and inBox and z >= 18 and z <= 44 and canBicycle
    return {
        eligible = true,
        kind = bikeOk and "bicycle" or "header",
        reason = bikeOk and "bicycle eligible" or "header eligible",
        ballZ = z,
        dist = d,
        reach = reach,
        inBox = inBox,
        canBicycle = canBicycle,
        bicycleChance = bicycleChance,
        headErr = headErr,
        headPower = headPower,
    }
end

local function applyAerialContact(self, p, st)
    local b = self.ball
    if st.struck then return end
    st.struck = true
    self:queueAudio(st.bicycle and "bicycle" or "header", st.bicycle and 0.88 or 0.76, p)
    b.owner, b.lastTouch = nil, p
    if b.indirectTaker and p ~= b.indirectTaker then b.indirectTouched = true end
    if b.passFrom and b.passFrom.team == p.team and b.passFrom ~= p then
        p.lastPasser, p.lastPassTime = b.passFrom, self.time
    end
    b.passFrom = (st.action == "pass" and st.target) and p or nil
    b.passTarget = (st.action == "pass") and st.target or nil
    b.passTargetX, b.passTargetY = st.target and st.target.x or nil, st.target and st.target.y or nil
    b.x, b.y = clamp(p.x + st.dx * 9, 4, W - 4), clamp(p.y + st.dy * 7, 4, H - 4)
    b.vx, b.vy, b.vz = st.dx * st.power, st.dy * st.power, st.vz
    b.z = clamp(b.z or 18, 12, 34)
    b.powerShot, b.powerKickGoal, b.specialShot, b.spinnerCurve = false, false, nil, nil
    if st.isShot and self.stats[p.team] then
        self.stats[p.team].shots = self.stats[p.team].shots + 1
    elseif st.action == "pass" and self.stats[p.team] then
        self.stats[p.team].passes = self.stats[p.team].passes + 1
    end
end

function M:performHeader(p, action, target, deferred, aimX, aimY)
    local ev = self:evaluateAerial(p, action)
    if not ev.eligible then return false end
    local gx = self:oppGoalX(p.team)
    local attacking = math.abs(gx - p.x) < 270
    local isHuman = (self.humans > 0 and p == self.ctrl)
    -- Human in valid bicycle zone gets reliable execution; AI rolls attribute-weighted bicycleChance!
    local bicycle = (ev.kind == "bicycle") and (isHuman or rand() < math.max(0.55, ev.bicycleChance or 0.55))
    local dx, dy, power, vz
    local isShot = (action == "shoot" or (action == "ai" and attacking and p.role == "FWD"))
    if isShot then
        local gk = self:get(3 - p.team, 1)
        local side = (gk and gk.y > H / 2) and -1 or 1
        local ty = H / 2 + side * (GOAL_HALF - 7) * (0.45 + rand() * 0.40)
        dx, dy = norm(gx - p.x, ty - p.y)
        local hAng = atan2(dy, dx) + (rand() - 0.5) * (ev.headErr or 0.12)
        dx, dy = math.cos(hAng), math.sin(hAng)
        power = (ev.headPower or 285) * (bicycle and 1.22 or 1.12)
        vz = bicycle and 115 or 72
    elseif action == "pass" then
        if target then
            dx, dy = norm(target.x - p.x, target.y - p.y)
            power = clamp(215 + (p.pas or 65) * 0.65, 195, 290)
        elseif aimX and aimY and len(aimX, aimY) > 0.15 then
            dx, dy = norm(aimX, aimY)
            power = 240
        else
            dx, dy = p.dirx, p.diry
            power = 240
        end
        vz = 58
    else
        -- Defensive clearance header: decisive, high & away from danger!
        dx, dy = norm(self:atkDir(p.team), (rand() - 0.5) * 1.1)
        power = math.max(285, (ev.headPower or 270) * 1.05)
        vz = 115
    end
    if dx == 0 and dy == 0 then dx = self:atkDir(p.team) end
    p.dirx, p.diry = dx, dy
    p.state = bicycle and "bicycle" or "header"
    p.t = 0
    p.kickAnim = p.state
    p.noPickup = 0.32
    p.aerialIntent = nil
    local strike = {
        contactT = bicycle and 0.12 or 0.08,
        struck = false,
        dx = dx,
        dy = dy,
        power = power,
        vz = vz,
        action = action,
        target = target,
        bicycle = bicycle,
        isShot = isShot,
    }
    if deferred then
        p.aerialStrike = strike
        p.vx, p.vy = dx * 35, dy * 35
    else
        p.aerialStrike = nil
        applyAerialContact(self, p, strike)
    end
    return true
end

-- Real airborne Volley strike (used when ball is 10..28px high and reachable)
function M:performVolley(p, power)
    local b = self.ball
    if not p or b.owner or b.z < 10 or b.z > 30 or dist(p, b) > 25 then return false end
    power = clamp(power or 0.65, 0.25, 1.0)
    local gx = self:oppGoalX(p.team)
    local atk = self:atkDir(p.team)
    local gk = self:get(3 - p.team, 1)
    local side = (gk and gk.y > H / 2) and -1 or 1
    local ty = H / 2 + side * (GOAL_HALF - 6) * (0.45 + rand() * 0.45)
    local dx, dy = norm(gx - p.x, ty - p.y)
    if dx * atk < 0.1 then dx, dy = p.dirx, p.diry end
    -- Volleys have natural timing/height variance driven by individual volleys & finishing attributes
    local heightPen = math.abs(b.z - 16) / 16
    local df = self:diffFor(p.team)
    local errScale = ((self.humans > 0 and p == self.ctrl) and 0.90 or df.shotErr)
    local volStat = (p.attrs and p.attrs.volleys) or (50 + p.sht * 8)
    local spread = clamp(0.28 - (volStat - 45) * 0.0038 + heightPen * 0.14, 0.05, 0.36) * (0.7 + power * 0.5) * errScale
    local ang = atan2(dy, dx) + (rand() - 0.5) * spread
    local speed = (285 + 190 * power) * clamp(0.84 + (volStat - 50) * 0.0045, 0.80, 1.12) * M.BALANCE.shotSpeed
    local vz = (24 + 55 * power + heightPen * 42) * (0.85 + rand() * 0.35)
    p.dirx, p.diry = math.cos(ang), math.sin(ang)
    p.state, p.t, p.kickAnim, p.noPickup, p.struck = "kick", 0, "kick", 0.30, true
    self:queueAudio("volley", 0.82, p)
    if b.passFrom and b.passFrom.team == p.team and b.passFrom ~= p then
        p.lastPasser, p.lastPassTime = b.passFrom, self.time
    end
    b.owner, b.lastTouch, b.passFrom = nil, p, nil
    b.passTarget, b.passTargetX, b.passTargetY, b.reboundT = nil, nil, nil, 0
    b.x, b.y = p.x + p.dirx * 9, p.y + p.diry * 7
    b.vx, b.vy, b.vz = p.dirx * speed, p.diry * speed, vz
    b.powerShot, b.powerKickGoal, b.specialShot, b.spinnerCurve = false, false, nil, nil
    self.stats[p.team].shots = self.stats[p.team].shots + 1
    return true
end

-- Real Crossing mechanic: low, driven, or lofted cross into dangerous attacking box spaces!
function M:crossBall(p, style)
    local atk = self:atkDir(p.team)
    local gx = self:oppGoalX(p.team)
    style = style or (({ "low", "driven", "lofted" })[rand(1, 3)])
    -- Pick an attacking teammate in or entering the box, else target dangerous penalty-spot/far-post space
    local best, bestSc = nil, -999
    for slot = 2, TEAM_SIZE do
        local q = self:get(p.team, slot)
        if q and q ~= p and not q.dismissed and q.state ~= "stun" then
            local dxGoal = math.abs(gx - q.x)
            if dxGoal < 230 and math.abs(q.y - H / 2) < 130 then
                local sc = (230 - dxGoal) + (q.role == "FWD" and 65 or 20) - AI.laneRisk(self, p, q.x, q.y) * 90
                if sc > bestSc then bestSc, best = sc, q end
            end
        end
    end
    local tx, ty
    if best then
        tx = clamp(best.x + (best.vx or 0) * 0.32 + atk * 10, 22, W - 22)
        ty = clamp(best.y + (best.vy or 0) * 0.32, H / 2 - 92, H / 2 + 92)
        best.runTarget = { x = tx, y = ty, t = 1.1 }
    else
        local zoneY = (p.y < H / 2) and (H / 2 + 22) or (H / 2 - 22)
        tx, ty = gx - atk * (72 + rand() * 34), zoneY + (rand() - 0.5) * 44
    end
    local dx, dy, d = norm(tx - p.x, ty - p.y)
    local speed, vz, kind
    if style == "low" then
        speed, vz, kind = clamp(d * 1.45 + 95, 220, 320), 12, "pass"
    elseif style == "driven" then
        speed, vz, kind = clamp(d * 1.35 + 115, 240, 345), 62, "kick"
    else -- lofted
        speed, vz, kind = clamp(d * 1.05 + 85, 190, 295), 142, "lob"
    end
    local b = self.ball
    b.spin = (p.y < H / 2) and -1.5 or 1.5
    return self:startKick(p, dx, dy, speed, vz, kind, true, best, tx, ty)
end

-- User & AI Goalkeeper Distribution in ANY 360-degree direction: short pass, throw, long kick, or punt!
function M:keeperDistribute(p, mode, power, ix, iy)
    if not p or p.role ~= "GK" or self.ball.owner ~= p then return false end
    power = clamp(power or 0.55, 0.20, 1.0)
    local ux, uy = norm(ix or p.dirx, iy or p.diry)
    if ux == 0 and uy == 0 then ux, uy = self:atkDir(p.team), 0 end
    p.dirx, p.diry = ux, uy
    p.keeperHands, p.hold, p.charge, p.passCharge, p.throughCharge = false, 0, 0, 0, 0

    -- Find best unmarked teammate in the aimed cone for short/throw/targeted distribution
    local target = nil
    if mode == "short" or mode == "throw" or mode == "targeted" then
        local maxD = (mode == "short") and 260 or ((mode == "throw") and 210 or 420)
        local bestSc = -999
        for slot = 2, TEAM_SIZE do
            local q = self:get(p.team, slot)
            if q and not q.dismissed and q.state ~= "stun" then
                local dx, dy, d = norm(q.x - p.x, q.y - p.y)
                local dot = dx * ux + dy * uy
                if d > 36 and d <= maxD and dot > 0.48 then
                    local risk = AI.laneRisk(self, p, q.x, q.y)
                    local sc = dot * 120 - risk * 95 - d * 0.12
                    if sc > bestSc then bestSc, target = sc, q end
                end
            end
        end
    end

    local dx, dy, speed, vz, animKind
    if target and (mode == "short" or mode == "throw" or mode == "targeted") then
        local td
        dx, dy, td = norm(target.x - p.x, target.y - p.y)
        if mode == "throw" then
            speed, vz, animKind = clamp(td * 1.25 + 65, 140, 235), 42, "pass"
        elseif mode == "short" then
            speed, vz, animKind = clamp(td * (1.20 + power * 0.45) + 75, 165, 295), 0, "pass"
        else
            speed, vz, animKind = clamp(td * 1.30 + 95, 200, 345), 68, "lob"
        end
        self:startKick(p, dx, dy, speed, vz, animKind, true, target, target.x, target.y)
    elseif mode == "punt" or mode == "long" then
        speed = (240 + 180 * power) * (self:diffFor(p.team).passSpeed or 1)
        vz = (mode == "punt") and (125 + 48 * power) or (88 + 45 * power)
        self:startKick(p, ux, uy, speed, vz, "lob", true)
    elseif mode == "throw" then
        speed, vz = 165 + 70 * power, 38
        self:startKick(p, ux, uy, speed, vz, "pass", true)
    else
        speed, vz = 185 + 120 * power, 0
        self:startKick(p, ux, uy, speed, vz, "pass", true)
    end
    -- Immediately hand user control back to nearest outfielder after GK releases!
    if self.humans > 0 and p.team == 1 and self.ctrl == p then
        local bestOut, bd
        for slot = 2, TEAM_SIZE do
            local q = self:get(1, slot)
            if q and not q.dismissed then
                local d = dist(q, self.ball)
                if not bd or d < bd then bestOut, bd = q, d end
            end
        end
        if bestOut then self.ctrl = bestOut end
    end
    return true
end

function M:canUseAbility()
    return self.phase == "play" and not self.abilityUsed and self.selectedAbility ~= nil
end

function M:activateAbility()
    if not self:canUseAbility() then return false, "ABILITY UNAVAILABLE" end
    local p = self.ball.owner
    if self.selectedAbility == "power_kick" or self.selectedAbility == "power_shot" then
        if not p or p.team ~= 1 or p.role == "GK" or p.dismissed then
            self:say("KEEP POSSESSION TO USE", 1.5); return false, "KEEP POSSESSION TO USE"
        end
        if self.powerKickPasses < 5 then
            self:say(("POWER SHOT: %d/5 PASSES"):format(self.powerKickPasses), 1.8)
            return false, "FIVE COMPLETED PASSES REQUIRED"
        end
        self.abilityUsed, p.state, p.t, p.struck = true, "kick", 0, true
        p.kickAnim, self.powerKickCinematic, self.powerKicker = "kick", 0.85, p
        self.specialShotKind = "power"
        local gx = self:oppGoalX(1)
        local cornerSide = (p.y < H / 2) and 1 or -1
        local ty = H / 2 + cornerSide * (GOAL_HALF - 5)
        local tz = GOAL_H - 6
        local dx, dy, distGoal = norm(gx - p.x, ty - p.y)
        p.dirx, p.diry = dx, dy
        local b = self.ball
        local x0, y0, z0 = p.x + dx * 8, p.y + dy * 8, 8
        local spd = 780
        local flightT = clamp(distGoal / spd, 0.25, 1.45)
        -- Real parabolic vertical launch so the rocket rises into the top corner!
        local vz = clamp((tz - z0 + 0.5 * 560 * flightT * flightT) / flightT, 40, 320)
        b.owner, b.lastTouch, b.passFrom = nil, p, nil
        b.x, b.y, b.z = x0, y0, z0
        b.vx, b.vy, b.vz = dx * spd, dy * spd, vz
        b.spin = 0
        b.powerShot, b.powerKickGoal, b.powerKickTeam = true, true, 1
        b.specialShot = "power"
        b.spinnerCurve = nil
        b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil
        p.noPickup = 0.55
        self.stats[1].shots = self.stats[1].shots + 1
        self:say("POWER SHOT!", 1.8)
        self.powerKickAudio = "power"
        return true
    elseif self.selectedAbility == "spinner_shot" then
        if not p or p.team ~= 1 or p.role == "GK" or p.dismissed then
            self:say("KEEP POSSESSION TO USE", 1.5); return false, "KEEP POSSESSION TO USE"
        end
        self.abilityUsed, p.state, p.t, p.struck = true, "kick", 0, true
        p.kickAnim, self.powerKickCinematic, self.powerKicker = "lob", 0.90, p
        self.specialShotKind = "spinner"
        local atk = self:atkDir(1)
        local gx = self:oppGoalX(1)
        -- Pick dramatic far top corner & curve wildly AWAY from goal before bending back in!
        local cornerSide = (p.y < H / 2) and 1 or -1
        local ty = H / 2 + cornerSide * (GOAL_HALF - 5)
        local tz = GOAL_H - 6
        local dx, dy, distGoal = norm(gx - p.x, ty - p.y)
        -- Outward perpendicular direction for signature banana swerve
        local perpX, perpY = -dy, dx
        -- Aim control point toward the wider side of the pitch so it never clips off-screen
        local testY = (p.y + ty) * 0.5 + perpY * 140
        local curveDir = (testY < 34 or testY > H - 34) and -1 or 1
        local bow = clamp(distGoal * 0.44, 115, 220)
        local x0, y0, z0 = p.x + dx * 8, p.y + dy * 8, 8
        local x2, y2 = gx + atk * 4, ty
        local x1 = clamp(x0 + (x2 - x0) * 0.44 + perpX * curveDir * bow, 28, W - 28)
        local y1 = clamp(y0 + (y2 - y0) * 0.44 + perpY * curveDir * bow, 26, H - 26)
        -- Initial launch tangent points visibly AWAY from the direct goal line!
        local ldx, ldy = norm(x1 - x0, y1 - y0)
        p.dirx, p.diry = ldx, ldy
        local dur = clamp(distGoal / 355, 0.78, 1.55)
        local peakZ = math.max(tz + 14, 46)
        local b = self.ball
        b.owner, b.lastTouch, b.passFrom = nil, p, nil
        b.x, b.y, b.z = x0, y0, z0
        b.vx, b.vy, b.vz = ldx * 420, ldy * 420, 120
        b.spin = curveDir * 6.5
        b.powerShot, b.powerKickGoal, b.powerKickTeam = true, true, 1
        b.specialShot = "spinner"
        b.spinnerCurve = {
            x0 = x0,
            y0 = y0,
            z0 = z0,
            x1 = x1,
            y1 = y1,
            x2 = x2,
            y2 = y2,
            z2 = tz,
            peakZ = peakZ,
            t = 0,
            dur = dur,
            dir = curveDir,
        }
        b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil
        p.noPickup = 0.55
        self.stats[1].shots = self.stats[1].shots + 1
        self:say("SPINNER SHOT!", 1.9)
        self.powerKickAudio = "spinner"
        return true
    elseif self.selectedAbility == "freezer" then
        self.abilityUsed, self.freezeRemaining = true, 15
        for _, q in ipairs(self.players) do
            if q.team == 2 then
                q.frozenState, q.frozenT = q.state, q.t
                q.vx, q.vy, q.state, q.t = 0, 0, "frozen", 0
            end
        end
        self:say("OPPONENTS FROZEN!", 1.8)
        self:queueAudio("freezer", 0.85); self:queueAudio("ice", 0.65)
        return true
    end
    return false, "UNKNOWN ABILITY"
end

-- 2. Tiki-Taka: up to 2x per game once team completes 15+ passes -> GK-to-striker cutscene, opponents idle!
function M:canTikiTaka(team)
    return self:hasPowerup(team, "tiki_taka") ~= nil
        and (self.tikiUses[team] or 0) < 2
        and self.stats[team].passesCompleted >= 15
end

local TIKI_CHAIN = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 10 }
function M:triggerTikiTaka(team)
    if not self:canTikiTaka(team) then return false end
    self.tikiUses[team] = (self.tikiUses[team] or 0) + 1
    local atk = self:atkDir(team)
    local gx = self:oppGoalX(team)
    -- Opponents freeze completely idle during the cutscene
    for _, p in ipairs(self.players) do
        p.vx, p.vy, p.state, p.t, p.charge = 0, 0, "idle", 0, 0
    end
    -- Arrange attacking team in a clean forward-flowing passing staircase from GK to Striker at the box
    local gk = self:get(team, 1)
    gk.x, gk.y, gk.dirx, gk.diry = (team == 1) and 28 or (W - 28), H / 2, atk, 0
    local ys = { 0.50, 0.22, 0.42, 0.62, 0.80, 0.20, 0.44, 0.64, 0.82, 0.36, 0.50 }
    for idx = 2, #TIKI_CHAIN do
        local slot     = TIKI_CHAIN[idx]
        local p        = self:get(team, slot)
        local frac     = (idx - 1) / (#TIKI_CHAIN - 1)
        local startX   = (team == 1) and 130 or (W - 130)
        local endX     = gx - atk * 135
        p.x            = startX + (endX - startX) * frac
        p.y            = ys[idx] * H
        p.dirx, p.diry = atk, 0
    end
    local b = self.ball
    b.owner, b.x, b.y, b.z, b.vx, b.vy, b.vz, b.powerShot = nil, gk.x, gk.y, 0, 0, 0, 0, false
    self.phase = "tikitaka"
    self.tiki = { team = team, idx = 1, t = 0, dur = 0.22 }
    self:say("TIKI-TAKA!", 2.2)
    return true
end

function M:updateTikiTaka(dt)
    local tk = self.tiki
    if not tk then
        self.phase = "play"; return
    end
    local team = tk.team
    for _, p in ipairs(self.players) do
        p.anim = p.anim + dt
        if p.team ~= team then p.vx, p.vy, p.state = 0, 0, "idle" end
    end
    tk.t = tk.t + dt
    local fromP = self:get(team, TIKI_CHAIN[tk.idx])
    local nextSlot = TIKI_CHAIN[tk.idx + 1]
    local toP = nextSlot and self:get(team, nextSlot) or nil
    if not toP then
        -- Final striker receives the ball -> return full control to player to shoot!
        local st = self:get(team, TIKI_CHAIN[#TIKI_CHAIN])
        local b = self.ball
        b.owner, b.lastTouch, b.x, b.y, b.z, b.vx, b.vy, b.vz = st, st, st.x + st.dirx * 8, st.y, 0, 0, 0, 0
        st.gain, st.state = 0.3, "idle"
        self.phase, self.tiki = "play", nil
        if self.humans > 0 and team == 1 then self.ctrl = st end
        self:say("FINISH IT!", 1.1)
        return
    end
    fromP.dirx, fromP.diry = norm(toP.x - fromP.x, toP.y - fromP.y)
    fromP.state, fromP.kickAnim, fromP.t = "kick", "pass", tk.t
    local f = clamp(tk.t / tk.dur, 0, 1)
    local b = self.ball
    b.x = fromP.x + (toP.x - fromP.x) * f
    b.y = fromP.y + (toP.y - fromP.y) * f
    b.z = math.sin(f * math.pi) * 4
    b.rot = (b.rot or 0) + dt * 24
    if tk.t >= tk.dur then
        fromP.state = "idle"
        self.stats[team].passes = self.stats[team].passes + 1
        self.stats[team].passesCompleted = self.stats[team].passesCompleted + 1
        fromP.passes = (fromP.passes or 0) + 1
        tk.idx = tk.idx + 1
        tk.t = 0
    end
end

-- 3. 4x Timer: after 80+ minutes, once in the entire tournament -> speeds match clock by 4x!
function M:canTimeWarp(team)
    return self:hasPowerup(team, "time_warp") ~= nil
        and self:minute() >= 80
        and not self.timerUsed[team]
        and not self.timeWarp
end

function M:triggerTimeWarp(team)
    if not self:canTimeWarp(team) then return false end
    self.timerUsed[team] = true
    self.timeWarp = true
    self:say("4X TIMER!", 1.8)
    return true
end

function M:resetKickoff(team)
    for _, p in ipairs(self.players) do
        local hx, hy = self:home(p)
        local atk = self:atkDir(p.team)
        -- Every player stays strictly in their own half & outside the 58px center circle
        if atk > 0 then hx = math.min(hx, W / 2 - 20) else hx = math.max(hx, W / 2 + 20) end
        local dx, dy, d = norm(hx - W / 2, hy - H / 2)
        if d < 58 then
            if d < 1e-4 then dx, dy = -atk, 0 end
            hx = W / 2 + dx * 60
            hy = H / 2 + dy * 60
            if atk > 0 then hx = math.min(hx, W / 2 - 20) else hx = math.max(hx, W / 2 + 20) end
        end
        p.x, p.y = clamp(hx, 18, W - 18), clamp(hy, 20, H - 20)
        p.vx, p.vy, p.dirx, p.diry = 0, 0, atk, 0
        p.state, p.t, p.stunT, p.charge, p.passCharge, p.throughCharge, p.noPickup, p.hold, p.gain =
            "idle", 0, 0, 0, 0, 0, 0, 0, 0
        p.runTarget = nil
        p.stamina = math.min(1.0, (p.stamina or 1.0) + 0.35)
    end
    -- ONLY ONE player (the kicking team's slot-10 striker) stands at the center spot!
    local atk = self:atkDir(team)
    local kicker = self:get(team, 10)
    kicker.x, kicker.y = W / 2 - 8 * atk, H / 2
    kicker.dirx, kicker.diry = atk, 0
    local b = self.ball
    b.x, b.y, b.z, b.vx, b.vy, b.vz, b.owner, b.lastTouch, b.spin = W / 2, H / 2, 0, 0, 0, 0, nil, nil, 0
    self.lastSpecialGoal = nil
    b.powerKickGoal, b.powerKickTeam, b.specialShot, b.spinnerCurve = false, nil, nil, nil
    b.throughPower = nil
    b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil
    b.releaseBy, b.releaseAge, b.handForbiddenTeam = nil, nil, nil
    self.kickTeam, self.phase, self.phaseT, self.setpiece = team, "kickoff", 0.75, nil
    self:queueAudio("kickoff", 0.85)
    if self.humans > 0 then self.ctrl = self:get(1, 10) end
    self:say("KICK OFF", 1.3)
end

-- Mandatory-pass Kickoff Restart (360-degree free aim, stationary ball, no dribbling/shooting until passed!)
function M:startKickoffRestart(team)
    local atk = self:atkDir(team)
    local kicker = self:get(team, 10)
    kicker.x, kicker.y = W / 2 - 8 * atk, H / 2
    kicker.vx, kicker.vy = 0, 0
    kicker.dirx, kicker.diry = -atk, 0.20 -- default comfortable backwards/diagonal option; user can aim anywhere 360°!
    local b = self.ball
    b.x, b.y, b.z, b.vx, b.vy, b.vz, b.owner, b.spin = W / 2, H / 2, 0, 0, 0, 0, nil, 0
    self.phase = "setpiece"
    self.setpiece = {
        kind = "kickoff",
        team = team,
        taker = kicker,
        x = W / 2,
        y = H / 2,
        t = 0,
        ready = 0.12,
        aimX = kicker.dirx,
        aimY = kicker.diry,
    }
    if self.humans > 0 and team == 1 then self.ctrl = kicker end
end

---------------------------------------------------------------- helpers
function M:nearestEnemy(p)
    local best, bd
    for _, q in ipairs(self.players) do
        if q.team ~= p.team then
            local d = dist(p, q)
            if not bd or d < bd then best, bd = q, d end
        end
    end
    return best, bd or 999
end

function M:bestPassTarget(p, ahead, maxDist)
    local best, bs
    local atk = self:atkDir(p.team)
    local lim = maxDist or 380
    for _, q in ipairs(self.players) do
        if q.team == p.team and q ~= p and q.role ~= "GK" and q.state ~= "stun" then
            local d = dist(p, q)
            if d > 48 and d < lim then
                local _, ed = self:nearestEnemy(q)
                local fwd = (q.x - p.x) * atk
                local score = ed * 0.9 + fwd * (ahead and 0.85 or 0.3) - d * 0.22
                if ed > 28 and (not bs or score > bs) then best, bs = q, score end
            end
        end
    end
    return best
end

-- Find a teammate making a forward run with space behind the defence for a through pass
function M:bestThroughTarget(p, power, aimX, aimY)
    local best, bs
    power = clamp(power or 0.55, 0, 1)
    local atk = self:atkDir(p.team)
    local gx = self:oppGoalX(p.team)
    for _, q in ipairs(self.players) do
        if q.team == p.team and q ~= p and q.role ~= "GK" and q.state ~= "stun" then
            local fwd = (q.x - p.x) * atk
            local d = dist(p, q)
            local roomAhead = math.abs(gx - q.x)
            if fwd > 25 and d > 58 and d < 270 + power * 260 and roomAhead > 85 then
                local runT = clamp(0.20 + power * 0.42, 0.20, 0.62)
                local leadX = clamp(q.x + atk * (34 + power * 68) + q.vx * runT, 40, W - 40)
                local leadY = clamp(q.y + q.vy * runT, 32, H - 32)
                local space, lane = 999, 999
                for _, e in ipairs(self.players) do
                    if e.team ~= p.team and e.role ~= "GK" then
                        space = math.min(space, len(e.x - leadX, e.y - leadY))
                        for step = 1, 3 do
                            local t = step / 4
                            local lx, ly = p.x + (leadX - p.x) * t, p.y + (leadY - p.y) * t
                            lane = math.min(lane, len(e.x - lx, e.y - ly))
                        end
                    end
                end
                local aim = 0
                if aimX and aimY then
                    local ax, ay = norm(aimX, aimY)
                    local tx, ty = norm(leadX - p.x, leadY - p.y)
                    aim = (ax * tx + ay * ty) * 90
                end
                if space > 36 and lane > 14 then
                    local score = space * 0.95 + math.min(lane, 90) * 0.45 + fwd * 0.48
                        + ((q.role == "FWD") and 42 or 0) + math.min(len(q.vx, q.vy), 150) * 0.18
                        + ((q.runTarget and 30) or 0) + aim - d * 0.20
                    if not bs or score > bs then best, bs = q, score end
                end
            end
        end
    end
    return best
end

-- Find a forward/winger far upfield for a direct long ball
function M:bestLongTarget(p)
    local best, bs
    local atk = self:atkDir(p.team)
    for _, q in ipairs(self.players) do
        if q.team == p.team and q ~= p and (q.role == "FWD" or q.role == "MID") and q.state ~= "stun" then
            local fwd = (q.x - p.x) * atk
            local d = dist(p, q)
            if fwd > 140 and d > 190 and d < 520 then
                local _, ed = self:nearestEnemy(q)
                local score = fwd * 0.8 + ed * 0.5 + ((q.role == "FWD") and 60 or 0)
                if not bs or score > bs then best, bs = q, score end
            end
        end
    end
    return best
end

-- human: teammate inside a cone in front of the player / stick direction
function M:humanPassTarget(p, ix, iy)
    local ux, uy = norm(ix, iy)
    if ux == 0 and uy == 0 then ux, uy = p.dirx, p.diry end
    local best, bs
    for _, q in ipairs(self.players) do
        if q.team == p.team and q ~= p and q.role ~= "GK" and q.state ~= "stun" then
            local dx, dy, d = norm(q.x - p.x, q.y - p.y)
            local dot = dx * ux + dy * uy
            if dot > 0.45 and d > 28 and d < 460 then
                local s = d * (1 + (1 - dot) * 2)
                if not bs or s < bs then best, bs = q, s end
            end
        end
    end
    return best
end

local function lobLandingPoint(p, dx, dy, speed, vz)
    local flight = 2 * vz / 560
    local k, c = 0.14, 2
    local e = math.exp(-k * flight)
    local travel = ((speed + c / k) * (1 - e) / k) - (c / k) * flight
    local sx, sy = p.x + dx * 8, p.y + dy * 8
    return clamp(sx + dx * travel, 12, W - 12), clamp(sy + dy * travel, 12, H - 12), flight
end

function M:startKick(p, dx, dy, speed, vz, kind, isPass, audioKind)
    if p.state == "kick" or p.state == "slide" or p.state == "stand_tackle" or p.state == "stun" or p.state == "dive" then return false end
    local ux, uy = norm(dx, dy)
    if ux == 0 and uy == 0 then ux, uy = p.dirx, p.diry end
    p.state, p.t, p.struck = "kick", 0, false
    if p.role == "GK" then p.keeperHands = false end
    local anim = kind or ((vz or 0) >= 75 and "lob" or "kick")
    p.kickAnim = anim
    p.kick = { ux = ux, uy = uy, speed = speed, vz = vz or 0, isPass = isPass }
    p.dirx, p.diry = ux, uy
    local st = self.stats[p.team]
    if st then
        if isPass then st.passes = st.passes + 1 end
        if anim == "lob" then st.lobs = st.lobs + 1 end
        if not isPass and (anim == "kick" or anim == "lob") then st.shots = st.shots + 1 end
    end
    local cue = audioKind or (isPass and ((anim == "lob") and "long_pass" or (speed > 330 and "long_pass" or "pass"))
        or ((anim == "header" or anim == "bicycle") and anim)
        or ((speed > 500) and "shot" or "kick"))
    self:queueAudio(cue, cue == "shot" and 0.95 or 0.62, p)
    return true
end

function M:passTo(p, q, mul, forceGround)
    if not q or q.dismissed then return false end
    local pasStat = (p.attrs and p.attrs.passing) or (p.pas or 70)
    local leadT = clamp(0.18 + (pasStat - 65) * 0.002, 0.12, 0.26)
    local tx, ty = q.x + q.vx * leadT, q.y + q.vy * leadT
    local dx, dy, d = norm(tx - p.x, ty - p.y)
    local _, pNear = self:nearestEnemy(p)
    local pressured = (pNear and pNear < 44) or false
    local pErr, pWeight = Attr.passProfile(p, false, pressured)
    local pAng = atan2(dy, dx) + (rand() - 0.5) * pErr * (pressured and 0.55 or 0.18)
    dx, dy = math.cos(pAng), math.sin(pAng)
    local lob = not forceGround and d > 210
    local speed, vz
    if lob then
        local flight = clamp(d / 310, 0.58, 1.08)
        speed = clamp((d / flight) * (1 + 0.07 * flight) + 8, 175, 560) * pWeight
        vz = clamp(280 * flight + 30, 120, 330)
    else
        local _, pressure = self:nearestEnemy(q)
        local pressureLoss = clamp((72 - pressure) / 72, 0, 1) * 0.07
        speed = groundPassSpeed(d + 10) * pWeight * (1 - pressureLoss) * (mul or 1)
        speed = clamp(speed, 135, 700)
        vz = 0
    end
    local ok = self:startKick(p, dx, dy, speed, vz, lob and "lob" or "pass", true)
    if ok and p.kick then
        if lob then
            tx, ty = lobLandingPoint(p, dx, dy, speed, vz)
            q.runTarget = { x = tx, y = ty, t = clamp(2 * vz / 560 + 0.45, 0.75, 1.9) }
        end
        p.kick.receiver, p.kick.targetX, p.kick.targetY = q, tx, ty
    end
    return ok
end

-- Explicit lofted lob pass (Ctrl+S or D on the ball)
function M:lobPassTo(p, q)
    if q then
        local tx, ty = q.x + q.vx * 0.20, q.y + q.vy * 0.20
        local dx, dy, d = norm(tx - p.x, ty - p.y)
        local flight = clamp(d / 300, 0.62, 1.05)
        local speed = clamp((d / flight) * (1 + 0.08 * flight) + 8, 180, 560)
        local vz = clamp(280 * flight + 28, 120, 330)
        local ok = self:startKick(p, dx, dy, speed, vz, "lob", true)
        if ok and p.kick then
            tx, ty = lobLandingPoint(p, dx, dy, speed, vz)
            q.runTarget = { x = tx, y = ty, t = clamp(2 * vz / 560 + 0.45, 0.75, 1.9) }
            p.kick.receiver, p.kick.targetX, p.kick.targetY = q, tx, ty
        end
        return ok
    end
    return self:startKick(p, p.dirx, p.diry, 245, 155, "lob", true)
end

-- Weighted through pass into open space ahead of a runner + triggers runner sprint
function M:throughPassTo(p, q, power)
    if not q or q.dismissed then return false end
    power = clamp(power or 0.55, 0, 1)
    local atk = self:atkDir(p.team)
    AI.recordPattern(self, 3 - p.team, "throughBalls", 0.35)
    local dNow = dist(p, q)
    local leadT = clamp(0.20 + power * 0.42, 0.20, 0.62)
    local lead = clamp(34 + power * 68 + dNow * (0.08 + power * 0.08), 34, 122)
    local tx = clamp(q.x + atk * lead + q.vx * leadT, 36, W - 36)
    local ty = clamp(q.y + q.vy * leadT, 28, H - 28)
    local ne, nd = self:nearestEnemy(q)
    if ne and nd < 70 then
        local side = (q.y < H / 2) and -1 or 1
        ty = clamp(ty + side * clamp((70 - nd) * 0.35, 8, 24), 28, H - 28)
    end
    local dx, dy, d = norm(tx - p.x, ty - p.y)
    local _, pressure = self:nearestEnemy(p)
    local pErr, pWeight = Attr.passProfile(p, true, pressure and pressure < 52)
    local pressureLoss = clamp((66 - pressure) / 66, 0, 1) * 0.10
    local speed = groundPassSpeed(d + 8) * (0.68 + power * 0.76) * pWeight * (1 - pressureLoss) * M.BALANCE.throughPass
    speed = clamp(speed, 130, 650)
    -- Accuracy depends on throughAccuracy attribute, power and pressure; run target remains the intended lane.
    local error = pErr + power * 0.032 + clamp((60 - pressure) / 60, 0, 1) * 0.035
    local angle = atan2(dy, dx) + (rand() - 0.5) * error
    dx, dy = math.cos(angle), math.sin(angle)
    local runT = clamp(d / math.max(170, speed * 0.62) + 0.45, 0.75, 2.6)
    q.runTarget = { x = tx, y = ty, t = runT, throughPower = power }
    local ok = self:startKick(p, dx, dy, speed, 0, "pass", true, "through")
    if ok and p.kick then
        p.kick.receiver, p.kick.targetX, p.kick.targetY, p.kick.throughPower = q, tx, ty, power
    end
    return ok
end

-- Direct lofted long ball over the top to a forward
function M:longBallTo(p, q)
    local atk = self:atkDir(p.team)
    local tx = clamp(q.x + atk * 40 + q.vx * 0.20, 40, W - 40)
    local ty = clamp(q.y + q.vy * 0.16, 32, H - 32)
    local dx, dy, d = norm(tx - p.x, ty - p.y)
    local T = clamp(d / 225, 0.75, 1.18)
    local speed = clamp((d / T) * (1 + 0.08 * T) + 8, 190, 560)
    local vz = clamp(0.5 * 560 * T + 22, 155, 360)
    q.runTarget = { x = tx, y = ty, t = T + 0.6 }
    local ok = self:startKick(p, dx, dy, speed, vz, "lob", true)
    if ok and p.kick then p.kick.receiver, p.kick.targetX, p.kick.targetY = q, tx, ty end
    return ok
end

-- Realistic chip shot (delegated to game/shooting.lua for readable, documented ballistics)
function M:lobShot(p, targetY)
    return Shooting.executeChipShot(self, p, targetY)
end

-- Normal, low driven, and curved shots (delegated to game/shooting.lua)
function M:shootBall(p, power, assist, mode)
    local gx = self:oppGoalX(p.team)
    if len(gx - p.x, H / 2 - p.y) > 180 then
        AI.recordPattern(self, 3 - p.team, "longShots", 0.35)
    end
    return Shooting.executeShot(self, p, power, assist, mode)
end

function M:startSlide(p)
    if p.slideCool > 0 or (p.state ~= "run" and p.state ~= "idle") then return end
    p.state, p.t, p.sdx, p.sdy, p.slideCool = "slide", 0, p.dirx, p.diry, 1.25
    p.stamina = math.max(0, (p.stamina or 1) - 0.12)
    self:queueAudio("tackle", 0.35, p)
end

function M:startStandTackle(p)
    if p.slideCool > 0 or (p.state ~= "run" and p.state ~= "idle") then return end
    p.state, p.t, p.sdx, p.sdy, p.slideCool, p.struck = "stand_tackle", 0, p.dirx, p.diry, 0.9, false
    p.stamina = math.max(0, (p.stamina or 1) - 0.05)
end

function M:tackle(p, o)
    local b = self.ball
    if o and o.state == "frozen" then
        if b.owner == o then
            b.owner, b.lastTouch, b.passFrom, p.gain = p, p, nil, 0
            o.noPickup = 0.55
            return true
        end
        return false
    end
    if o and (o.firstTouchT or 0) > 0 then return false end
    o.state, o.t, o.stunT = "stun", 0, 0.8
    o.vx, o.vy, o.noPickup = p.sdx * 90, p.sdy * 90, 0.9
    b.owner, b.passFrom = nil, nil
    b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil
    b.lastTouch = p
    if b.handForbiddenTeam and p.team ~= b.handForbiddenTeam then b.handForbiddenTeam = nil end
    b.vx, b.vy = p.sdx * 130 + (rand() - 0.5) * 60, p.sdy * 130 + (rand() - 0.5) * 60
    p.noPickup = 0
    if self.stats[p.team] then self.stats[p.team].tackles = self.stats[p.team].tackles + 1 end
    self:queueAudio("tackle", 0.8, p)
end

function M:challengeFoul(p, victim, sliding)
    local b = self.ball
    local rx, ry = p.x - victim.x, p.y - victim.y
    local behind = rx * victim.dirx + ry * victim.diry < -5
    local ballContact = dist(p, b) < 25 and b.z < 14
    local speed = sliding and 245 or 115
    local lateMiss = not ballContact and (sliding or p.t > 0.28)
    local reckless = behind and sliding and p.t > 0.30 and speed > 215
    if not lateMiss and not reckless then return false end
    local yellow = behind or (sliding and p.t > 0.22)
    local severity = reckless and 3 or (yellow and 2 or 1)
    local reason = reckless and "dangerous tackle from behind"
        or (lateMiss and (sliding and "missed-ball slide" or "late tackle") or "reckless challenge")
    return self:whistleFoul(p, victim, victim.x, victim.y, reason, severity)
end

local function launch(self, p, k)
    local b = self.ball
    b.owner, b.powerShot = nil, false
    b.restartKind = nil
    b.passTarget, b.passTargetX, b.passTargetY = k.receiver, k.targetX, k.targetY
    b.throughPower = k.throughPower
    b.x, b.y = p.x + k.ux * 8, p.y + k.uy * 8
    b.vx, b.vy, b.vz = k.ux * k.speed, k.uy * k.speed, k.vz
    b.spin = k.spin or 0
    p.noPickup = 0.35
    b.lastTouch = p
    if b.indirectTaker and p ~= b.indirectTaker then b.indirectTouched = true end
    b.passFrom = k.isPass and p or nil
    b.releaseBy, b.releaseAge = p, 0
    b.restartKind = nil
    b.handForbiddenTeam = (k.isPass and p.role ~= "GK") and p.team or nil
    -- FIFA Law 11 Offside snapshot on open-play kicks (delegated to game/offside.lua)
    b.offsidePlayers = Offside.snapshotPass(self, p, b.x)
end

---------------------------------------------------------------- out-of-play reaction & broadcast pacing state machine
-- States: BALL_IN_PLAY -> OUT_OF_PLAY_DETECTED -> PLAYER_REACTIONS (>=2.0s)
--         -> [REPLAY_PENDING -> REPLAY_PLAYING] -> RESTART_SETUP -> READY_FOR_RESTART -> BALL_IN_PLAY
function M:beginOutOfPlay(restartKind, restartTeam, sx, sy, opts)
    if self.phase ~= "play" then return false end
    opts = opts or {}
    -- Headless background tournament simulations skip visual 2s broadcast pauses (zero ANR freeze!)
    if self.fastSim then
        self:startSetPiece(restartKind, restartTeam, sx, sy, opts.customLabel)
        return true
    end
    local b = self.ball
    b.owner = nil
    b.passTarget = nil
    b.passFrom = nil
    b.x = clamp(b.x, -GOAL_D + 2, W + GOAL_D - 2)
    b.y = clamp(b.y, -0.8, H + 0.8)
    self.outOfPlaySeq = (self.outOfPlaySeq or 0) + 1

    local isMiss = opts.isCloseMiss or opts.cause == "close_miss" or opts.cause == "shot_wide"
        or opts.cause == "over_bar" or opts.cause == "post_out"
    local recentCC = self.lastCloseChance and ((self.time - (self.lastCloseChance.t or -99)) <= 1.6)
    local wantsReplay = (opts.isCloseMiss or recentCC) and true or false

    self.phase = "out_of_play"
    self.outOfPlayState = "OUT_OF_PLAY_DETECTED"
    self.outOfPlay = {
        seq = self.outOfPlaySeq,
        state = "OUT_OF_PLAY_DETECTED",
        restartKind = restartKind,
        restartTeam = restartTeam,
        sx = sx,
        sy = sy,
        exitX = b.x,
        exitY = b.y,
        exitZ = b.z or 0,
        cause = opts.cause or restartKind,
        customLabel = opts.customLabel,
        actor = opts.actor or b.lastTouch,
        timer = 0,
        minDuration = wantsReplay and 2.25 or 2.05, -- strictly >= 2.0s broadcast reaction window!
        wantsReplay = wantsReplay,
        replayHandled = false,
        replayWaitT = 0,
    }
    -- Trigger immediate crowd reaction on missed shots / close chances
    if isMiss then
        self:queueAudio("miss", 0.74, b)
    end
    -- Pick nearest throw-in / corner approach player for natural movement during the reaction window
    if restartKind == "throw" or restartKind == "corner" then
        local best, bestD = nil, 1e9
        for _, p in ipairs(self.players) do
            if p.team == restartTeam and p.role ~= "GK" and not p.dismissed then
                local d = len(p.x - sx, p.y - sy)
                if d < bestD then best, bestD = p, d end
            end
        end
        self.outOfPlay.approachPlayer = best
    elseif restartKind == "goalkick" then
        self.outOfPlay.approachPlayer = self:get(restartTeam, 1)
    end
    return true
end

function M:notifyOutOfPlayReplayStart()
    local oop = self.outOfPlay
    if not oop then return false end
    oop.state = "REPLAY_PLAYING"
    oop.replayHandled = true
    self.outOfPlayState = "REPLAY_PLAYING"
    return true
end

function M:notifyOutOfPlayReplayEnd()
    local oop = self.outOfPlay
    if not oop or oop.state ~= "REPLAY_PLAYING" then return false end
    oop.state = "RESTART_SETUP"
    self.outOfPlayState = "RESTART_SETUP"
    local kind, team, sx, sy, lbl = oop.restartKind, oop.restartTeam, oop.sx, oop.sy, oop.customLabel
    self.outOfPlay = nil
    self:startSetPiece(kind, team, sx, sy, lbl)
    return true
end

local function movePlayerToward(p, tx, ty, spd, dt)
    local dx, dy = tx - p.x, ty - p.y
    local d = len(dx, dy)
    if d > 8 then
        local step = math.min(d, spd * dt)
        p.x = clamp(p.x + (dx / d) * step, 12, W - 12)
        p.y = clamp(p.y + (dy / d) * step, 12, H - 12)
        p.dirx, p.diry = dx / d, dy / d
        p.vx, p.vy = (dx / d) * spd, (dy / d) * spd
        p.state = "run"
    else
        p.vx, p.vy = 0, 0
        p.state = "idle"
    end
end

function M:updateOutOfPlay(dt)
    local oop = self.outOfPlay
    if not oop then
        self.phase = "play"; self.outOfPlayState = "BALL_IN_PLAY"; return
    end
    local b = self.ball
    -- Match clock stays FROZEN! Gently settle the ball right outside the boundary (clamped to stadium boards)
    b.owner = nil
    b.x = clamp(b.x + b.vx * dt, -GOAL_D + 2, W + GOAL_D - 2)
    b.y = clamp(b.y + b.vy * dt, -0.8, H + 0.8)
    local damp = math.max(0, 1 - 4.2 * dt)
    b.vx, b.vy = b.vx * damp, b.vy * damp
    if b.z > 0 or b.vz ~= 0 then
        b.z = b.z + b.vz * dt
        b.vz = b.vz - 560 * dt
        if b.z <= 0 then
            b.z = 0
            b.vz = (math.abs(b.vz) > 45) and (-b.vz * 0.42) or 0
        end
    end

    if oop.state == "OUT_OF_PLAY_DETECTED" then
        oop.state = "PLAYER_REACTIONS"
        self.outOfPlayState = "PLAYER_REACTIONS"
    end
    if oop.state == "REPLAY_PLAYING" then
        -- Freeze player positions while replay plays; never trigger restart prematurely
        return
    end

    oop.timer = oop.timer + dt

    -- Natural situation-specific player reactions (never freeze players artificially!)
    local kind = oop.restartKind
    local isMiss = (oop.cause == "close_miss" or oop.cause == "shot_wide" or oop.cause == "over_bar" or oop.cause == "post_out")
    local rt = oop.restartTeam
    for _, p in ipairs(self.players) do
        if not p.dismissed then
            p.anim, p.t = p.anim + dt, p.t + dt
            if isMiss and p == oop.actor then
                -- Shooter slows down & shows clear disappointment
                p.vx, p.vy = p.vx * math.max(0, 1 - 6 * dt), p.vy * math.max(0, 1 - 6 * dt)
                p.x = clamp(p.x + p.vx * dt, 14, W - 14)
                p.y = clamp(p.y + p.vy * dt, 14, H - 14)
                p.state = "idle"
                p.reactKind = "disappointed"
                p.dirx, p.diry = 0, 1
            elseif kind == "corner" then
                local boxX = (oop.sx < W / 2) and 115 or (W - 115)
                if p == oop.approachPlayer then
                    movePlayerToward(p, oop.sx, oop.sy, 86, dt)
                elseif p.team == rt and p.role ~= "GK" then
                    local ty = H / 2 + ((p.slot % 5) - 2) * 42
                    movePlayerToward(p, boxX, ty, 64, dt)
                elseif p.team ~= rt and p.role ~= "GK" then
                    local defX = (oop.sx < W / 2) and 78 or (W - 78)
                    local ty = H / 2 + ((p.slot % 5) - 2) * 38
                    movePlayerToward(p, defX, ty, 68, dt)
                elseif p.role == "GK" and p.team ~= rt then
                    local gx = (oop.sx < W / 2) and 28 or (W - 28)
                    movePlayerToward(p, gx, H / 2, 55, dt)
                end
            elseif kind == "goalkick" then
                local ownLeft = (oop.sx < W / 2)
                if p == oop.approachPlayer then
                    movePlayerToward(p, oop.sx, oop.sy, 78, dt)
                elseif p.team == rt and p.role ~= "GK" then
                    -- Defenders & midfielders spread out to receive the goal kick
                    local tx = ownLeft and (140 + (p.slot % 4) * 95) or (W - 140 - (p.slot % 4) * 95)
                    local ty = clamp(90 + ((p.slot * 97) % (H - 180)), 60, H - 60)
                    movePlayerToward(p, tx, ty, 58, dt)
                elseif p.team ~= rt and p.role ~= "GK" then
                    -- Opponents shift into pressing shape
                    local tx = ownLeft and (260 + (p.slot % 3) * 85) or (W - 260 - (p.slot % 3) * 85)
                    local ty = clamp(100 + ((p.slot * 83) % (H - 200)), 70, H - 70)
                    movePlayerToward(p, tx, ty, 52, dt)
                end
            elseif kind == "throw" then
                if p == oop.approachPlayer then
                    movePlayerToward(p, oop.sx, clamp(oop.sy, 14, H - 14), 88, dt)
                elseif p.team == rt and p.role ~= "GK" and dist(p, { x = oop.sx, y = oop.sy }) < 280 then
                    -- Teammates offer short passing lanes near the touchline
                    local offX = ((p.slot % 2 == 0) and 68 or -68)
                    local offY = (oop.sy < H / 2) and 65 or -65
                    movePlayerToward(p, clamp(oop.sx + offX, 40, W - 40), clamp(oop.sy + offY, 30, H - 30), 62, dt)
                elseif p.team ~= rt and p.role ~= "GK" and dist(p, { x = oop.sx, y = oop.sy }) < 260 then
                    -- Opponents close down near the throw-in zone
                    local offY = (oop.sy < H / 2) and 85 or -85
                    movePlayerToward(p, clamp(oop.sx, 40, W - 40), clamp(oop.sy + offY, 30, H - 30), 54, dt)
                else
                    p.vx, p.vy = p.vx * math.max(0, 1 - 5 * dt), p.vy * math.max(0, 1 - 5 * dt)
                    p.state = "idle"
                end
            end
        end
    end

    -- Enforce minimum >= 2.0s reaction window before replay or restart setup!
    if oop.timer < oop.minDuration then return end

    if oop.wantsReplay and not oop.replayHandled then
        oop.state = "REPLAY_PENDING"
        self.outOfPlayState = "REPLAY_PENDING"
        oop.replayWaitT = (oop.replayWaitT or 0) + dt
        -- Give Replay:record a brief window to claim the replay; headless runs fall through cleanly!
        if oop.replayWaitT < 0.16 then return end
        oop.replayHandled = true
    end

    oop.state = "RESTART_SETUP"
    self.outOfPlayState = "RESTART_SETUP"
    local rKind, rTeam, rsx, rsy, rLbl = oop.restartKind, oop.restartTeam, oop.sx, oop.sy, oop.customLabel
    self.outOfPlay = nil
    self:startSetPiece(rKind, rTeam, rsx, rsy, rLbl)
end

---------------------------------------------------------------- set pieces (throw-in, corner, goal kick, free kick)
function M:startSetPiece(kind, team, sx, sy, customLabel, indirect)
    local b = self.ball
    self._restartWall = nil
    self._fkPlan = nil
    local isIndirect = (indirect == true) or (type(customLabel) == "string"
        and (customLabel:find("OFFSIDE") ~= nil or customLabel:find("6%-SEC") ~= nil or customLabel:find("INDIRECT") ~= nil))
    if kind == "penalty" then
        local defendingTeam = 3 - team
        sx, sy = self:ownGoalX(defendingTeam) - self:atkDir(team) * 110, H / 2
    elseif kind == "goalkick" then
        local atk = self:atkDir(team)
        local own = self:ownGoalX(team)
        sx = own + atk * clamp(math.abs(sx - own), 20, 52)
        sy = clamp(sy, H / 2 - PEN_HALF + 12, H / 2 + PEN_HALF - 12)
    end
    for _, p in ipairs(self.players) do
        p.vx, p.vy, p.state, p.t, p.stunT, p.charge, p.passCharge, p.throughCharge, p.hold, p.gain =
            0, 0, "idle", 0, 0, 0, 0, 0, 0, 0
        p.noPickup, p.runTarget = 0, nil
        p.keeperHands = false
    end

    local taker
    if kind == "goalkick" then
        taker = self:get(team, 1)
    elseif kind == "corner" then
        taker = self:get(team, 6) -- winger takes corners
    else
        local bd
        for slot = 2, TEAM_SIZE do
            local p = self:get(team, slot)
            local d = len(p.x - sx, p.y - sy)
            if not bd or d < bd then taker, bd = p, d end
        end
    end

    local atk = self:atkDir(team)
    if kind == "throw" then
        taker.x = clamp(sx, 14, W - 14)
        taker.y = (sy <= 0) and 3 or (H - 3)
        taker.dirx, taker.diry = 0, (sy <= 0) and 1 or -1
        local mate, md
        for slot = 2, TEAM_SIZE do
            local p = self:get(team, slot)
            if p ~= taker then
                local d = len(p.x - sx, p.y - sy)
                if not md or d < md then mate, md = p, d end
            end
        end
        if mate then
            mate.x = clamp(sx + atk * 48, 32, W - 32)
            mate.y = (sy <= 0) and 74 or (H - 74)
            mate.dirx, mate.diry = norm(taker.x - mate.x, taker.y - mate.y)
        end
        for _, p in ipairs(self.players) do
            if p.team ~= team and p.role ~= "GK" then
                local dx, dy, d = norm(p.x - sx, p.y - sy)
                if d < 60 then
                    if d < 1e-4 then dx, dy = 0, (sy <= 0) and 1 or -1 end
                    p.x = clamp(sx + dx * 62, 18, W - 18)
                    p.y = clamp(sy + dy * 62, 18, H - 18)
                end
            end
        end
    elseif kind == "corner" then
        local inX = (sx < W / 2) and 1 or -1
        local inY = (sy < H / 2) and 1 or -1
        taker.x, taker.y = clamp(sx + inX * 4, 4, W - 4), clamp(sy + inY * 4, 4, H - 4)
        taker.dirx, taker.diry = norm(inX, inY)
        -- TacticAI (DeepMind/Liverpool FC): structured attacking corner zones + hybrid zonal/man defending!
        AI.setupCorner(self, team, taker, sx, sy)
    elseif kind == "goalkick" then
        for _, p in ipairs(self.players) do
            p.x, p.y = self:home(p)
            p.dirx, p.diry = (p.team == 1) and 1 or -1, 0
            if p.team ~= team and p.role ~= "GK" then
                if self:atkDir(team) > 0 then
                    p.x = math.max(p.x, PEN_W + 32)
                else
                    p.x = math.min(p.x, W - PEN_W - 32)
                end
            end
        end
        taker.x = clamp(sx - atk * 8, 12, W - 12)
        taker.y = sy
        taker.dirx, taker.diry = atk, 0
        for _, p in ipairs(self.players) do
            if p.team ~= team and p.role ~= "GK" and dist(p, { x = sx, y = sy }) < 105 then
                local sign = (self:atkDir(team) > 0) and 1 or -1
                p.x = clamp(sx + sign * 108, 20, W - 20)
            end
        end
    elseif kind == "freekick" then
        -- Intelligent context-aware free-kick positioning for BOTH attacking & defending teams!
        local fkPlan = AI.setupFreeKick(self, team, sx, sy, isIndirect)
        if fkPlan and fkPlan.taker then taker = fkPlan.taker end
        self._restartWall = (fkPlan and fkPlan.wall) or {}
        self._fkPlan = fkPlan
    elseif kind == "penalty" then
        local defendingTeam = 3 - team
        local gk = self:get(defendingTeam, 1)
        local goalX = self:ownGoalX(defendingTeam)
        gk.x, gk.y = goalX - self:atkDir(team) * 10, H / 2
        gk.dirx, gk.diry = -self:atkDir(team), 0
        for _, p in ipairs(self.players) do
            if p ~= taker and p ~= gk then
                local dx, dy = norm(p.x - sx, p.y - sy)
                if len(p.x - sx, p.y - sy) < 150 then
                    p.x, p.y = clamp(sx - self:atkDir(team) * 150 + dx * 18, 24, W - 24),
                        clamp(sy + dy * 18, 24, H - 24)
                end
            end
        end
    end

    b.x, b.y = clamp(sx, 0, W), clamp(sy, 0, H)
    b.z = (kind == "throw") and 10 or 0
    b.vx, b.vy, b.vz, b.owner, b.spin, b.offsidePlayers = 0, 0, 0, nil, 0, nil
    b.throughPower = nil
    self.phase = "setpiece"
    self.setpiece = {
        kind = kind,
        team = team,
        taker = taker,
        x = b.x,
        y = b.y,
        t = 0,
        ready = (kind == "freekick") and 0.65 or 0.55,
        aimX = taker.dirx,
        aimY = taker.diry,
        stage = (kind == "freekick" or kind == "corner") and "aim" or nil,
        power = 0,
        powerDir = 1,
        lockedPower = nil,
        placeX = 0,
        placeY = 0,
        indirect = (kind == "freekick") and isIndirect or false,
        fkPlan = (kind == "freekick") and self._fkPlan or nil,
        wall = (kind == "freekick") and self._restartWall or nil
    }
    self._restartWall = nil
    self._fkPlan = nil
    if self.humans > 0 and team == 1 then
        self.ctrl = taker
    end
    local label = customLabel or ((kind == "throw") and "THROW-IN" or (kind == "corner") and "CORNER KICK"
        or (kind == "freekick") and (isIndirect and "INDIRECT FREE KICK" or "FREE KICK")
        or (kind == "penalty") and "PENALTY!" or "GOAL KICK")
    if kind == "corner" then
        self.stats[team].corners = self.stats[team].corners + 1
    elseif kind == "throw" then
        self.stats[team].throwIns = self.stats[team].throwIns + 1
    end
    -- Context-aware referee whistle & crowd reaction for set pieces!
    if kind == "penalty" then
        self:queueAudio("penalty_whistle", 0.90, b)
        self:queueAudio("setpiece_crowd", 0.85, b, { team = team, kind = "penalty", danger = 1.0 })
    elseif kind == "freekick" then
        self:queueAudio(isIndirect and "indirect_whistle" or "freekick_whistle", 0.80, b)
        local dGoal = len(self:oppGoalX(team) - b.x, H / 2 - b.y)
        self:queueAudio("setpiece_crowd", 0.72, b,
            { team = team, kind = "freekick", danger = clamp(1 - dGoal / 450, 0.25, 1.0) })
    elseif kind == "corner" then
        self:queueAudio("setpiece_crowd", 0.65, b, { team = team, kind = "corner", danger = 0.82 })
    elseif kind == "throw" then
        local dGoal = len(self:oppGoalX(team) - b.x, H / 2 - b.y)
        if dGoal < 300 then
            self:queueAudio("setpiece_crowd", 0.45, b, { team = team, kind = "throw", danger = 0.45 })
        end
    end
    self.outOfPlay = nil
    self.outOfPlayState = "READY_FOR_RESTART"
    self:recordEvent(kind, label, team)
    self:say(label, 1.6)
end

local function normalizeSetPieceDir(self, sp, dx, dy)
    local ux, uy = norm(dx, dy)
    if ux == 0 and uy == 0 then return sp.taker.dirx, sp.taker.diry end
    return norm(ux, uy)
end

function M:executeSetPiece(dx, dy, speed, vz, receiver, customSpin)
    local sp = self.setpiece
    if not sp then return end
    local taker, b = sp.taker, self.ball
    local ux, uy = normalizeSetPieceDir(self, sp, dx, dy)
    taker.dirx, taker.diry = ux, uy
    b.x = clamp(sp.x + ux * 6, 2, W - 2)
    b.y = clamp(sp.y + uy * 6, 2, H - 2)
    b.z = (sp.kind == "throw") and 10 or 0
    b.vx, b.vy, b.vz = ux * speed, uy * speed, vz or 0
    b.spin = customSpin or ((sp.kind == "corner") and ((sp.y < H / 2) and -1.8 or 1.8) or 0)
    b.owner = nil
    b.passFrom = receiver and taker or nil
    b.passTarget = receiver
    b.passTargetX, b.passTargetY = receiver and receiver.x or nil, receiver and receiver.y or nil
    b.lastTouch = taker
    b.restartKind = sp.kind
    b.indirectTaker = (sp.kind == "freekick" and sp.indirect) and taker or nil
    b.indirectTouched = false
    if receiver and sp.kind == "freekick" and (vz or 0) > 75 then
        local tx = (receiver.fkPlan and receiver.fkPlan.runX) or receiver.x
        local ty = (receiver.fkPlan and receiver.fkPlan.runY) or receiver.y
        receiver.runTarget = { x = tx, y = ty, t = clamp(2 * vz / 560 + 0.45, 0.85, 1.9) }
    end
    -- Freeze wall players briefly so they hold their line and never cheat sideways after the strike!
    if sp.kind == "freekick" and sp.wall then
        for _, wp in ipairs(sp.wall) do
            wp.wallHoldT = 0.45
            wp.vx, wp.vy = 0, 0
        end
    end
    for _, p in ipairs(self.players) do p.fkPlan = nil end
    if sp.kind == "penalty" or sp.kind == "goalkick" then
        self:queueAudio("restart_whistle", 0.72, sp)
    end
    self:queueAudio(sp.kind == "goalkick" and "goalkick" or sp.kind, 0.65, sp)
    b.handForbiddenTeam = (sp.kind == "throw") and sp.team or nil
    taker.noPickup, taker.charge = 0.45, 0
    taker.state, taker.t, taker.struck = "kick", 0.12, true
    taker.kickAnim = (sp.kind == "corner" or (vz or 0) > 75) and "lob" or "pass"
    self.phase, self.setpiece = "play", nil
    self.outOfPlay = nil
    self.outOfPlayState = "BALL_IN_PLAY"
    if self.humans > 0 and taker.role == "GK" then
        self.ctrl = nil
    end
end

local function executeRestartPass(self, sp, q, loft)
    local dx, dy, d = norm(q.x + q.vx * 0.18 - sp.x, q.y + q.vy * 0.18 - sp.y)
    if loft then
        local flight = clamp(d / 300, 0.62, 1.08)
        local speed = clamp((d / flight) * (1 + 0.08 * flight) + 8, 180, 560)
        local vz = clamp(280 * flight + 28, 120, 330)
        self:executeSetPiece(dx, dy, speed, vz, q)
    else
        self:executeSetPiece(dx, dy, groundPassSpeed(d + 10), 0, q)
    end
end

function M:autoExecuteSetPiece()
    local sp = self.setpiece
    local taker = sp.taker
    local atk = self:atkDir(sp.team)
    if sp.kind == "penalty" then
        local atk = self:atkDir(sp.team)
        local gk = self:get(3 - sp.team, 1)
        local side = (rand() < 0.5) and -1 or 1
        local dx, dy = norm(self:oppGoalX(sp.team) - sp.x, H / 2 + side * (GOAL_HALF - 8) - sp.y)
        if math.abs(gk.y - H / 2) < 8 then
            dy = dy + side * 0.16; dx, dy = norm(dx, dy)
        end
        self:executeSetPiece(dx, dy, 430, 80)
    elseif sp.kind == "freekick" then
        local act = AI.pickFreeKickAction(self, sp)
        if act then
            self:executeSetPiece(act.dx, act.dy, act.speed, act.vz, act.receiver, act.spin)
        else
            local gx = self:oppGoalX(sp.team) - atk * 115
            local dx, dy = norm(gx - sp.x, H / 2 - sp.y)
            self:executeSetPiece(dx, dy, 325, 170)
        end
    elseif sp.kind == "kickoff" then
        -- Mandatory kickoff pass to a teammate in own half (no dribbling/shooting from kickoff!)
        local q = self:bestPassTarget(taker, false, 240) or self:get(sp.team, 7)
        if q and q ~= taker then
            local dx, dy, d = norm(q.x - sp.x, q.y - sp.y)
            self:executeSetPiece(dx, dy, clamp(groundPassSpeed(d + 8), 155, 290), 0, q)
        else
            self:executeSetPiece(-atk, 0.25, 195, 0)
        end
    elseif sp.kind == "throw" then
        local q = self:bestPassTarget(taker, true, 260) or self:bestPassTarget(taker, false, 260)
        if q then
            local dx, dy, d = norm(q.x - sp.x, q.y - sp.y)
            self:executeSetPiece(dx, dy, clamp(d * 1.4 + 90, 150, 245), 55, q)
        else
            local inY = (sp.y <= H / 2) and 1 or -1
            self:executeSetPiece(atk * 0.6, inY * 0.8, 190, 55)
        end
    elseif sp.kind == "corner" then
        local dx, dy, spd, vz = AI.pickCornerDelivery(self, sp)
        if dx then
            self:executeSetPiece(dx, dy, spd, vz)
        else
            local gx = self:oppGoalX(sp.team)
            local tx, ty = gx - atk * (72 + rand() * 30), H / 2 + (rand() - 0.5) * 70
            local fx, fy = norm(tx - sp.x, ty - sp.y)
            self:executeSetPiece(fx, fy, 280 + rand() * 40, 130)
        end
    else -- goalkick: choose an open short outlet or a forward target.
        local _, nearest = self:nearestEnemy(taker)
        local short = self:bestPassTarget(taker, false, 260)
        local q = (nearest > 110 and short) or self:bestLongTarget(taker) or self:bestPassTarget(taker, true, 480)
        if q then
            executeRestartPass(self, sp, q, dist(q, sp) > 235)
        else
            local tx = clamp(sp.x + atk * 360, 36, W - 36)
            local bestY, bestSpace = H / 2, -1
            for _, offset in ipairs({ -150, -75, 0, 75, 150 }) do
                local ty = clamp(H / 2 + offset, 30, H - 30)
                local space = 999
                for _, e in ipairs(self.players) do
                    if e.team ~= sp.team and e.role ~= "GK" then space = math.min(space, len(e.x - tx, e.y - ty)) end
                end
                if space > bestSpace then bestY, bestSpace = ty, space end
            end
            local dx, dy, d = norm(tx - sp.x, bestY - sp.y)
            local flight = clamp(d / 300, 0.7, 1.15)
            self:executeSetPiece(dx, dy, clamp(d / flight * 1.08, 200, 560), 0.5 * 560 * flight + 25)
        end
    end
end

-- Shared Free-Kick & Corner physics parameterizer (used by BOTH execution & live trajectory preview!)
function M:freeKickParams(sp, pw, placeX, placeY)
    pw = clamp(pw or 0.65, 0.15, 1.0)
    placeX = clamp(placeX or 0, -1, 1)
    placeY = clamp(placeY or 0, -1, 1)
    local ax, ay = sp.aimX or (sp.taker and sp.taker.dirx) or self:atkDir(sp.team),
        sp.aimY or (sp.taker and sp.taker.diry) or 0
    if ax == 0 and ay == 0 then ax = self:atkDir(sp.team) end
    local baseAng = atan2(ay, ax)
    local finalAng = baseAng + placeX * 0.12
    local fx, fy = math.cos(finalAng), math.sin(finalAng)
    local spd, vz, spin
    if sp.kind == "corner" then
        spd = 215 + 220 * pw
        vz = clamp(95 + 115 * pw + (-placeY) * 55, 24, 255)
        spin = placeX * 3.0
    else
        spd = 255 + 225 * pw
        if placeY >= 0.72 then
            -- Low driven free kick: skims right along the grass!
            vz = clamp(10 + (1 - placeY) * 45, 4, 26)
            spd = spd * 1.08
        else
            -- Realistic lifting & dipping free kick (clears 19.5px wall at neutral/high lift & dips under 30px crossbar!)
            vz = clamp(118 + 82 * pw + (-placeY) * 70, 22, 260)
        end
        spin = placeX * 3.2
    end
    return fx, fy, spd, vz, spin
end

-- Exact physics trajectory simulator matching updateBall (returns 3D path, wall hit/clearance, goal target)
function M:predictFreeKick(sp, pw, placeX, placeY)
    local fx, fy, spd, vz, spin = self:freeKickParams(sp, pw, placeX, placeY)
    local x, y, z = clamp(sp.x + fx * 6, 2, W - 2), clamp(sp.y + fy * 6, 2, H - 2), 0
    local vx, vy = fx * spd, fy * spd
    local dMul = (self.envPhys and self.envPhys.ballDrag) or 1
    local wall = sp.wall or {}
    local pts = { { x = x, y = y, z = z } }
    local hitWall, hitPt, wallZ, maxZ = false, nil, nil, 0
    local dt = 1 / 60
    for step = 1, 75 do
        if math.abs(spin) > 0.02 and z > 0 then
            local s = len(vx, vy)
            if s > 20 then
                local perpX, perpY = -vy / s, vx / s
                vx = vx + perpX * spin * 95 * dt
                vy = vy + perpY * spin * 95 * dt
            end
        end
        spin = spin * math.max(0, 1 - 0.9 * dt)
        x, y, z = x + vx * dt, y + vy * dt, z + vz * dt
        vz = vz - 560 * dt
        if z > maxZ then maxZ = z end
        if z <= 0 then
            z = 0
            if vz < -28 then
                vz = -vz * 0.58; vx, vy = vx * 0.94, vy * 0.94
            else
                vz = 0
            end
        end
        local s = len(vx, vy)
        if s > 0 then
            local fr = (z > 0) and M.BALANCE.airResistance or (M.BALANCE.groundFriction * dMul)
            local lin = (z > 0) and M.BALANCE.airLinearDrag or (M.BALANCE.groundLinearDrag * dMul)
            local ns = math.max(0, s - (s * fr + lin) * dt)
            vx, vy = vx * ns / s, vy * ns / s
        end
        -- Check 3D collision against actual wall defenders (radius DEF_BODY_R, head height DEF_HEAD_H)
        for _, wp in ipairs(wall) do
            local wd = len(x - wp.x, y - wp.y)
            if wd <= DEF_BODY_R + 1.5 then
                if not wallZ then wallZ = z end
                if z <= DEF_HEAD_H then
                    hitWall = true
                    hitPt = { x = x, y = y, z = z }
                    break
                end
            end
        end
        if step % 2 == 0 or hitWall then
            pts[#pts + 1] = { x = x, y = y, z = z }
        end
        if hitWall or x <= 0 or x >= W or y <= 0 or y >= H then break end
    end
    return {
        pts = pts,
        hitWall = hitWall,
        hitPt = hitPt,
        wallZ = wallZ,
        maxZ = maxZ,
        endPt = pts[#pts],
        clearsWall = (not hitWall),
    }
end

function M:updateSetPiece(dt, input)
    local sp = self.setpiece
    if not sp then
        self.phase = "play"; return
    end
    sp.t = sp.t + dt
    for _, p in ipairs(self.players) do p.anim = p.anim + dt end
    local b = self.ball
    b.x, b.y = sp.x, sp.y
    b.z = (sp.kind == "throw") and 10 or 0
    b.vx, b.vy, b.vz = 0, 0, 0

    -- Smooth tactical positioning & dynamic runs for free kicks (attackers dart, markers track!)
    if sp.kind == "freekick" then
        AI.updateFreeKickMovement(self, sp, dt)
    end

    local isHuman = (self.humans > 0 and sp.team == 1)
    if isHuman then
        local taker = sp.taker
        self.ctrl = taker
        local mx, my = input.mx or 0, input.my or 0
        local twoSeg = (sp.kind == "freekick" or sp.kind == "corner")
        -- Stage 1 (or non-2-segment restarts): reuse exact normal passing directional input (full 360-degree freedom)
        if (not twoSeg or sp.stage == "aim") and len(mx, my) > 0.12 then
            local ux, uy = normalizeSetPieceDir(self, sp, mx, my)
            sp.aimX, sp.aimY = ux, uy
            taker.dirx, taker.diry = ux, uy
        end
        local ax, ay = sp.aimX or taker.dirx, sp.aimY or taker.diry
        if ax == 0 and ay == 0 then ax, ay = self:atkDir(sp.team), 0 end

        -- Two-segment Free Kick & Corner flow:
        --   Segment 1 ("aim")   -> show ball & choose 360° target direction -> tap Shoot to lock aim
        --   Segment 2a ("power")-> live power gauge sweeps -> tap Shoot/Pass to lock power
        --   Segment 2b ("place")-> fine-tune final placement (curl/height) -> tap Shoot/Pass to kick!
        if twoSeg and sp.t >= sp.ready then
            if sp.stage == "power" then
                sp.power = (sp.power or 0) + (sp.powerDir or 1) * dt * 1.35
                if sp.power >= 1 then
                    sp.power, sp.powerDir = 1, -1
                elseif sp.power <= 0.05 then
                    sp.power, sp.powerDir = 0.05, 1
                end
                if input.shootPressed or input.pass then
                    sp.lockedPower = clamp(sp.power, 0.15, 1.0)
                    sp.stage = "place"
                    sp.placeX, sp.placeY = 0, 0
                    return
                end
                if sp.t >= 14.0 then self:autoExecuteSetPiece() end
                return
            elseif sp.stage == "place" then
                if len(mx, my) > 0.12 then
                    sp.placeX = clamp((sp.placeX or 0) + mx * dt * 1.9, -1, 1)
                    sp.placeY = clamp((sp.placeY or 0) + my * dt * 1.9, -1, 1)
                end
                if input.shootPressed or input.pass then
                    local pw = sp.lockedPower or 0.65
                    local fx, fy, spd, vz, spin = self:freeKickParams(sp, pw, sp.placeX or 0, sp.placeY or 0)
                    local q = nil
                    if sp.kind == "corner" then
                        -- Tag nearest teammate near projected landing zone to attack the delivery
                        local landDist = clamp(spd * (2 * vz / 560), 90, 420)
                        local lx, ly = sp.x + fx * landDist, sp.y + fy * landDist
                        local bestD = 120
                        for slot = 2, TEAM_SIZE do
                            local mate = self:get(sp.team, slot)
                            if mate and mate ~= taker and not mate.dismissed then
                                local md = len(mate.x - lx, mate.y - ly)
                                if md < bestD then bestD, q = md, mate end
                            end
                        end
                    end
                    self:executeSetPiece(fx, fy, spd, vz, q, spin)
                    return
                end
                if sp.t >= 14.0 then self:autoExecuteSetPiece() end
                return
            end
        end

        -- Teammates recognize the intended 360-degree aim direction for non-FK restarts (FK uses AI.updateFreeKickMovement!)
        if sp.t > 0.25 and sp.kind ~= "penalty" and sp.kind ~= "freekick" then
            for slot = 2, TEAM_SIZE do
                local mate = self:get(sp.team, slot)
                if mate and mate ~= taker and not mate.dismissed then
                    local mdx, mdy, md = norm(mate.x - sp.x, mate.y - sp.y)
                    local dot = mdx * ax + mdy * ay
                    if dot > 0.55 and md > 45 and md < 340 then
                        -- Gently drift into an open pocket along the aimed corridor
                        local tx = clamp(mate.x + ax * 22 * dt, 20, W - 20)
                        local ty = clamp(mate.y + ay * 22 * dt, 20, H - 20)
                        mate.x, mate.y = tx, ty
                        mate.dirx, mate.diry = norm(sp.x - mate.x, sp.y - mate.y)
                    end
                end
            end
        end

        -- Helper: tag the best teammate in the aimed corridor to run onto the pass (NEVER bends kick direction!)
        local function alignedReceiver(maxDist)
            local best, bestSc
            for slot = 1, TEAM_SIZE do
                local q = self:get(sp.team, slot)
                if q and q ~= taker and not q.dismissed then
                    local qdx, qdy, qd = norm(q.x - sp.x, q.y - sp.y)
                    local dot = qdx * ax + qdy * ay
                    if qd > 24 and qd <= maxDist and dot > 0.45 then
                        local sc = dot * 120 - qd * 0.1
                        if not bestSc or sc > bestSc then bestSc, best = sc, q end
                    end
                end
            end
            return best
        end

        if sp.t >= sp.ready then
            if input.passDown then taker.passCharge = math.min(1, (taker.passCharge or 0) + dt / 0.60) end
            if input.throughDown then taker.throughCharge = math.min(1, (taker.throughCharge or 0) + dt / 0.65) end
            local passRelease = (input.passUp and (taker.passCharge or 0) > 0) or input.pass
            local throughRelease = (input.throughUp and (taker.throughCharge or 0) > 0) or input.through
            if input.lob or passRelease or throughRelease then
                local isLob = input.lob or input.ctrl
                local pwr = throughRelease and ((taker.throughCharge or 0) > 0 and taker.throughCharge or 0.55)
                    or ((taker.passCharge or 0) > 0 and taker.passCharge or 0.45)
                taker.passCharge, taker.throughCharge = 0, 0
                local q = alignedReceiver(isLob and 460 or 380)
                -- ALWAYS execute along the EXACT aimed direction (ax, ay) — zero forced correction!
                if sp.kind == "throw" then
                    self:executeSetPiece(ax, ay, clamp(150 + 145 * pwr, 145, 310), 55, q)
                elseif isLob then
                    local spd = clamp(185 + 230 * pwr, 180, 440)
                    local vz = clamp(120 + 135 * pwr, 115, 275)
                    self:executeSetPiece(ax, ay, spd, vz, q)
                elseif throughRelease then
                    local spd = clamp(210 + 220 * pwr, 200, 450)
                    self:executeSetPiece(ax, ay, spd, 0, q)
                else
                    local spd = clamp(165 + 225 * pwr, 155, 420)
                    self:executeSetPiece(ax, ay, spd, 0, q)
                end
                return
            end
            if twoSeg and sp.stage == "aim" and input.shootPressed and not input.ctrl then
                -- Lock Segment 1 aim -> enter Segment 2 power gauge!
                sp.stage = "power"
                sp.power, sp.powerDir = 0.05, 1
                taker.charge = 0
                return
            end
            if input.shootDown and sp.kind ~= "kickoff" then taker.charge = math.min(1, (taker.charge or 0) + dt / 0.65) end
            if sp.kind ~= "kickoff" and ((input.shootUp and (taker.charge or 0) > 0) or (input.shootPressed and input.ctrl)) then
                local pw = math.max(0.22, taker.charge or 0.55)
                taker.charge = 0
                local spd = (sp.kind == "throw") and (175 + 110 * pw) or (235 + 245 * pw)
                local vz = (sp.kind == "throw") and (55 + 35 * pw) or (input.ctrl and (125 + 65 * pw) or (42 + 95 * pw))
                self:executeSetPiece(ax, ay, spd, vz)
                return
            end
            if sp.t >= (twoSeg and 14.0 or 6.0) then
                self:autoExecuteSetPiece(); return
            end
        end
    else
        if sp.t >= (sp.kind == "kickoff" and 0.50 or 0.85) then self:autoExecuteSetPiece() end
    end
end

---------------------------------------------------------------- Tactical AI (Strict positional discipline — zero huddling!)
function M:anchor(p, hasBall)
    local b = self.ball
    local hx, hy = self:home(p)
    local atk = self:atkDir(p.team)
    local tac = self:tacticOf(p.team)

    local lineShift = hasBall and (tac.atkPush * W) or (tac.defLine * W)
    local roleBoost = 0
    if hasBall then
        if p.role == "FWD" then
            roleBoost = atk * 180
        elseif p.role == "MID" then
            roleBoost = atk * 110
        elseif p.role == "DEF" then
            roleBoost = atk * 45
        end
    else
        if p.role == "FWD" then
            roleBoost = (tac.defLine < -0.15) and (-atk * 45) or (atk * 25)
        elseif p.role == "DEF" then
            roleBoost = -atk * 20
        end
    end

    -- Each player strictly holds their own formation lane (hy) while the team slides together on X
    local bxInf = (p.role == "DEF") and 0.28 or ((p.role == "MID") and 0.36 or 0.32)
    local tx = hx + (b.x - W / 2) * bxInf + atk * lineShift + roleBoost
    local yPull = hasBall and 0.10 or 0.14
    local ty = hy + (b.y - H / 2) * yPull

    -- Positional X leash so defenders hold the back line and forwards stay upfield
    if p.role == "DEF" then
        if atk > 0 then tx = math.min(tx, W * 0.60) else tx = math.max(tx, W * 0.40) end
    elseif p.role == "FWD" and tac.defLine >= -0.15 then
        if atk > 0 then tx = math.max(tx, W * 0.38) else tx = math.min(tx, W * 0.62) end
    end

    -- Strong teammate spacing: never let teammates bunch within 95px of each other!
    for _, mate in ipairs(self.players) do
        if mate.team == p.team and mate ~= p and mate.role ~= "GK" then
            local dx, dy, d = norm(p.x - mate.x, p.y - mate.y)
            if d > 0.1 and d < 95 then
                local push = (95 - d) * 0.85
                tx, ty = tx + dx * push, ty + dy * push
            end
        end
    end

    return clamp(tx, 34, W - 34), clamp(ty, 26, H - 26)
end

function M:aiKeeper(p, dt)
    local b = self.ball
    local own = self:ownGoalX(p.team)
    local atk = self:atkDir(p.team)
    if b.owner == p then
        p.hold = p.hold + dt
        if p.hold < 1.25 then
            local hx, hy = self:home(p)
            return clamp((hx - p.x) / 180, -0.22, 0.22), clamp((hy - p.y) / 180, -0.22, 0.22)
        end
        -- Smart varied AI GK distribution: evaluates unmarked teammates across short throw, pass, and long punt!
        local _, pressure = self:nearestEnemy(p)
        local tac = self:tacticOf(p.team)
        local bestShort, bestShortSc = nil, -999
        local bestMid, bestMidSc = nil, -999
        for slot = 2, TEAM_SIZE do
            local q = self:get(p.team, slot)
            if q and not q.dismissed and q.state ~= "stun" then
                local d = dist(p, q)
                local risk = AI.laneRisk(self, p, q.x, q.y)
                local _, oppNear = self:nearestEnemy(q)
                local open = clamp((oppNear or 120) / 80, 0, 1.5)
                if d > 55 and d < 230 and risk < 0.28 then
                    local sc = open * 90 - risk * 110
                    if sc > bestShortSc then bestShortSc, bestShort = sc, q end
                elseif d >= 230 and d < 460 and risk < 0.35 then
                    local sc = open * 85 - risk * 90 + (q.role == "FWD" and 20 or 0)
                    if sc > bestMidSc then bestMidSc, bestMid = sc, q end
                end
            end
        end
        local roll = rand()
        if bestShort and (not pressure or pressure > 75) and tac.longFreq < 0.7 and roll < 0.48 then
            local dx, dy = norm(bestShort.x - p.x, bestShort.y - p.y)
            self:keeperDistribute(p, (roll < 0.24) and "throw" or "short", 0.45, dx, dy)
        elseif bestMid and roll < 0.78 then
            local dx, dy = norm(bestMid.x - p.x, bestMid.y - p.y)
            self:keeperDistribute(p, "targeted", 0.70, dx, dy)
        else
            self:keeperDistribute(p, "punt", 0.72 + rand() * 0.24, atk, (rand() - 0.5) * 0.65)
        end
        return 0, 0
    end
    p.hold = 0

    -- User-commanded GK rush out (holding X off-ball): sprint forward toward the ball to block!
    if self.humans > 0 and p.team == 1 and self.gkRush then
        local leftG = (self:atkDir(1) > 0)
        local tx = leftG and clamp(b.x, 14, PEN_W - 8) or clamp(b.x, W - PEN_W + 8, W - 14)
        local ty = clamp(b.y, H / 2 - PEN_HALF + 10, H / 2 + PEN_HALF - 10)
        local dx, dy = norm(tx - p.x, ty - p.y)
        return dx, dy, true
    end

    -- Smart angle-narrowing base line inside the 6-yard area
    local dGoal = len(b.x - own, b.y - H / 2)
    local standDist = clamp(16 + (1 - clamp(dGoal / 280, 0, 1)) * 14, 16, 30)
    local gxl = own + atk * standDist
    local ty = H / 2 + (b.y - H / 2) * 0.34

    local speed = len(b.vx, b.vy)
    local toward = (own == 0 and b.vx < -40) or (own == W and b.vx > 40)
    -- Track high chips/lobs heading toward goal: backpedal immediately to the goal line to catch/tip!
    if toward and speed > 95 and not b.owner and (b.z or 0) > 18 then
        local lineX = own + atk * 10
        local tLob = (lineX - b.x) / b.vx
        if tLob > 0.06 and tLob < 1.20 then
            local predLobY = b.y + b.vy * tLob
            if math.abs(predLobY - H / 2) <= GOAL_HALF + 14 then
                gxl = lineX
                ty = clamp(predLobY, H / 2 - GOAL_HALF + 6, H / 2 + GOAL_HALF - 6)
                local dx, dy = norm(gxl - p.x, ty - p.y)
                return dx, dy, true
            end
        end
    end
    if toward and speed > 130 and not b.owner then
        p.reactT = (p.reactT or 0) + dt
        local t = (gxl - b.x) / b.vx
        if t > 0.03 and t < 0.48 then
            local pred = b.y + b.vy * t
            local onTarget = math.abs(pred - H / 2) <= GOAL_HALF + 6 and b.z <= GOAL_H + 10
            if onTarget then
                local diveTarget = clamp(pred, H / 2 - GOAL_HALF - 2, H / 2 + GOAL_HALF + 2)
                local need = math.abs(diveTarget - p.y)
                local df = self:diffFor(p.team)
                local delay = math.max(0.06, df.react - 0.015 * p.def) * M.BALANCE.keeperReaction
                if p.reactT >= delay and p.slideCool <= 0 and need > 14 and inOwnBox(self, p, p.x, p.y) then
                    local travel = clamp(need * 0.9, 18, 48)
                    p.state, p.t, p.slideCool, p.reactT = "dive", 0, 1.3, 0
                    p.ddx, p.ddy = 0, (diveTarget > p.y) and 1 or -1
                    p.diveSpeed = travel / 0.225
                    return 0, 0
                end
                if p.reactT >= delay * 0.6 then ty = diveTarget end
            end
        end
    elseif not b.owner and inOwnBox(self, p, b.x, b.y) and speed < 110 then
        p.reactT = 0
        local dx, dy = norm(b.x - p.x, b.y - p.y)
        return dx, dy
    else
        p.reactT = 0
    end

    ty = clamp(ty, H / 2 - GOAL_HALF + 8, H / 2 + GOAL_HALF - 8)
    return clamp((gxl - p.x) / 8, -1, 1), clamp((ty - p.y) / 8, -1, 1)
end

local function chaserRank(list, p)
    if not list then return nil end
    for i = 1, #list do if list[i] == p then return i end end
    return nil
end

-- When a pass is in flight (no owner), find the teammate best positioned to receive it
function M:passReceiver(team)
    local b = self.ball
    if b.owner or not b.lastTouch or b.lastTouch.team ~= team then return nil end
    if b.passTarget and b.passTarget.team == team and not b.passTarget.dismissed
        and b.passTarget.state ~= "stun" then
        return b.passTarget
    end
    if len(b.vx, b.vy) < 35 then return nil end
    local px, py = b.x + b.vx * 0.35, b.y + b.vy * 0.35
    local best, bd
    for slot = 2, TEAM_SIZE do
        local p = self:get(team, slot)
        if p ~= b.lastTouch and p.state ~= "stun" and not (self.humans > 0 and team == 1 and p == self.ctrl) then
            local d = len(p.x - px, p.y - py)
            if d < 220 and (not bd or d < bd) then best, bd = p, d end
        end
    end
    return best
end

function M:passInterceptPoint(p)
    local b = self.ball
    local vx, vy = b.vx, b.vy
    local v2 = vx * vx + vy * vy
    if v2 < 1 then return b.x, b.y end
    local tx = (b.passTarget == p and b.passTargetX) or p.x
    local ty = (b.passTarget == p and b.passTargetY) or p.y
    local along = ((tx - b.x) * vx + (ty - b.y) * vy) / v2
    if b.passTarget == p and along <= 0 then return clamp(tx, 12, W - 12), clamp(ty, 12, H - 12) end
    local t = clamp(along, 0, 0.75)
    return clamp(b.x + vx * t, 12, W - 12), clamp(b.y + vy * t, 12, H - 12)
end

function M:ai(p, dt)
    if self.devFreezeAI then return 0, 0 end -- dev mode F6
    if p.state == "frozen" then return 0, 0 end
    if p.role == "GK" then return self:aiKeeper(p, dt) end
    local b = self.ball
    if not b.owner and b.z >= 14 and b.z <= 54 and self.chasers[p.team]
        and self.chasers[p.team][1] == p then
        -- Predict exact airborne intercept point at header height (~20px) so the nearest player gets under crosses!
        local vz = b.vz or 0
        local dz = math.max(0, (b.z or 0) - 18)
        local tInt = clamp((vz + math.sqrt(math.max(0, vz * vz + 2 * 560 * dz))) / 560, 0.08, 0.72)
        local tx = clamp(b.x + b.vx * tInt * 0.85, 22, W - 22)
        local ty = clamp(b.y + b.vy * tInt * 0.85, 22, H - 22)
        local dx, dy, d = norm(tx - p.x, ty - p.y)
        if d > 6 then return dx, dy end
        return 0, 0
    end
    local atk = self:atkDir(p.team)
    local gx = self:oppGoalX(p.team)
    local tac = self:tacticOf(p.team)
    p.aiT = p.aiT - dt / M.BALANCE.aiDecision

    -- Sprint onto a through ball / long ball target!
    if p.runTarget then
        p.runTarget.t = p.runTarget.t - dt
        if p.runTarget.t <= 0 or b.owner then
            p.runTarget = nil
        else
            local dx, dy, d = norm(p.runTarget.x - p.x, p.runTarget.y - p.y)
            if d < 14 then p.runTarget = nil else return dx, dy end
        end
    end

    -- ON THE BALL (4-way varied AI attacking: Cross+Header, Long-Range, Dribble, Pass-Pass)
    if b.owner == p then
        -- Rotate team attacking plan naturally every 6-10s so AI never spams one scoring pattern
        self.aiAttackPlan        = self.aiAttackPlan or { "pass_combo", "cross_header" }
        self.aiPlanTimer         = self.aiPlanTimer or { 0, 0 }
        self.aiPlanTimer[p.team] = (self.aiPlanTimer[p.team] or 0) - dt
        if self.aiPlanTimer[p.team] <= 0 then
            local plans = { "cross_header", "long_range", "dribble", "pass_combo" }
            local prev = self.aiAttackPlan[p.team]
            local pick = plans[rand(1, #plans)]
            if pick == prev then pick = plans[(rand(1, #plans - 1) % #plans) + 1] end
            self.aiAttackPlan[p.team] = pick
            self.aiPlanTimer[p.team] = 5.5 + rand() * 4.5
        end
        local plan = self.aiAttackPlan[p.team]
        local dg = len(gx - p.x, H / 2 - p.y)
        local near, nd = self:nearestEnemy(p)

        -- A. LONG-RANGE SCREAMERS (when plan == "long_range" or skilled MID/FWD has space outside box)
        if (plan == "long_range" or (p.role == "MID" and rand() < 0.35))
            and p.role ~= "DEF" and dg >= 185 and dg <= 315 and math.abs(p.y - H / 2) < 135
            and (not nd or nd > 30) and p.aiT <= 0 and rand() < dt * (plan == "long_range" and 2.6 or 0.7) then
            local mode = (rand() < 0.45) and "curve" or nil
            self:shootBall(p, 0.72 + rand() * 0.25, true, mode)
            p.aiAction = "LONG_SHOT"
            p.aiT = 1.2
            return 0, 0
        end

        -- 1. Balanced context-aware shooting (distance, angle, pressure, xG, teammate check!)
        local wantShoot, xg = AI.shouldShoot(self, p, dt)
        if wantShoot then
            local ogk = self:get(3 - p.team, 1)
            local gkOffLine = math.abs(ogk.x - gx)
            if gkOffLine > 52 and dg > 105 and dg < 205 and p.role ~= "DEF" and rand() < 0.28 then
                self:lobShot(p)
            else
                local aiMode = (dg < 175 and rand() < 0.50) and "low" or
                    ((dg >= 165 and rand() < 0.35) and "curve" or nil)
                local pwr = (dg < 165) and (0.52 + rand() * 0.30) or (0.64 + rand() * 0.32)
                self:shootBall(p, pwr, true, aiMode)
            end
            return 0, 0
        end

        -- B. CROSSES & HEADERS: wide in final third -> lofted aerial cross into box runners!
        local crossZoneX = (plan == "cross_header") and 295 or 235
        local crossZoneY = (plan == "cross_header") and 105 or 130
        if math.abs(gx - p.x) < crossZoneX and math.abs(p.y - H / 2) > crossZoneY and p.aiT <= 0
            and rand() < dt * (plan == "cross_header" and 4.2 or 2.8) then
            self:crossBall(p, (plan == "cross_header" or rand() < 0.65) and "lofted" or nil)
            p.aiAction = "CROSS"
            p.aiT = 1.05
            return 0, 0
        end

        -- In "cross_header" plan, central players actively switch the ball out to wide wingers!
        if plan == "cross_header" and math.abs(p.y - H / 2) < 95 and math.abs(gx - p.x) < 420 and p.aiT <= 0 and rand() < dt * 2.2 then
            local wideTarget, bestW = nil, -999
            for slot = 2, TEAM_SIZE do
                local q = self:get(p.team, slot)
                if q and q ~= p and not q.dismissed and math.abs(q.y - H / 2) > 115 and math.abs(gx - q.x) < 340 then
                    local sc = math.abs(q.y - H / 2) - len(q.x - p.x, q.y - p.y) * 0.25
                    if sc > bestW then bestW, wideTarget = sc, q end
                end
            end
            if wideTarget then
                self:passTo(p, wideTarget); p.aiT = 0.85; return 0, 0
            end
        end

        -- 2. Direct Long Ball tactic (or clearing under pressure for Park Bus)
        if p.aiT <= 0 and p.gain > 0.25 and rand() < dt * tac.longFreq * 1.4 then
            local q = self:bestLongTarget(p)
            if q then
                self:longBallTo(p, q); p.aiT = 1.6; return 0, 0
            end
        end

        -- 3. Incisive Through Pass (boosted in pass_combo!)
        local thruRate = tac.throughFreq * ((plan == "pass_combo") and 2.2 or 1.5)
        if p.aiT <= 0 and p.gain > 0.20 and rand() < dt * thruRate then
            local q = self:bestThroughTarget(p) or AI.bestPass(self, p, true, 360)
            if q then
                self:throughPassTo(p, q, 0.55); p.aiAction = "THROUGH"; p.aiT = 1.10; return 0, 0
            end
        end

        -- 4. Under immediate pressure -> quick release pass (unless in bold 1v1 dribble plan!)
        if near and nd < (plan == "dribble" and 24 or 38) and p.aiT <= 0 then
            local q = AI.bestPass(self, p, true, 300) or AI.bestPass(self, p, false, 300) or AI.safeResetPass(self, p)
            if q then
                self:passTo(p, q); p.aiT = 0.60; return 0, 0
            end
        end

        -- C. PASS-PASS COMBINATION PLAY (short quick wall-passes even near the box!)
        local passDistGate = (plan == "pass_combo") and 140 or ((plan == "dribble") and 340 or 250)
        local passMult = (plan == "pass_combo") and 2.1 or ((plan == "dribble") and 0.45 or 0.85)
        if dg > passDistGate and p.aiT <= 0 and rand() < dt * tac.passFreq * passMult then
            local q = AI.bestPass(self, p, false, (plan == "pass_combo" or tac.passFreq > 1.2) and 250 or 380)
            if q then
                self:passTo(p, q)
                p.aiAction = "PASS_COMBO"
                p.aiT = (plan == "pass_combo") and 0.52 or ((tac.passFreq > 1.2) and 0.85 or 1.40)
                return 0, 0
            end
        end

        -- D. DRIBBLE & CUT-INSIDE (or drive wide when in cross_header plan)
        p.aiAction = "DRIBBLE"
        local ux, uy = AI.dribbleVector(self, p)
        if plan == "cross_header" and math.abs(gx - p.x) < 360 and math.abs(p.y - H / 2) < 130 then
            local flankY = (p.y < H / 2) and -0.55 or 0.55
            ux, uy = norm(atk * 0.85, flankY)
        elseif plan == "dribble" and dg < 260 then
            -- Sharp cut-inside feint toward goal corners
            local cutY = (p.y > H / 2) and -0.45 or 0.45
            ux, uy = norm(ux * 0.78 + atk * 0.35, uy * 0.65 + cutY * 0.35)
        end
        return ux, uy, (p.stamina or 1) > 0.25
    end

    -- OFF THE BALL (coordinated team defending + active attacking support + pass reception)
    local passInFlight = (not b.owner and b.lastTouch and b.lastTouch.team == p.team and len(b.vx, b.vy) > 35)
    local teamHasBall = (b.owner and b.owner.team == p.team) or passInFlight

    -- 1. If a teammate just passed toward us, SPRINT to meet & control the pass!
    if passInFlight and self:passReceiver(p.team) == p then
        local tx, ty = self:passInterceptPoint(p)
        local dx, dy = norm(tx - p.x, ty - p.y)
        return dx, dy, (p.stamina or 1) > 0.15
    end

    local rank = (not teamHasBall) and chaserRank(self.chasers[p.team], p) or nil

    local df = self:diffFor(p.team)
    -- 2. Risk-aware defensive challenge when right next to opposing carrier (no reckless last-man lunges!)
    if not teamHasBall and b.owner and dist(p, b.owner) < 26 and p.slideCool <= 0 then
        local act = AI.shouldChallenge(self, p, b.owner, df, tac, dt)
        if act == "stand" then
            p.dirx, p.diry = norm(b.owner.x - p.x, b.owner.y - p.y)
            self:startStandTackle(p); return 0, 0
        end
    end

    if rank == 1 then
        -- PRIMARY PRESSER
        p.aiAction = "PRESS"
        local o = b.owner
        local tx, ty = b.x + b.vx * 0.16, b.y + b.vy * 0.16
        if o then
            local d = dist(p, o)
            if d > 30 then
                tx = clamp(o.x - atk * 10, 16, W - 16)
                ty = o.y
            else
                tx, ty = b.x, b.y
            end
            local act = AI.shouldChallenge(self, p, o, df, tac, dt)
            if act == "stand" then
                p.dirx, p.diry = norm(o.x - p.x, o.y - p.y)
                self:startStandTackle(p); return 0, 0
            elseif act == "slide" then
                p.dirx, p.diry = norm(o.x - p.x, o.y - p.y)
                self:startSlide(p); return 0, 0
            end
        end
        p.aiTx, p.aiTy = tx, ty
        local dx, dy = norm(tx - p.x, ty - p.y)
        return dx, dy, (p.stamina or 1) > 0.22
    elseif rank == 2 then
        -- COVER DEFENDER (protects space goal-side & wide behind primary presser)
        p.aiAction = "COVER"
        local tx = clamp(b.x - atk * 62, 56, W - 56)
        local ty = clamp(b.y + ((p.y >= b.y) and 42 or -42), 28, H - 28)
        p.aiTx, p.aiTy = tx, ty
        local dx, dy, d = norm(tx - p.x, ty - p.y)
        local k = clamp(d / 20, 0, 1)
        return dx * k, dy * k, d > 85 and (p.stamina or 1) > 0.35
    end

    -- Unified EA FC / eFootball Dynamic Tactical Positioning with interval hysteresis (zero jitter!)
    p.thinkT = (p.thinkT or 0) - dt
    if p.thinkT <= 0 or not p.aiTx then
        p.thinkT = (df.thinkInt or 0.12) * (0.85 + rand() * 0.3)
        local ntx, nty, sp = AI.computeTacticalTarget(self, p, teamHasBall)
        if p.aiTx then
            p.aiTx = p.aiTx + (ntx - p.aiTx) * 0.65
            p.aiTy = p.aiTy + (nty - p.aiTy) * 0.65
        else
            p.aiTx, p.aiTy = ntx, nty
        end
        p.aiSprint = sp
    end
    local dx, dy, d = norm(p.aiTx - p.x, p.aiTy - p.y)
    if d < 10 then return 0, 0, false end -- smooth arrival deadzone (no jittering!)
    local k = clamp((d - 6) / 22, 0, 1)
    return dx * k, dy * k, (p.aiSprint or d > 125) and (p.stamina or 1) > 0.38
end

---------------------------------------------------------------- players
local function move(self, p, dt)
    p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
    if p.role == "GK" then
        local leftG = (self:atkDir(p.team) > 0)
        local minX = leftG and 10 or (W - PEN_W + 6)
        local maxX = leftG and (PEN_W - 6) or (W - 10)
        if p.x < minX then p.x, p.vx = minX, 0 elseif p.x > maxX then p.x, p.vx = maxX, 0 end
        local minY, maxY = H / 2 - PEN_HALF + 8, H / 2 + PEN_HALF - 8
        if p.y < minY then p.y, p.vy = minY, 0 elseif p.y > maxY then p.y, p.vy = maxY, 0 end
    else
        if p.x < 10 then p.x, p.vx = 10, 0 elseif p.x > W - 10 then p.x, p.vx = W - 10, 0 end
        if p.y < 10 then p.y, p.vy = 10, 0 elseif p.y > H - 10 then p.y, p.vy = H - 10, 0 end
    end
end

function M:updatePlayer(p, dt, input)
    local b = self.ball
    p.anim = p.anim + dt
    if p.dismissed then
        p.vx, p.vy = 0, 0; return
    end
    p.noPickup = math.max(0, p.noPickup - dt)
    p.firstTouchT = math.max(0, (p.firstTouchT or 0) - dt)
    if (p.wallHoldT or 0) > 0 then
        p.wallHoldT = math.max(0, p.wallHoldT - dt)
        p.vx, p.vy, p.state = 0, 0, "idle"
        return
    end
    p.slideCool = p.slideCool - dt
    if b.owner == p then p.gain = p.gain + dt else p.gain = 0 end

    if p.state == "frozen" then
        p.vx, p.vy = 0, 0; return
    elseif p.state == "header" or p.state == "bicycle" then
        p.t = p.t + dt
        -- Smooth jump/landing deceleration (no sliding or teleporting)
        local damp = math.max(0, 1 - 5.5 * dt)
        p.vx, p.vy = p.vx * damp, p.vy * damp
        move(self, p, dt)
        -- Synchronized ball contact at the exact animation peak frame!
        if p.aerialStrike and not p.aerialStrike.struck and p.t >= p.aerialStrike.contactT then
            applyAerialContact(self, p, p.aerialStrike)
        end
        local dur = (p.state == "bicycle") and 0.58 or 0.46
        if p.t >= dur then p.state, p.t, p.kickAnim, p.aerialStrike = "idle", 0, nil, nil end
        return
    elseif p.state == "stun" then
        p.t = p.t + dt
        local k = math.max(0, 1 - 6 * dt); p.vx, p.vy = p.vx * k, p.vy * k
        move(self, p, dt)
        if p.t >= p.stunT then p.state, p.t = "idle", 0 end
        return
    elseif p.state == "stand_tackle" then
        p.t = p.t + dt
        local k = math.max(0, 1 - p.t / 0.36)
        p.vx, p.vy = p.sdx * 115 * k, p.sdy * 115 * k
        move(self, p, dt)
        if not p.struck and p.t >= 0.08 then
            local reachMul, cleanProb = Attr.defenseProfile(p)
            local tklReach = 20 * reachMul
            local o = b.owner
            local victim = (o and o.team ~= p.team and o.state ~= "stun") and o
                or ((b.releaseBy and b.releaseBy.team ~= p.team and (b.releaseAge or 99) < 0.36
                    and dist(p, b.releaseBy) < tklReach) and b.releaseBy or nil)
            if victim and (victim.firstTouchT or 0) <= 0 and dist(p, victim) < tklReach then
                if self:challengeFoul(p, victim, false) then return end
                if not o then
                    -- A clean challenge can still win the loose ball after the contact.
                    if dist(p, b) < 16 * reachMul and b.z < 12 and p.noPickup <= 0 then
                        p.struck = true
                        b.owner, b.lastTouch, b.passFrom = p, p, nil
                        b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil
                        b.releaseBy, b.releaseAge = nil, nil
                    end
                    return
                end
                p.struck = true
                o.noPickup = 0.55
                if rand() <= cleanProb then
                    b.owner, b.lastTouch, b.passFrom, p.gain = p, p, nil, 0
                else
                    -- Poor tackler knocks the ball loose rather than winning clean possession
                    b.owner, b.lastTouch, b.passFrom = nil, p, nil
                    b.vx, b.vy = p.sdx * 115 + (rand() - 0.5) * 70, p.sdy * 115 + (rand() - 0.5) * 70
                end
                b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil
                b.releaseBy, b.releaseAge = nil, nil
                if b.handForbiddenTeam and p.team ~= b.handForbiddenTeam then b.handForbiddenTeam = nil end
                if self.stats[p.team] then self.stats[p.team].tackles = self.stats[p.team].tackles + 1 end
            elseif not o and dist(p, b) < 16 * reachMul and b.z < 12 and p.noPickup <= 0 then
                p.struck = true
                b.owner, b.lastTouch, b.passFrom, p.gain = p, p, nil, 0
            end
        end
        if p.t >= 0.36 * M.BALANCE.recovery then p.state, p.t = "idle", 0 end
        return
    elseif p.state == "slide" then
        p.t = p.t + dt
        local k = math.max(0, 1 - p.t / 0.6)
        p.vx, p.vy = p.sdx * 250 * k, p.sdy * 250 * k
        move(self, p, dt)
        local reachMul = Attr.defenseProfile(p)
        local slideReach = 16 * reachMul
        local o = b.owner
        local victim = (o and o.team ~= p.team and o.state ~= "stun") and o
            or ((b.releaseBy and b.releaseBy.team ~= p.team and (b.releaseAge or 99) < 0.36
                and dist(p, b.releaseBy) < slideReach) and b.releaseBy or nil)
        if victim and (victim.firstTouchT or 0) <= 0 and p.t > 0.05 and dist(p, victim) < slideReach then
            if self:challengeFoul(p, victim, true) then return end
            if o then self:tackle(p, o) end
        elseif not o and dist(p, b) < 14 * reachMul and b.z < 12 and p.noPickup <= 0 then
            b.owner, b.lastTouch = p, p
            b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil
            p.gain = 0
        end
        if p.t >= 0.6 * M.BALANCE.recovery then p.state, p.t = "idle", 0 end
        return
    elseif p.state == "dive" then
        p.t = p.t + dt
        local k = math.max(0, 1 - p.t / 0.45)
        p.vx, p.vy = 0, p.ddy * (p.diveSpeed or 160) * k
        move(self, p, dt)
        p.y = clamp(p.y, H / 2 - GOAL_HALF - 18, H / 2 + GOAL_HALF + 18)
        if p.t >= 0.48 then p.state, p.t = "idle", 0 end
        return
    elseif p.state == "kick" then
        local actionDt = (p == self.powerKicker and self.powerKickCinematic > 0) and dt * 0.52 or dt
        p.t = p.t + actionDt
        p.vx, p.vy = p.vx * 0.9, p.vy * 0.9
        move(self, p, dt)
        if not p.struck and p.t >= 0.12 then
            p.struck = true
            if b.owner == p or (not b.owner and dist(p, b) < 18) then launch(self, p, p.kick) end
        end
        if p.t >= 0.42 * M.BALANCE.recovery then p.state, p.t = "idle", 0 end
        return
    end

    local mx, my, sprint = 0, 0, false
    local gkHoldingHuman = (self.humans > 0 and p.team == 1 and p.role == "GK" and b.owner == p and p.keeperHands)
    local human = (self.humans > 0 and p == self.ctrl and (p.role ~= "GK" or gkHoldingHuman))
    if human and gkHoldingHuman then
        -- USER-CONTROLLED GOALKEEPER DISTRIBUTION (360-degree aim, short pass / throw / targeted / punt, 6s rule!)
        mx, my = input.mx or 0, input.my or 0
        if len(mx, my) > 0.15 then
            local ux, uy = norm(mx, my)
            p.dirx, p.diry = ux, uy
        end
        p.hold = (p.hold or 0) + dt
        if p.hold >= 6.5 then
            -- 6-second rule violation: referee awards indirect free kick outside penalty area!
            p.keeperHands, p.hold = false, 0
            local fx = (self:atkDir(1) > 0) and (PEN_W + 10) or (W - PEN_W - 10)
            self:startSetPiece("freekick", 2, fx, clamp(p.y, H / 2 - 90, H / 2 + 90), "GK 6-SEC RULE!")
            return
        end
        -- Sprint never triggers distribution; S=short pass/throw, X=targeted throw, D/A=punt/long kick!
        if input.passDown then p.passCharge = math.min(1, (p.passCharge or 0) + dt / 0.60) end
        if (input.passUp and (p.passCharge or 0) > 0) or input.pass then
            local pwr = (p.passCharge and p.passCharge > 0) and p.passCharge or 0.45
            self:keeperDistribute(p, (pwr < 0.35) and "throw" or "short", pwr, mx ~= 0 and mx or p.dirx,
                my ~= 0 and my or p.diry)
            return
        elseif input.through or input.throughUp then
            self:keeperDistribute(p, "targeted", 0.65, mx ~= 0 and mx or p.dirx, my ~= 0 and my or p.diry)
            return
        elseif input.lob then
            self:keeperDistribute(p, "long", 0.72, mx ~= 0 and mx or p.dirx, my ~= 0 and my or p.diry)
            return
        end
        if input.shootDown then p.charge = math.min(1, (p.charge or 0) + dt / 0.65) end
        if input.shootUp and p.charge > 0 then
            self:keeperDistribute(p, "punt", math.max(0.30, p.charge), mx ~= 0 and mx or p.dirx, my ~= 0 and my or p
                .diry)
            return
        end
        -- Allow gentle positioning inside the penalty box while aiming
        local sp = p.spd * 0.55
        p.vx, p.vy = mx * sp, my * sp
        move(self, p, dt)
        p.state = (len(p.vx, p.vy) > 10) and "run" or "idle"
        return
    end
    if human then
        mx, my, sprint = input.mx or 0, input.my or 0, input.sprint
        if len(mx, my) > 0.15 then
            local ux, uy = norm(mx, my)
            local turn = math.min(1, dt * M.BALANCE.turnRate)
            p.dirx, p.diry = norm(p.dirx + (ux - p.dirx) * turn, p.diry + (uy - p.diry) * turn)
        end
        -- Low-airborne Volley (z 10..17); higher balls (>=18) route to unified buffered Header / Bicycle Kick below!
        if not b.owner and b.z >= 10 and b.z < 18 and dist(p, b) <= 24 and (input.shootPressed or input.shootUp) then
            if self:performVolley(p, math.max(0.45, p.charge or 0.6)) then
                p.charge = 0; return
            end
        end
        if b.owner == p then
            -- First-time one-touch shot if user pre-charged Shoot right before the ball arrived!
            if p.queuedShot then
                local q = p.queuedShot; p.queuedShot = nil
                p.charge = 0; p.passCharge = 0; p.pendingShot = nil
                self:shootBall(p, q.power, true, q.mode)
                if p.state == "kick" then return end
            end
            -- Wide crossing: pressing D/LOB near sidelines in final third delivers a real cross into the box!
            local gx = self:oppGoalX(p.team)
            if input.lob and math.abs(gx - p.x) < 250 and math.abs(p.y - H / 2) > 125 then
                local style = input.ctrl and "low" or (input.sprint and "driven" or "lofted")
                self:crossBall(p, style); p.passCharge = 0
                if p.state ~= "idle" and p.state ~= "run" then return end
            end
            -- ON THE BALL: S=charged pass, Ctrl+S/D=lob, X=charged through ball, A=charged shot, Ctrl+A=lob shot
            if input.throughDown then p.throughCharge = math.min(1, (p.throughCharge or 0) + dt / 0.72) end
            if (input.throughUp and (p.throughCharge or 0) > 0) or input.through then
                local pwr = (p.throughCharge and p.throughCharge > 0) and p.throughCharge or 0.45
                p.throughCharge = 0
                local q = self:bestThroughTarget(p, pwr, mx, my) or self:humanPassTarget(p, mx, my)
                if q then
                    self:throughPassTo(p, q, pwr)
                else
                    self:startKick(p, p.dirx, p.diry, 210 + pwr * 230, 0, "pass", true)
                end
                if p.state ~= "idle" and p.state ~= "run" then return end
            end
            if input.passPressed and input.ctrl then
                local q = self:humanPassTarget(p, mx, my)
                self:lobPassTo(p, q); p.passCharge = 0
                if p.state ~= "idle" and p.state ~= "run" then return end
            end
            if input.passDown and not input.ctrl then
                p.passCharge = math.min(1, (p.passCharge or 0) + dt / 0.60)
            end
            if (input.passUp and (p.passCharge or 0) > 0) or input.pass then
                local pwr = (p.passCharge and p.passCharge > 0) and p.passCharge or 0.45
                p.passCharge = 0
                local q = self:humanPassTarget(p, mx, my)
                if input.ctrl then
                    self:lobPassTo(p, q)
                elseif q then
                    local mul = 0.76 + pwr * 0.62
                    self:passTo(p, q, mul, true)
                else
                    local spread = (pwr > 0.88) and ((rand() - 0.5) * 0.14) or 0
                    local ang = atan2(p.diry, p.dirx) + spread
                    self:startKick(p, math.cos(ang), math.sin(ang), 175 + 145 * pwr, 0, "pass", true)
                end
                if p.state ~= "idle" and p.state ~= "run" then return end
            elseif input.lob then
                local q = self:humanPassTarget(p, mx, my)
                self:lobPassTo(p, q); p.passCharge = 0
                if p.state ~= "idle" and p.state ~= "run" then return end
            end
            -- Mobile contextual 5-way Shoot gesture (Tap=Normal, Up=Chip, Left/Right=Low Driven, Down=Curved)
            if input.shootMode and input.shootUp then
                local pwr = math.max(0.24, p.charge or 0.45)
                p.pendingShot, p.charge, p.passCharge, p.ignoreShootUp = nil, 0, 0, false
                if input.shootMode == "chip" then
                    p.lastShotMode = "chip"
                    self:lobShot(p)
                else
                    self:shootBall(p, pwr, true, input.shootMode)
                end
                if p.state == "kick" then return end
            end
            if input.shootPressed and input.ctrl then
                self:lobShot(p); p.charge = 0; p.passCharge = 0; p.pendingShot = nil
                if p.state == "kick" then return end
            end
            -- Snappy Two-Mode Shooting:
            -- 1) Hold & release (>=0.12s) -> INSTANT normal power-scaled shot on release (0ms delay!)
            -- 2) Quick double-tap within 0.18s -> INSTANT LOW DRIVEN SHOT
            -- 3) Quick single-tap -> fires crisply after 0.18s
            local DTAP_WIN = 0.18
            if input.shootPressed and not input.ctrl then
                if p.pendingShot and p.pendingShot.t <= DTAP_WIN then
                    local pwr = math.max(0.68, p.pendingShot.power or 0.68)
                    p.pendingShot = nil; p.charge = 0; p.passCharge = 0; p.ignoreShootUp = true
                    self:shootBall(p, pwr, true, "low")
                    if p.state == "kick" then return end
                else
                    p.pendingShot = { t = 0, hold = 0, power = 0.20, released = false }
                    p.ignoreShootUp = false
                end
            end
            if input.shootDown and not input.ctrl then
                p.charge = math.min(1, p.charge + dt / 0.48)
                if p.pendingShot then
                    p.pendingShot.hold = (p.pendingShot.hold or 0) + dt
                    p.pendingShot.power = math.max(0.18, p.charge)
                end
            end
            if input.shootUp then
                if p.ignoreShootUp then
                    p.ignoreShootUp = false; p.charge = 0
                elseif p.pendingShot then
                    local held = p.pendingShot.hold or 0
                    local pwr = math.max(0.18, p.charge > 0 and p.charge or p.pendingShot.power)
                    if held >= 0.12 then
                        p.pendingShot = nil; p.charge = 0; p.passCharge = 0
                        self:shootBall(p, pwr, true)
                        if p.state == "kick" then return end
                    else
                        p.pendingShot.released = true
                        p.pendingShot.power = pwr
                        p.charge = 0
                    end
                elseif p.charge > 0 then
                    if input.ctrl then self:lobShot(p) else self:shootBall(p, math.max(0.18, p.charge), true) end
                    p.charge = 0; p.passCharge = 0
                    if p.state == "kick" then return end
                end
            end
            if p.pendingShot then
                p.pendingShot.t = p.pendingShot.t + dt
                if p.pendingShot.t >= DTAP_WIN and (p.pendingShot.released or not input.shootDown) then
                    local pwr = p.pendingShot.power or 0.22
                    p.pendingShot = nil; p.charge = 0; p.passCharge = 0
                    self:shootBall(p, pwr, true)
                    if p.state == "kick" then return end
                end
            end
        else
            p.pendingShot, p.ignoreShootUp = nil, false
            -- Pre-charge & buffer a one-touch first-time shot when a teammate's pass or loose ball is arriving!
            local incoming = (not b.owner) and (dist(p, b) < 120) and
                (b.passTarget == p or (b.lastTouch and b.lastTouch.team == p.team))
            if incoming then
                if input.shootDown and not input.ctrl then
                    p.charge = math.min(1, (p.charge or 0) + dt / 0.48)
                end
                if input.shootUp and (p.charge or 0) > 0 then
                    p.queuedShot = { power = math.max(0.24, p.charge), t = 0.45 }
                    p.charge = 0
                end
            else
                if p.queuedShot then
                    p.queuedShot.t = p.queuedShot.t - dt
                    if p.queuedShot.t <= 0 then p.queuedShot = nil end
                end
            end
            -- Aerial header & bicycle kick input + 0.36s timing buffer (fixes missing passPressed & tackle override!)
            local passTrig = input.pass or input.passPressed or input.passUp
            local airborneNear = (not b.owner) and (b.z >= 10) and (dist(p, b) < 115)
            if airborneNear and (input.shootPressed or passTrig) then
                p.aerialIntent = {
                    action = input.shootPressed and "shoot" or "pass",
                    mx = input.mx or 0,
                    my = input.my or 0,
                    t = 0.36,
                }
            end
            if p.aerialIntent then
                p.aerialIntent.t = p.aerialIntent.t - dt
                if p.aerialIntent.t <= 0 or b.owner or (b.z or 0) < 8 then
                    p.aerialIntent = nil
                else
                    local act = p.aerialIntent.action
                    local target = (act == "pass") and self:humanPassTarget(p, p.aerialIntent.mx, p.aerialIntent.my) or
                        nil
                    if self:performHeader(p, act, target, true, p.aerialIntent.mx, p.aerialIntent.my) then
                        return
                    end
                end
            end
            -- OFF THE BALL: S(hold)=press opponent, D=slide tackle, A=standing tackle, X(hold)=GK rush out
            -- (Never override an active airborne aerial intent with a standing tackle!)
            p.charge, p.passCharge, p.throughCharge = 0, 0, 0
            if input.lob and not airborneNear then
                self:startSlide(p)
                if p.state ~= "idle" and p.state ~= "run" then return end
            elseif (input.tacklePressed or (input.shootPressed and not airborneNear)) then
                self:startStandTackle(p)
                if p.state ~= "idle" and p.state ~= "run" then return end
            elseif input.pressDown then
                -- Auto-press toward ball / opposing carrier!
                local tx = b.owner and clamp(b.owner.x - 10, 14, W - 14) or b.x
                local ty = b.owner and b.owner.y or b.y
                local px, py = norm(tx - p.x, ty - p.y)
                mx, my = px, py
                if px ~= 0 or py ~= 0 then p.dirx, p.diry = px, py end
            end
        end
    else
        mx, my, sprint = self:ai(p, dt)
        if p.state ~= "idle" and p.state ~= "run" then return end
    end

    local ml = len(mx, my)
    if ml > 1 then mx, my = mx / ml, my / ml end
    -- Stamina drain / recovery (sprinting tires players; jogging/idling recovers)
    local st = p.stamina or 1.0
    local activeSprint = sprint and ml > 0.25 and st > 0.04
    if activeSprint then
        st = math.max(0, st - 0.24 * dt)
    elseif ml > 0.15 then
        st = math.min(1, st + 0.045 * dt)
    else
        st = math.min(1, st + 0.15 * dt)
    end
    p.stamina = st

    local sprintBoost = activeSprint and (1 + M.BALANCE.sprintBonus * clamp(st / 0.30, 0, 1)) or 1
    local fatigue = 0.80 + 0.20 * st
    local diffSpd = (not human) and (self:diffFor(p.team).spd * M.BALANCE.aiSpeed) or 1
    local aiPace, acceleration, turnRate = self:movementTuning(p, human)
    local sp = p.spd * diffSpd * aiPace * sprintBoost * fatigue * ((b.owner == p) and 0.96 or 1)
    local k = math.min(1, dt * acceleration)
    p.vx, p.vy = p.vx + (mx * sp - p.vx) * k, p.vy + (my * sp - p.vy) * k
    if ml > 0.15 and not human then
        local ux, uy = norm(mx, my)
        local fx, fy = p.dirx + (ux - p.dirx) * math.min(1, dt * turnRate),
            p.diry + (uy - p.diry) * math.min(1, dt * turnRate)
        p.dirx, p.diry = norm(fx, fy)
        if p.dirx == 0 and p.diry == 0 then p.dirx, p.diry = ux, uy end
    elseif not human and b.owner ~= p then
        -- Always face the ball when holding position (never turn back on the play!)
        local bx, by = norm(b.x - p.x, b.y - p.y)
        if bx ~= 0 or by ~= 0 then
            local fx, fy = p.dirx + (bx - p.dirx) * math.min(1, dt * 10), p.diry + (by - p.diry) * math.min(1, dt * 10)
            p.dirx, p.diry = norm(fx, fy)
            if p.dirx == 0 and p.diry == 0 then p.dirx, p.diry = bx, by end
        end
    end
    move(self, p, dt)
    p.state = (len(p.vx, p.vy) > 14) and "run" or "idle"
end

function M:separate()
    local ps = self.players
    for i = 1, #ps do
        for j = i + 1, #ps do
            local a, c = ps[i], ps[j]
            if a.state ~= "slide" and c.state ~= "slide" and a.state ~= "dive" and c.state ~= "dive" then
                local dx, dy, d = norm(c.x - a.x, c.y - a.y)
                if d < 15 then
                    if d == 0 then dx, dy = 1, 0 end
                    local push = (15 - d) * 0.5
                    a.x, a.y, c.x, c.y = a.x - dx * push, a.y - dy * push, c.x + dx * push, c.y + dy * push
                end
            end
        end
    end
end

---------------------------------------------------------------- ball & 3D goal/net physics
-- Cylindrical 3D goalpost & crossbar collisions (delegated to game/ball_physics.lua)
local function collideGoalFrame(b)
    return BallPhysics.resolveGoalFrameCollision(b, W, H, GOAL_HALF, GOAL_H, POST_R, BAR_R)
end

local function updateNets(self, dt)
    if not self.net then return end
    for i = 1, 2 do
        local n = self.net[i]
        if math.abs(n.bulge) > 0.01 or math.abs(n.v) > 0.01 then
            local a = -150 * n.bulge - 10.5 * n.v
            n.v = n.v + a * dt
            n.bulge = clamp(n.bulge + n.v * dt, -3, 11)
        else
            n.bulge, n.v = 0, 0
        end
    end
end

local function collideGoalNet(self, b, scorer)
    local leftGoal = (self:atkDir(scorer) < 0)
    local side = leftGoal and 1 or 2
    local net = self.net and self.net[side]
    local y0, y1 = H / 2 - GOAL_HALF + 3, H / 2 + GOAL_HALF - 3
    local xMin, xMax
    if leftGoal then
        xMin, xMax = -GOAL_D + 3, -1
    else
        xMin, xMax = W + 1, W + GOAL_D - 3
    end
    if b.x < xMin then
        local imp = math.abs(b.vx)
        if net and imp > 15 then
            net.v = net.v + clamp(imp * 0.25, 16, 110)
            net.y, net.z = clamp(b.y, y0 + 3, y1 - 3), clamp(b.z, 4, GOAL_H - 4)
        end
        b.x = xMin; b.vx = imp * 0.24; b.vy = b.vy * 0.62; b.vz = b.vz * 0.45
    elseif b.x > xMax then
        local imp = math.abs(b.vx)
        if net and imp > 15 then
            net.v = net.v + clamp(imp * 0.25, 16, 110)
            net.y, net.z = clamp(b.y, y0 + 3, y1 - 3), clamp(b.z, 4, GOAL_H - 4)
        end
        b.x = xMax; b.vx = -imp * 0.24; b.vy = b.vy * 0.62; b.vz = b.vz * 0.45
    end
    if b.y < y0 then
        local imp = math.abs(b.vy)
        if net and imp > 15 then
            net.v = net.v + clamp(imp * 0.16, 10, 65)
            net.y, net.z = y0 + 3, clamp(b.z, 4, GOAL_H - 4)
        end
        b.y = y0; b.vy = imp * 0.25; b.vx = b.vx * 0.65
    elseif b.y > y1 then
        local imp = math.abs(b.vy)
        if net and imp > 15 then
            net.v = net.v + clamp(imp * 0.16, 10, 65)
            net.y, net.z = y1 - 3, clamp(b.z, 4, GOAL_H - 4)
        end
        b.y = y1; b.vy = -imp * 0.25; b.vx = b.vx * 0.65
    end
    if b.z > GOAL_H - 3 then
        local imp = math.abs(b.vz)
        if net and imp > 15 then
            net.v = net.v + clamp(imp * 0.14, 10, 55)
            net.y, net.z = clamp(b.y, y0 + 3, y1 - 3), GOAL_H - 4
        end
        b.z = GOAL_H - 3; b.vz = -imp * 0.18; b.vx = b.vx * 0.7; b.vy = b.vy * 0.7
    end
end

M.CELEBRATIONS = { "celebrate_siuuu", "celebrate_slide", "celebrate_airplane", "celebrate_backflip", "celebrate_cold" }
local CELE_LABELS = {
    celebrate_siuuu    = "SIUUU!",
    celebrate_slide    = "KNEE SLIDE!",
    celebrate_airplane = "AEROPLANE!",
    celebrate_backflip = "BACKFLIP!",
    celebrate_cold     = "ICE COLD!",
}

function M:recordCloseChance(kind, x, y, z, shooter, goalX)
    if self.phase ~= "play" then return end
    -- Prevent duplicate close-chance triggers within 1.2s of the same shot
    if self.lastCloseChance and (self.time - (self.lastCloseChance.t or -99)) < 1.2 then return end
    self.closeChanceSeq = (self.closeChanceSeq or 0) + 1
    local labels = {
        post        = "OFF THE POST!",
        crossbar    = "OFF THE CROSSBAR!",
        narrow_post = "SO CLOSE! JUST WIDE!",
        over_bar    = "SO CLOSE! OVER THE BAR!",
        gk_save     = "WHAT A SAVE!",
    }
    local sName = shooter and shooter.name or "SHOT"
    local tag = labels[kind] or "SO CLOSE!"
    self.lastCloseChance = {
        seq = self.closeChanceSeq,
        kind = kind,
        x = x,
        y = y,
        z = z,
        goalX = goalX or ((x > W / 2) and W or 0),
        shooterName = sName,
        shooterTeam = shooter and shooter.team or 1,
        t = self.time,
        label = (tag .. "  -  " .. sName):upper(),
    }
    if kind == "narrow_post" or kind == "over_bar" or kind == "post" or kind == "crossbar" then
        self:queueAudio("miss", 0.78, { x = x, y = y })
    end
end

function M:scored(team)
    self.goalSequence = (self.goalSequence or 0) + 1
    self.goalClock = self.clock
    self.lastSpecialGoal = self.ball and self.ball.specialShot or nil
    self.score[team] = self.score[team] + 1
    if self.stats[team] then
        self.stats[team].goals = self.stats[team].goals + 1
        self.stats[team].shotsOnTarget = self.stats[team].shotsOnTarget + 1
    end
    local lastT = self.ball.lastTouch
    local isOwnGoal = (lastT ~= nil and lastT.team ~= team)
    local scorer = (not isOwnGoal and lastT and lastT.team == team) and lastT or self:get(team, 10)
    local assister = nil
    if not isOwnGoal and scorer and scorer.lastPasser and scorer.lastPasser ~= scorer
        and scorer.lastPasser.team == team and (self.time - (scorer.lastPassTime or -99)) <= 5.5
        and self.ball.restartKind ~= "penalty" then
        assister = scorer.lastPasser
    end
    if scorer then scorer.lastPasser, scorer.lastPassTime = nil, nil end
    self.goalLog[#self.goalLog + 1] = {
        team = team,
        scorerName = isOwnGoal and (lastT.name .. " (OG)") or scorer.name,
        scorerTeamId = self.teams[team].id,
        assistName = assister and assister.name or nil,
        assistTeamId = assister and self.teams[team].id or nil,
        ownGoal = isOwnGoal,
        minute = self:minute(),
    }
    self:recordEvent("goal", (isOwnGoal and (lastT.name .. " (OG)") or (scorer.name .. " scores")), team, self.ball)
    self.phase, self.phaseT, self.scorer = "goal", 4.2, team
    if team == 1 then self.confettiSeq = (self.confettiSeq or 0) + 1 end
    local sp = (self.ball.lastTouch and self.ball.lastTouch.team == team) and self.ball.lastTouch or self:get(team, 10)
    local style = M.CELEBRATIONS[math.random(#M.CELEBRATIONS)]
    self.scorerPlayer = sp
    self.celeLabel = CELE_LABELS[style] or "GOAL!"
    -- Nearest corner flag on the scoring end!
    local cx = (self:atkDir(team) > 0) and (W - 24) or 24
    local cy = (sp.y < H * 0.5) and 26 or (H - 26)
    self.celeCorner = { x = cx, y = cy }
    self:say("GOAL!  " .. self.celeLabel, 3.8)
    for _, p in ipairs(self.players) do
        p.state, p.t, p.anim, p.vx, p.vy = (p.team == team) and "cele" or "sad", 0, 0, 0, 0
        p.celeRunT, p.celePose = 0, false
        if p == sp then
            p.celeAnim = style
            -- Sprint all the way to the corner flag, then hit the iconic celebration pose!
            p.state = (style == "celebrate_airplane") and "cele" or "run"
            p.celeRunT = (style == "celebrate_slide") and 1.15 or 1.65
            local dx, dy = cx - p.x, cy - p.y
            local d = math.max(1, len(dx, dy))
            p.dirx, p.diry = dx / d, dy / d
        elseif p.team == team then
            local teamStyles = { "celebrate", "celebrate_siuuu", "celebrate_cold", "celebrate_airplane" }
            p.celeAnim = teamStyles[(p.slot % #teamStyles) + 1]
            p.dirx, p.diry = 0, 1
        else
            p.celeAnim = nil
        end
    end
    self.ball.owner, self.ball.powerShot = nil, false
end

function M:updateBall(dt)
    updateNets(self, dt)
    local b = self.ball
    local o = b.owner
    if not o and b.releaseBy then
        b.releaseAge = (b.releaseAge or 0) + dt
        if b.releaseAge > 0.45 then b.releaseBy, b.releaseAge = nil, nil end
    elseif o and o ~= b.releaseBy then
        b.releaseBy, b.releaseAge = nil, nil
    end
    b.hitFrame = nil
    if o then
        if b.passTarget and b.passTarget ~= o then b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil end
        local tx, ty = o.x + o.dirx * 8, o.y + o.diry * 6
        if o.role == "GK" and o.keeperHands then tx, ty = o.x + o.dirx * 7, o.y end
        local k = math.min(1, dt * 16)
        b.x, b.y = b.x + (tx - b.x) * k, b.y + (ty - b.y) * k
        b.z = 0
        b.vx, b.vy, b.vz, b.spin = o.vx, o.vy, 0, 0
        b.rot = (b.rot or 0) + len(o.vx, o.vy) * dt * 0.16
        if b.handForbiddenTeam and o.team ~= b.handForbiddenTeam then b.handForbiddenTeam = nil end
        b.lastTouch = o
        if o.role ~= "GK" and o.gain > 0.5 then
            for _, q in ipairs(self.players) do
                if q.team ~= o.team and q.state ~= "stun" and q.state ~= "dive" and q.noPickup <= 0
                    and dist(q, b) < 10 and rand() < dt * (0.45 + 0.15 * q.def) then
                    b.owner, b.lastTouch, q.gain, o.noPickup = q, q, 0, 0.5
                    break
                end
            end
        end
        return
    end

    local sp0 = math.max(len(b.vx, b.vy), math.abs(b.vz))
    local steps = math.max(1, math.min(32, math.ceil(sp0 * dt / 1.5)))
    local sdt = dt / steps

    for _ = 1, steps do
        if b.spinnerCurve and self.phase == "play" then
            -- Continuous deterministic banana-curve physics (real position, velocity, height & extreme spin!)
            local sc = b.spinnerCurve
            sc.t = math.min(sc.dur, sc.t + sdt)
            local u = sc.t / sc.dur
            local om = 1 - u
            local nx = om * om * sc.x0 + 2 * om * u * sc.x1 + u * u * sc.x2
            local ny = om * om * sc.y0 + 2 * om * u * sc.y1 + u * u * sc.y2
            -- Graceful lofted arc that dips cleanly into the top corner (z2)
            local nz = om * om * sc.z0 + 2 * om * u * sc.peakZ + u * u * sc.z2
            local invDt = (sdt > 0) and (1 / sdt) or 60
            b.vx, b.vy, b.vz = (nx - b.x) * invDt, (ny - b.y) * invDt, (nz - b.z) * invDt
            b.x, b.y, b.z = nx, ny, nz
            b.rot = (b.rot or 0) + (sc.dir or 1) * 26 * sdt
            local goalX = self:oppGoalX(b.powerKickTeam or 1)
            if u >= 1 or (goalX == W and b.x >= W) or (goalX == 0 and b.x <= 0) then
                b.spinnerCurve = nil
                self:scored(b.powerKickTeam or 1)
                break
            end
        else
            BallPhysics.applyMagnusCurve(b, sdt)
            local bouncedHard, bounceVol = BallPhysics.stepMotionAndBounce(
                b, sdt, (self.envPhys and self.envPhys.ballBounce) or 1
            )
            if bouncedHard and self.phase == "play" then
                self:queueAudio("bounce", bounceVol, b)
            end
            BallPhysics.applyDrag(b, sdt, M.BALANCE, (self.envPhys and self.envPhys.ballDrag) or 1)

            if self.phase == "play" then
                if not b.powerKickGoal then collideGoalFrame(b) end
                if (b.hitFrame == "post" or b.hitFrame == "crossbar") and len(b.vx, b.vy) > 130 then
                    self:recordCloseChance(b.hitFrame, b.x, b.y, b.z, b.lastTouch, (b.x > W / 2) and W or 0)
                end
                if b.powerKickGoal then
                    local goalX = self:oppGoalX(b.powerKickTeam or 1)
                    if (goalX == W and b.x >= W) or (goalX == 0 and b.x <= 0) then
                        self:scored(b.powerKickTeam or 1)
                        break
                    end
                end
                local inMouth = math.abs(b.y - H / 2) < GOAL_HALF
                local leftDefTeam = (self:atkDir(1) > 0) and 1 or 2
                local rightDefTeam = 3 - leftDefTeam
                if b.x < 0 then
                    if inMouth and b.z < GOAL_H then
                        if b.indirectTaker and not b.indirectTouched then
                            b.indirectTaker = nil
                            self:say("INDIRECT FK - NO GOAL!", 1.8)
                            self:startSetPiece("goalkick", leftDefTeam, 36, H / 2)
                            return
                        end
                        self:scored(rightDefTeam); break
                    end
                    -- Intelligent close-chance detection on narrow miss outside post or just over crossbar!
                    local shotSpd = len(b.vx, b.vy)
                    local isCloseMiss, cause = false, "clearance"
                    local postHit = (b.hitFrame == "post" or b.hitFrame == "crossbar")
                        or (self.lastCloseChance and (self.lastCloseChance.kind == "post" or self.lastCloseChance.kind == "crossbar")
                            and (self.time - (self.lastCloseChance.t or -99)) <= 1.5)
                    if b.lastTouch and self:oppGoalX(b.lastTouch.team) == 0 then
                        local yOff = math.abs(b.y - H / 2)
                        if postHit then
                            isCloseMiss, cause = true, "post_out"
                        elseif shotSpd > 175 and yOff >= GOAL_HALF and yOff <= GOAL_HALF + 22 and b.z <= GOAL_H + 12 then
                            self:recordCloseChance("narrow_post", 0, b.y, b.z, b.lastTouch, 0)
                            isCloseMiss, cause = true, "close_miss"
                        elseif shotSpd > 175 and inMouth and b.z >= GOAL_H and b.z <= GOAL_H + 16 then
                            self:recordCloseChance("over_bar", 0, b.y, b.z, b.lastTouch, 0)
                            isCloseMiss, cause = true, "over_bar"
                        elseif inMouth and b.z >= GOAL_H then
                            cause = "over_bar"
                        elseif shotSpd > 120 then
                            cause = "shot_wide"
                        end
                    elseif b.lastTouch and b.lastTouch.role == "GK" then
                        cause = "save_rebound"
                        if postHit then isCloseMiss = true end
                    elseif postHit then
                        isCloseMiss, cause = true, "post_out"
                    end
                    if b.lastTouch and b.lastTouch.team == leftDefTeam then
                        self:beginOutOfPlay("corner", rightDefTeam, 2, (b.y < H / 2) and 2 or (H - 2), {
                            cause = cause, isCloseMiss = isCloseMiss, actor = b.lastTouch,
                        })
                    else
                        self:beginOutOfPlay("goalkick", leftDefTeam, 36, (b.y < H / 2) and (H / 2 - 38) or (H / 2 + 38),
                            {
                                cause = cause, isCloseMiss = isCloseMiss, actor = b.lastTouch,
                            })
                    end
                    return
                elseif b.x > W then
                    if inMouth and b.z < GOAL_H then
                        if b.indirectTaker and not b.indirectTouched then
                            b.indirectTaker = nil
                            self:say("INDIRECT FK - NO GOAL!", 1.8)
                            self:startSetPiece("goalkick", rightDefTeam, W - 36, H / 2)
                            return
                        end
                        self:scored(leftDefTeam); break
                    end
                    local shotSpd = len(b.vx, b.vy)
                    local isCloseMiss, cause = false, "clearance"
                    local postHit = (b.hitFrame == "post" or b.hitFrame == "crossbar")
                        or (self.lastCloseChance and (self.lastCloseChance.kind == "post" or self.lastCloseChance.kind == "crossbar")
                            and (self.time - (self.lastCloseChance.t or -99)) <= 1.5)
                    if b.lastTouch and self:oppGoalX(b.lastTouch.team) == W then
                        local yOff = math.abs(b.y - H / 2)
                        if postHit then
                            isCloseMiss, cause = true, "post_out"
                        elseif shotSpd > 175 and yOff >= GOAL_HALF and yOff <= GOAL_HALF + 22 and b.z <= GOAL_H + 12 then
                            self:recordCloseChance("narrow_post", W, b.y, b.z, b.lastTouch, W)
                            isCloseMiss, cause = true, "close_miss"
                        elseif shotSpd > 175 and inMouth and b.z >= GOAL_H and b.z <= GOAL_H + 16 then
                            self:recordCloseChance("over_bar", W, b.y, b.z, b.lastTouch, W)
                            isCloseMiss, cause = true, "over_bar"
                        elseif inMouth and b.z >= GOAL_H then
                            cause = "over_bar"
                        elseif shotSpd > 120 then
                            cause = "shot_wide"
                        end
                    elseif b.lastTouch and b.lastTouch.role == "GK" then
                        cause = "save_rebound"
                        if postHit then isCloseMiss = true end
                    elseif postHit then
                        isCloseMiss, cause = true, "post_out"
                    end
                    if b.lastTouch and b.lastTouch.team == rightDefTeam then
                        self:beginOutOfPlay("corner", leftDefTeam, W - 2, (b.y < H / 2) and 2 or (H - 2), {
                            cause = cause, isCloseMiss = isCloseMiss, actor = b.lastTouch,
                        })
                    else
                        self:beginOutOfPlay("goalkick", rightDefTeam, W - 36, (b.y < H / 2) and (H / 2 - 38) or
                            (H / 2 + 38), {
                                cause = cause, isCloseMiss = isCloseMiss, actor = b.lastTouch,
                            })
                    end
                    return
                end
                if b.y < 0 or b.y > H then
                    local team = b.lastTouch and (3 - b.lastTouch.team) or 1
                    local spd = len(b.vx, b.vy)
                    local cause = (spd > 210) and "clearance" or "touchline"
                    self:beginOutOfPlay("throw", team, clamp(b.x, 24, W - 24), (b.y < 0) and 0 or H, {
                        cause = cause, actor = b.lastTouch,
                    })
                    return
                end
            elseif self.phase == "goal" then
                collideGoalNet(self, b, self.scorer)
            end
        end
    end

    if self.phase == "play" and not b.owner and not b.powerShot then
        for _, g in ipairs(self.players) do
            local speed = len(b.vx, b.vy)
            local diving = g.state == "dive"
            local handForbidden = (b.handForbiddenTeam == g.team)
                or (b.passFrom and b.passFrom.team == g.team)
                or (b.restartKind == "throw" and b.lastTouch and b.lastTouch.team == g.team)
            local slowLob = (b.vz or 0) < 0 and speed < 255
            local reachZ = diving and 44 or (slowLob and 36 or 30)
            local reachD = diving and 12 or (slowLob and 12.5 or 7.5)
            if g.role == "GK" and not b.owner and g.noPickup <= 0 and b.z <= reachZ and g.state ~= "stun" and g.state ~= "frozen"
                and inOwnBox(self, g, b.x, b.y)
                and dist(g, b) < reachD then
                local wasShot = b.lastTouch and b.lastTouch.team ~= g.team and speed > 120
                if wasShot then
                    self.stats[g.team].saves = self.stats[g.team].saves + 1
                    self.stats[g.team].shotsOnTarget = self.stats[g.team].shotsOnTarget + 1
                    self:recordEvent("save", g.name .. " save", g.team, g)
                    local ownGX = self:ownGoalX(g.team)
                    if speed > 265 and len(g.x - ownGX, g.y - H / 2) < 92 then
                        self:recordCloseChance("gk_save", b.x, b.y, b.z, b.lastTouch, ownGX)
                    end
                end
                local catchLimit = diving and (150 + g.def * 10) or (185 + g.def * 10)
                if not handForbidden and speed < catchLimit then
                    self:recordCompletedPass(b.passFrom, g)
                    self:queueAudio("keeper_catch", 0.7, g)
                    b.owner, b.lastTouch, b.passFrom, b.offsidePlayers = g, g, nil, nil
                    b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil
                    b.restartKind = nil
                    g.keeperHands, g.gain, g.hold = true, 0, 0
                else
                    self:queueAudio("keeper_punch", 0.75, g)
                    local side = (b.y < H / 2) and -1 or 1
                    b.lastTouch, b.passFrom, b.offsidePlayers = g, nil, nil
                    b.reboundT = 1.4 -- live rebound window so attackers pounce & defenders clear!
                    b.vx, b.vy, b.vz = -b.vx * 0.48, b.vy * 0.58 + side * 95, math.max(35, b.vz * 0.35 + 45)
                    g.noPickup = 0.35
                end
                break
            end
        end
        if not b.owner then
            local best, bd
            local bSpd = len(b.vx, b.vy)
            local target = b.passTarget
            local targetDist = target and not target.dismissed and dist(target, b) or nil
            local trapR = (bSpd > 300) and DEF_BODY_R or 12
            local intendedTrap = clamp(18 - (b.throughPower or 0) * 9, 8, 18)
            if targetDist and b.z < 16 and targetDist < intendedTrap then best, bd = target, targetDist end
            for _, p in ipairs(self.players) do
                if p.role ~= "GK" and p.noPickup <= 0 and p.state ~= "stun" and p.state ~= "kick" and p.state ~= "frozen" then
                    local d = dist(p, b)
                    -- True 3D defender block/collision on fast free kicks & shots (NEVER hits balls flying above DEF_HEAD_H!)
                    if (b.restartKind == "freekick" or bSpd > 310) and b.lastTouch and b.lastTouch.team ~= p.team then
                        if b.z <= DEF_HEAD_H and d <= DEF_BODY_R then
                            -- Genuine physical block/deflection off defender's body/head!
                            b.lastTouch, b.passFrom, b.restartKind = p, nil, nil
                            if b.indirectTaker and p ~= b.indirectTaker then b.indirectTouched = true end
                            b.vx = -b.vx * 0.34 + (rand() - 0.5) * 70
                            b.vy = b.vy * 0.45 + (rand() - 0.5) * 95
                            b.vz = math.max(25, b.vz * 0.35 + 35)
                            p.noPickup = 0.32
                            self:queueAudio("kick", 0.55, p)
                            best = nil
                            break
                        end
                    else
                        if b.z >= 10 and b.z <= 26 and d < 15 and not (self.humans > 0 and p.team == 1 and p == self.ctrl) then
                            local attacking = math.abs(self:oppGoalX(p.team) - p.x) < 230
                            if attacking and p.role == "FWD" and rand() < 0.65 then
                                if self:performVolley(p, 0.58 + rand() * 0.28) then break end
                            end
                        end
                        -- AI Headers & Bicycle Kicks on reachable crosses/lobs (never snatching fast >305px/s shots!)
                        if b.z >= 14 and b.z <= 40 and bSpd < 305 and d < 15 and not (self.humans > 0 and p.team == 1 and p == self.ctrl) then
                            local attacking = math.abs(self:oppGoalX(p.team) - p.x) < 270
                            local action = (attacking and (p.role == "FWD" or p.role == "MID")) and "ai" or "clear"
                            if self:performHeader(p, action, nil, true) then break end
                        end
                        local intended = p == target
                        if b.z < 16 and d < (intended and intendedTrap or trapR) and (not bd or d < bd - (intended and 0 or 5)) then
                            best, bd = p, d
                        end
                    end
                end
            end
            if best then
                -- Real Offside Whistle: if an offside-flagged teammate touches the pass -> OFFSIDE indirect free kick!
                if b.offsidePlayers and b.offsidePlayers[best] then
                    b.offsidePlayers = nil
                    self.stats[best.team].offsides = self.stats[best.team].offsides + 1
                    self:recordEvent("offside", best.name .. " offside", best.team)
                    self:startSetPiece("freekick", 3 - best.team, clamp(best.x, 42, W - 42), clamp(best.y, 32, H - 32),
                        "OFFSIDE!")
                    return
                end
                b.offsidePlayers = nil
                -- Count completed pass when a teammate of the passer controls the ball!
                self:recordCompletedPass(b.passFrom, best)
                if b.handForbiddenTeam and best.team ~= b.handForbiddenTeam then b.handForbiddenTeam = nil end
                b.restartKind = nil
                b.lastTouch, b.passFrom = best, nil
                if b.indirectTaker and best ~= b.indirectTaker then b.indirectTouched = true end
                if best ~= b.releaseBy then b.releaseBy, b.releaseAge = nil, nil end
                if best == b.passTarget or len(b.vx, b.vy) <= 340 then
                    self:queueAudio("control", 0.42, best)
                    b.owner, best.gain = best, 0
                    best.firstTouchT = 0.24
                    b.vx, b.vy, b.vz, b.z = 0, 0, 0, 0
                    b.throughPower = nil
                    b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil
                else
                    b.vx, b.vy = b.vx * 0.4, b.vy * 0.4; best.noPickup = 0.25
                end
            end
        end
    end
end

---------------------------------------------------------------- control + main loop
function M:selectControlled(input, dt)
    local b, cur = self.ball, self.ctrl
    self.lockT = math.max(0, self.lockT - dt)
    if cur and cur.dismissed then cur, self.ctrl = nil, nil end
    -- Confirmed GK catch -> switch user control to GK until ball is distributed!
    if b.owner and b.owner.team == 1 and b.owner.role == "GK" and b.owner.keeperHands then
        self.ctrl = b.owner
        return
    end
    if b.owner and b.owner.team == 1 and b.owner.role ~= "GK" then
        self.ctrl = b.owner; return
    end
    local best, bd
    for slot = 2, TEAM_SIZE do
        local p = self:get(1, slot)
        if not p.dismissed then
            local d = dist(p, b)
            if not bd or d < bd then best, bd = p, d end
        end
    end
    if input.switch then
        local o, od
        for slot = 2, TEAM_SIZE do
            local p = self:get(1, slot)
            if p ~= cur and not p.dismissed then
                local d = dist(p, b); if not od or d < od then o, od = p, d end
            end
        end
        if o then self.ctrl, self.lockT = o, 1.0 end
        return
    end
    if self.lockT > 0 and cur and cur.role ~= "GK" then return end
    if not cur or cur.role == "GK" or dist(cur, b) > bd + 18 then self.ctrl = best end
end

-- Strict anti-clump chaser assignment:
-- Human team: if human is near the ball (<130px), 0 AI teammates chase; otherwise max 1 AI presser!
-- CPU team: max 1 primary presser (+ 1 wide cover defender in gegenpress/own half), NEVER 3-4 players clumping!
function M:computeChasers()
    for team = 1, 2 do
        local tac = self:tacticOf(team)
        if self.humans > 0 and team == 1 and self.ctrl and dist(self.ctrl, self.ball) < 130 then
            self.chasers[1] = {}
        else
            local cand = {}
            for slot = 2, TEAM_SIZE do
                local p = self:get(team, slot)
                if not p.dismissed and not (self.humans > 0 and p == self.ctrl) and p.state ~= "stun" then
                    cand[#cand + 1] = { p = p, d = dist(p, self.ball) }
                end
            end
            table.sort(cand, function(a, b) return a.d < b.d end)
            local want = (self.humans > 0 and team == 1) and 1 or ((tac.pressers >= 3) and 2 or 1)
            local list = {}
            local first = cand[1] and cand[1].p or nil
            local incumbent = self.chasers[team] and self.chasers[team][1]
            if first and incumbent and not incumbent.dismissed and incumbent.state ~= "frozen" and incumbent.state ~= "stun" then
                for _, candidate in ipairs(cand) do
                    if candidate.p == incumbent and candidate.d <= cand[1].d + 28 then
                        first = incumbent; break
                    end
                end
            end
            if first then list[#list + 1] = first end
            for i = 1, math.min(want, #cand) do
                if #list < want and cand[i].p ~= first and (i == 1 or cand[i].d <= 180) then
                    list[#list + 1] = cand[i].p
                end
            end
            self.chasers[team] = list
        end
    end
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

local SHOOTOUT_ORDER = { 10, 9, 11, 8, 7, 6, 5, 4, 3, 2, 1 }

function M:startShootout()
    self.phase = "shootout"
    self.swapEnds = false
    self.shootout = {
        round = 1,
        turn = 1,
        scores = { 0, 0 },
        kicks = { 0, 0 },
        history = { {}, {} },
        state = "aim",
        t = 0,
        aimY = 0,
        aimZ = 0.45,
        power = 0,
        gkReactT = 0,
        gkDived = false,
        winner = nil,
        taker = nil,
        gk = nil,
        lastOutcome = nil,
    }
    self:setupShootoutKick()
    self:say("PENALTY SHOOTOUT!", 2.2)
    self:queueAudio("whistle", 0.85)
end

function M:setupShootoutKick()
    local so = self.shootout
    local atkTeam = so.turn
    local defTeam = 3 - atkTeam
    local idx = (so.kicks[atkTeam] % #SHOOTOUT_ORDER) + 1
    local taker = self:get(atkTeam, SHOOTOUT_ORDER[idx])
    local gk = self:get(defTeam, 1)
    so.taker, so.gk = taker, gk
    so.state, so.t, so.aimY, so.aimZ, so.power = "aim", 0, 0, 0.45, 0
    so.gkReactT, so.gkDived, so.lastOutcome = 0, false, nil

    -- Position taker at right penalty spot, GK on goal line, everyone else at center circle
    for _, p in ipairs(self.players) do
        p.vx, p.vy, p.state, p.t, p.charge, p.passCharge, p.keeperHands = 0, 0, "idle", 0, 0, 0, false
        if p == taker then
            p.x, p.y, p.dirx, p.diry = W - 118, H / 2, 1, 0
        elseif p == gk then
            p.x, p.y, p.dirx, p.diry = W - 12, H / 2, -1, 0
        else
            local side = (p.team == 1) and -1 or 1
            p.x = W / 2 + side * (24 + (p.slot % 5) * 14)
            p.y = H / 2 - 50 + (p.slot * 9)
            p.dirx, p.diry = 1, 0
        end
    end
    local b = self.ball
    b.x, b.y, b.z, b.vx, b.vy, b.vz, b.owner, b.spin, b.arc = W - 110, H / 2, 0, 0, 0, 0, nil, 0, nil
    self.ctrl = (self.humans > 0 and atkTeam == 1) and taker or ((self.humans > 0 and defTeam == 1) and gk or nil)
end

function M:shootoutStrike(aimY, aimZ, power)
    local so = self.shootout
    if not so or so.state ~= "aim" then return end
    local taker, b = so.taker, self.ball
    power = clamp(power or 0.65, 0.25, 1.0)
    aimY = clamp(aimY or 0, -1, 1)
    aimZ = clamp(aimZ or 0.45, 0.12, 1.0)
    -- Over-powered strikes risk missing wide or blazing over the crossbar!
    local overErr = (power > 0.88) and ((power - 0.88) * 2.2) or 0
    local skillErr = math.max(0.04, 0.14 - 0.018 * (taker.sht or 2.5)) + overErr
    local targetY = H / 2 + aimY * (GOAL_HALF - 4) + (rand() - 0.5) * 32 * skillErr
    local dx, dy = norm(W - b.x, targetY - b.y)
    local speed = (340 + 210 * power) * (0.90 + 0.04 * (taker.sht or 2.5))
    local vz = 20 + aimZ * 105 + overErr * 95
    b.vx, b.vy, b.vz = dx * speed, dy * speed, vz
    b.lastTouch = taker
    taker.state, taker.t, taker.kickAnim = "kick", 0, "kick"
    so.state, so.t, so.gkReactT, so.gkDived = "flight", 0, 0, false
    self:queueAudio("kick", 0.82, taker)
end

local function checkShootoutWinner(so)
    local s1, s2 = so.scores[1], so.scores[2]
    local k1, k2 = so.kicks[1], so.kicks[2]
    if k1 <= 5 and k2 <= 5 then
        local rem1, rem2 = 5 - k1, 5 - k2
        if s1 > s2 + rem2 then return 1 end
        if s2 > s1 + rem1 then return 2 end
        if k1 == 5 and k2 == 5 and s1 ~= s2 then return (s1 > s2) and 1 or 2 end
    elseif k1 == k2 and s1 ~= s2 then
        return (s1 > s2) and 1 or 2 -- Sudden death decided!
    end
    return nil
end

function M:updateShootout(dt, input)
    local so = self.shootout
    if not so then return end
    so.t = so.t + dt
    local taker, gk, b = so.taker, so.gk, self.ball
    for _, p in ipairs(self.players) do p.anim = p.anim + dt end

    if so.state == "aim" then
        local humanKicks = (self.humans > 0 and so.turn == 1)
        if humanKicks then
            local mx, my = input.mx or 0, input.my or 0
            so.aimY = clamp(so.aimY + my * dt * 1.9, -1, 1)
            so.aimZ = clamp(so.aimZ + mx * dt * 1.4, 0.15, 1.0)
            if input.shootDown or input.passDown then
                so.power = math.min(1, so.power + dt / 0.72)
            end
            if (input.shootUp and so.power > 0) or (input.passUp and so.power > 0) or input.pass or so.t > 7.5 then
                self:shootoutStrike(so.aimY, so.aimZ, so.power > 0 and so.power or 0.62)
            end
        else
            -- Human GK can pre-aim dive direction while AI steps up
            if self.humans > 0 and so.turn == 2 then
                local my = input.my or 0
                if math.abs(my) > 0.2 then so.humanGkDir = (my > 0) and 1 or -1 end
            end
            if so.t >= 0.95 then
                local df = self:diffFor(so.turn)
                local edge = 0.55 + rand() * 0.42
                local side = (rand() < 0.5) and -1 or 1
                local pwr = clamp(0.55 + rand() * 0.36 * (2 - df.shotErr * 0.5), 0.45, 0.96)
                self:shootoutStrike(side * edge, 0.30 + rand() * 0.45, pwr)
            end
        end
    elseif so.state == "flight" then
        -- Advance ball physics & goal frame collision
        local sp0 = math.max(len(b.vx, b.vy), math.abs(b.vz))
        local steps = math.max(1, math.min(24, math.ceil(sp0 * dt / 2)))
        local sdt = dt / steps
        local outcome = nil

        -- GK dive reaction (AI GK reacts ONLY after kick with realistic delay — never reads aim beforehand!)
        if not so.gkDived then
            if self.humans > 0 and so.turn == 2 then
                local my = input.my or 0
                local trigger = input.shootPressed or input.passPressed or input.lob or
                    (math.abs(my) > 0.35 and so.t > 0.06)
                if trigger then
                    local dir = (math.abs(my) > 0.2) and ((my > 0) and 1 or -1) or (so.humanGkDir or 0)
                    if dir ~= 0 then
                        gk.state, gk.t, gk.ddy, gk.diveSpeed = "dive", 0, dir, 175
                        so.gkDived = true
                    end
                end
            else
                local df = self:diffFor(3 - so.turn)
                local delay = clamp(df.react * 0.72, 0.08, 0.22)
                if so.t >= delay and b.vx > 20 then
                    local tArr = (gk.x - b.x) / b.vx
                    local predY = b.y + b.vy * clamp(tArr, 0.05, 0.45)
                    -- Imperfect read so well-placed penalties beat the keeper!
                    local readY = (rand() < (0.58 + (df.iq or 0.9) * 0.16)) and predY or
                        (H / 2 + ((rand() < 0.5) and -34 or 34))
                    local dir = (readY > gk.y + 6) and 1 or ((readY < gk.y - 6) and -1 or 0)
                    if dir ~= 0 then
                        gk.state, gk.t, gk.ddy, gk.diveSpeed = "dive", 0, dir, 155 + (gk.def or 2.5) * 10
                    end
                    so.gkDived = true
                end
            end
        end

        if gk.state == "dive" then
            gk.t = gk.t + dt
            local k = math.max(0, 1 - gk.t / 0.45)
            gk.y = clamp(gk.y + gk.ddy * (gk.diveSpeed or 165) * k * dt, H / 2 - GOAL_HALF - 10, H / 2 + GOAL_HALF + 10)
        end

        for _ = 1, steps do
            b.x, b.y, b.z = b.x + b.vx * sdt, b.y + b.vy * sdt, math.max(0, b.z + b.vz * sdt)
            b.vz = b.vz - 560 * sdt
            collideGoalFrame(b)
            if b.x >= W then
                if math.abs(b.y - H / 2) < GOAL_HALF and b.z < GOAL_H then outcome = "goal" else outcome = "miss" end
                break
            end
            if dist(gk, b) < 13 and b.z <= 34 and b.vx > 0 then
                b.vx, b.vy, b.vz = -b.vx * 0.45, b.vy * 0.6 + (rand() - 0.5) * 90, 45
                outcome = "save"
                self:queueAudio("keeper_punch", 0.8, gk)
                break
            end
        end
        if not outcome and (so.t > 1.35 or b.vx < -10 or len(b.vx, b.vy) < 35) then outcome = "miss" end

        if outcome then
            local atkTeam = so.turn
            so.kicks[atkTeam] = so.kicks[atkTeam] + 1
            local scored = (outcome == "goal")
            if scored then
                so.scores[atkTeam] = so.scores[atkTeam] + 1
                self:queueAudio("goal", 0.9)
            end
            so.history[atkTeam][#so.history[atkTeam] + 1] = scored and "O" or "X"
            so.lastOutcome = outcome
            so.state, so.t = "result", 0
            self:say(scored and "GOAL!" or (outcome == "save" and "SAVED!" or "MISSED!"), 1.2)
        end
    elseif so.state == "result" then
        if so.t >= 1.25 then
            local w = checkShootoutWinner(so)
            if w then
                so.winner = w
                self.phase = "over"
                self:say(self.teams[w].short .. " WIN ON PENS!", 99)
                self:queueAudio("whistle", 0.95)
            else
                so.turn = 3 - so.turn
                if so.turn == 1 then so.round = so.round + 1 end
                self:setupShootoutKick()
            end
        end
    end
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

function M:update(dt, input)
    input = input or {}
    self.time = self.time + dt
    for _, p in ipairs(self.players) do p.cardT = math.max(0, (p.cardT or 0) - dt) end
    if self.banner then
        self.banner.t = self.banner.t - dt; if self.banner.t <= 0 then self.banner = nil end
    end
    local ph = self.phase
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
        if self.humans > 0 then
            self:selectControlled(input, dt)
            -- Human powerup activation (disabled when powerupsEnabled is false)
            if input.ability then self:activateAbility() end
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
        for _, p in ipairs(self.players) do self:updatePlayer(p, dt, input) end
        self:separate()
        for _, p in ipairs(self.players) do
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
        self:updateSetPiece(dt, input)
    else
        local sp = self.scorerPlayer
        local corner = self.celeCorner
        for _, p in ipairs(self.players) do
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

return M
