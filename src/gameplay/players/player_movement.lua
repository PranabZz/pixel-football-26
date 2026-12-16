-- gameplay/players/player_movement.lua — Per-frame player update: state machine, human input handling, movement and separation.
-- Part of the Match class: install(M) adds these methods to Match (see src/gameplay/match/match.lua).

local Attr = require("src.gameplay.players.attributes.attributes")
local Skills = require("src.gameplay.players.skills.skill_moves")
local Pitch = require("src.gameplay.match.pitch")
local W, H, GOAL_HALF, PEN_W, PEN_HALF = Pitch.W, Pitch.H, Pitch.GOAL_HALF, Pitch.PEN_W, Pitch.PEN_HALF
local Vec = require("src.physics.vectors.vector2d")
local clamp = require("src.physics.interpolation.interpolation").clamp
local len = Vec.length
local norm = Vec.normalize
local dist = Vec.distance
local rand = math.random
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local BallActions = require("src.gameplay.ball.ball_actions")

local PlayerMovement = {}

function PlayerMovement.install(M)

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
    p.skillCool = math.max(0, (p.skillCool or 0) - dt)
    p.beatenT = math.max(0, (p.beatenT or 0) - dt)
    p.aiSkillT = math.max(0, (p.aiSkillT or 0) - dt)
    if p.skill and p.state ~= "skill" then p.skill = nil end -- a restart reset the state mid-move
    if (p.wallHoldT or 0) > 0 then
        p.wallHoldT = math.max(0, p.wallHoldT - dt)
        p.vx, p.vy, p.state = 0, 0, "idle"
        return
    end
    p.slideCool = p.slideCool - dt
    if p.slowT then p.slowT = p.slowT - dt; if p.slowT <= 0 then p.slowT, p.slowMul = nil, nil end end
    if b.owner == p then p.gain = p.gain + dt else p.gain = 0 end

    if p.state == "frozen" then
        p.vx, p.vy = 0, 0; return
    elseif p.state == "skill" then
        Skills.update(self, p, dt)
        move(self, p, dt)
        return
    elseif p.state == "header" or p.state == "bicycle" then
        p.t = p.t + dt
        -- Smooth jump/landing deceleration (no sliding or teleporting)
        local damp = math.max(0, 1 - 5.5 * dt)
        p.vx, p.vy = p.vx * damp, p.vy * damp
        move(self, p, dt)
        -- Synchronized ball contact at the exact animation peak frame!
        if p.aerialStrike and not p.aerialStrike.struck and p.t >= p.aerialStrike.contactT then
            BallActions.applyAerialContact(self, p, p.aerialStrike)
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
                if self.powers then self:noteTackle(p) end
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
            if b.owner == p or (not b.owner and dist(p, b) < 18) then BallActions.launch(self, p, p.kick) end
        end
        if p.t >= 0.42 * M.BALANCE.recovery then p.state, p.t = "idle", 0 end
        return
    end

    local mx, my, sprint = 0, 0, false
    local gkHoldingHuman = (self:isHumanTeam(p.team) and p.role == "GK" and b.owner == p and p.keeperHands)
    local human = (self:isCtrl(p) and (p.role ~= "GK" or gkHoldingHuman))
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
        -- Skill move (any device sends input.skillDir; Skills decides the move and whether it is allowed)
        if input.skillDir then
            local why = Skills.blocked(self, p)
            local r, none = nil, nil
            if not why then r, none = Skills.choose(self, p, input.skillDir[1] or 0, input.skillDir[2] or 0) end
            if r and Skills.start(self, p, r.id, r.side, input.skillDevice, r.zone, r.pool) then return end
            if not r then
                Skills.log(self, { kind = "rejected", id = "-", reason = why or none, device = input.skillDevice, player = p })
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
        if (p.beatenT or 0) > 0 then mx, my, sprint = mx * 0.3, my * 0.3, false end -- wrong-footed by a skill move
    end

    local ml = len(mx, my)
    if ml > 1 then mx, my = mx / ml, my / ml end
    -- Stamina drain / recovery (sprinting tires players; jogging/idling recovers)
    local st = p.stamina or 1.0
    local activeSprint = sprint and ml > 0.25 and st > 0.04
    local accelMul, drainMul = Attr.movement(p)
    if activeSprint then
        st = math.max(0, st - 0.24 * drainMul * dt)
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
    local sp = p.spd * diffSpd * aiPace * sprintBoost * fatigue * ((b.owner == p) and 0.96 or 1) * (p.slowMul or 1)
    local k = math.min(1, dt * acceleration * accelMul)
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
            if not a.dismissed and not c.dismissed
                and a.state ~= "slide" and c.state ~= "slide" and a.state ~= "dive" and c.state ~= "dive" then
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

end

return PlayerMovement
