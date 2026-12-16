-- gameplay/match/restarts.lua — Kick-offs and the out-of-play sequence (ball out, players reset) before a restart.
-- Part of the Match class: install(M) adds these methods to Match (see src/gameplay/match/match.lua).

local Pitch = require("src.gameplay.match.pitch")
local W, H, GOAL_D = Pitch.W, Pitch.H, Pitch.GOAL_D
local Vec = require("src.physics.vectors.vector2d")
local clamp = require("src.physics.interpolation.interpolation").clamp
local len = Vec.length
local norm = Vec.normalize
local dist = Vec.distance

local Restarts = {}

function Restarts.install(M)

function M:resetKickoff(team)
    for _, p in ipairs(self:onPitch()) do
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
    if self.humans > 1 then self.ctrl2 = self:get(2, 10) end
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
    if self:isHumanTeam(team) then self:setCtrl(team, kicker) end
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
    local wantsReplay = (opts.wantsReplay or opts.isCloseMiss or recentCC) and true or false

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
        victim = opts.victim,
        severity = opts.severity,
        timer = 0,
        minDuration = opts.minDuration or (wantsReplay and 2.25 or 2.05), -- >= 2.0s for balls out; fouls use Pacing
        wantsReplay = wantsReplay,
        replayHandled = false,
        replayWaitT = 0,
    }
    -- Trigger immediate crowd reaction on missed shots / close chances
    if isMiss then
        self:queueAudio("miss", 0.74, b)
    end
    -- Pick nearest throw-in / corner approach player for natural movement during the reaction window
    if opts.cause == "foul" and opts.victim then
        local v, ap = opts.victim, {}
        for _, p in ipairs(self.players) do
            if p.team == v.team and p ~= v and p.role ~= "GK" and not p.dismissed and dist(p, v) < 170 then
                ap[#ap + 1] = p
            end
        end
        table.sort(ap, function(a, c) return dist(a, v) < dist(c, v) end)
        self.outOfPlay.appeal = { ap[1], ap[2] }
    elseif restartKind == "throw" or restartKind == "corner" then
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

-- Foul reactions: victim stays down, offender stops and faces him, the nearest two team-mates of the
-- victim walk over to appeal, everyone else slows to a stop. Positions only; no ball, no AI.
local function settle(p, dt)
    local k = math.max(0, 1 - 6 * dt)
    p.vx, p.vy = p.vx * k, p.vy * k
    p.x = clamp(p.x + p.vx * dt, 14, W - 14)
    p.y = clamp(p.y + p.vy * dt, 14, H - 14)
end
local function foulReaction(oop, p, dt)
    local vic, off = oop.victim, oop.actor
    if p == vic then
        settle(p, dt); p.state = "stun"
    elseif p == off then
        settle(p, dt); p.state = "idle"
        if vic then p.dirx, p.diry = norm(vic.x - p.x, vic.y - p.y) end
    elseif vic and off and not off.dismissed and p.team == vic.team and p.role ~= "GK" and oop.appeal
        and (p == oop.appeal[1] or p == oop.appeal[2]) then
        local side = (p == oop.appeal[1]) and 1 or -1
        movePlayerToward(p, off.x + side * 18, off.y + side * 10, 70, dt)
        if p.state == "idle" then p.dirx, p.diry = norm(off.x - p.x, off.y - p.y) end
    else
        settle(p, dt)
        if math.abs(p.vx) + math.abs(p.vy) < 20 then p.state = "idle" end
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
            if oop.cause == "foul" then
                foulReaction(oop, p, dt)
            elseif isMiss and p == oop.actor then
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

end

return Restarts
