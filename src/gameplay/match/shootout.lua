-- gameplay/match/shootout.lua — Penalty shoot-out: order, kicks, scoring and winner.
-- Part of the Match class: install(M) adds these methods to Match (see src/gameplay/match/match.lua).

local Attr = require("src.gameplay.players.attributes.attributes")
local Pitch = require("src.gameplay.match.pitch")
local W, H, GOAL_HALF, GOAL_H = Pitch.W, Pitch.H, Pitch.GOAL_HALF, Pitch.GOAL_H
local Vec = require("src.physics.vectors.vector2d")
local clamp = require("src.physics.interpolation.interpolation").clamp
local len = Vec.length
local norm = Vec.normalize
local dist = Vec.distance
local rand = math.random
local BallUpdate = require("src.gameplay.ball.ball_update")

local Shootout = {}

function Shootout.install(M)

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
    for _, p in ipairs(self:onPitch()) do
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
                        gk.state, gk.t, gk.ddy, gk.diveSpeed = "dive", 0, dir, 155 + Attr.keeperProfile(gk).diveSpeedBonus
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
            BallUpdate.collideGoalFrame(b)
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

end

return Shootout
