-- gameplay/match/set_pieces.lua — Free kicks, corners, throw-ins, goal kicks, penalties: setup, aiming and execution.
-- Part of the Match class: install(M) adds these methods to Match (see src/gameplay/match/match.lua).

local AI = require("src.ai.core.player_ai")
local BallPhysics = require("src.physics.ball.ball_physics")
local Pitch = require("src.gameplay.match.pitch")
local W, H, GOAL_HALF, PEN_W, PEN_HALF, DEF_HEAD_H, DEF_BODY_R, TEAM_SIZE = Pitch.W, Pitch.H, Pitch.GOAL_HALF, Pitch.PEN_W, Pitch.PEN_HALF, Pitch.DEF_HEAD_H, Pitch.DEF_BODY_R, Pitch.TEAM_SIZE
local Vec = require("src.physics.vectors.vector2d")
local clamp = require("src.physics.interpolation.interpolation").clamp
local len = Vec.length
local norm = Vec.normalize
local dist = Vec.distance
local rand = math.random
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local Roll = require("src.physics.ball.ground_roll")

local SetPieces = {}

function SetPieces.install(M)
local function groundPassSpeed(distance) return Roll.speedFor(distance) * M.BALANCE.groundPass end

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
    for _, p in ipairs(self:onPitch()) do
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
            if not p.dismissed and p.team ~= team and p.role ~= "GK" then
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
        for _, p in ipairs(self:onPitch()) do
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
            if not p.dismissed and p.team ~= team and p.role ~= "GK" and dist(p, { x = sx, y = sy }) < 105 then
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
            if not p.dismissed and p ~= taker and p ~= gk then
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
    if self:isHumanTeam(team) then
        self:setCtrl(team, taker)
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
    if self:isHumanTeam(taker.team) and taker.role == "GK" then
        self:setCtrl(taker.team, nil)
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
                    if not e.dismissed and e.team ~= sp.team and e.role ~= "GK" then space = math.min(space, len(e.x - tx, e.y - ty)) end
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
                local acc = BallPhysics.magnusAccel(spin, s)   -- same force as the live ball
                vx = vx + perpX * acc * dt
                vy = vy + perpY * acc * dt
            end
        end
        spin = spin * math.max(0, 1 - BallPhysics.SPIN_DECAY_RATE * dt)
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

    local isHuman = self:isHumanTeam(sp.team)
    if isHuman then
        local taker = sp.taker
        self:setCtrl(sp.team, taker)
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

end

return SetPieces
