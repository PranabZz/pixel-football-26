-- gameplay/abilities/abilities.lua — Power-ups (Power Shot, Spinner Shot, Freezer) and team specials (Tiki-Taka, Time Warp): availability + activation.
-- Part of the Match class: install(M) adds these methods to Match (see src/gameplay/match/match.lua).

local Pitch = require("src.gameplay.match.pitch")
local W, H, GOAL_HALF, GOAL_H, TEAM_SIZE = Pitch.W, Pitch.H, Pitch.GOAL_HALF, Pitch.GOAL_H, Pitch.TEAM_SIZE
local Vec = require("src.physics.vectors.vector2d")
local clamp = require("src.physics.interpolation.interpolation").clamp
local norm = Vec.normalize
local rand = math.random

local Abilities = {}

function Abilities.install(M)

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

function M:canUseAbility()
    return self.phase == "play" and not self.abilityUsed and self.selectedAbility ~= nil
end

-- Why the selected ability cannot fire right now (nil = it would fire). Pure check, no side effects.
-- Returns reason, on-pitch message, message duration. Shared by activateAbility and the presentation
-- cinematic (which plays before activation), so both always agree.
function M:abilityBlocked()
    if not self:canUseAbility() then return "ABILITY UNAVAILABLE" end
    local ab, p = self.selectedAbility, self.ball.owner
    if (ab == "power_kick" or ab == "power_shot") and self:powerSlot(1, "power_shot") then
        local why = self:powerBlocked(1, "power_shot")   -- loadout power: levels, cooldown, uses
        return why, why, 1.6
    end
    if ab == "power_kick" or ab == "power_shot" or ab == "spinner_shot" then
        if not p or p.team ~= 1 or p.role == "GK" or p.dismissed then
            return "KEEP POSSESSION TO USE", "KEEP POSSESSION TO USE", 1.5
        end
        if ab ~= "spinner_shot" and self.powerKickPasses < 5 then
            return "FIVE COMPLETED PASSES REQUIRED", ("POWER SHOT: %d/5 PASSES"):format(self.powerKickPasses), 1.8
        end
    elseif ab ~= "freezer" then
        return "UNKNOWN ABILITY"
    end
    return nil
end

function M:activateAbility()
    local why, msg, dur = self:abilityBlocked()
    if why then
        if msg then self:say(msg, dur) end
        return false, why
    end
    local p = self.ball.owner
    local slot = self:powerSlot(1, "power_shot")
    if slot and (self.selectedAbility == "power_kick" or self.selectedAbility == "power_shot") then
        local ok, why = self:usePower(1, "power_shot")
        if ok and slot.def.maxUses and slot.uses >= slot.def.maxUses then self.abilityUsed = true end
        return ok, why
    elseif self.selectedAbility == "power_kick" or self.selectedAbility == "power_shot" then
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
            if not q.dismissed and q.team == 2 then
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
    for _, p in ipairs(self:onPitch()) do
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
    for _, p in ipairs(self:onPitch()) do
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

end

return Abilities
