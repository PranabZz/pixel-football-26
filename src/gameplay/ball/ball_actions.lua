-- gameplay/ball/ball_actions.lua — Every way a player plays the ball: kicks, passes, lobs, shots, headers, volleys, crosses, keeper distribution.
-- Part of the Match class: install(M) adds these methods to Match (see src/gameplay/match/match.lua).

local AI = require("src.ai.core.player_ai")
local Attr = require("src.gameplay.players.attributes.attributes")
local Str = require("src.ai.core.strengths")
local Offside = require("src.gameplay.rules.offside.offside")
local Shooting = require("src.gameplay.ball.shooting")
local Pitch = require("src.gameplay.match.pitch")
local W, H, GOAL_HALF, PEN_W, PEN_HALF, TEAM_SIZE = Pitch.W, Pitch.H, Pitch.GOAL_HALF, Pitch.PEN_W, Pitch.PEN_HALF, Pitch.TEAM_SIZE
local Vec = require("src.physics.vectors.vector2d")
local clamp = require("src.physics.interpolation.interpolation").clamp
local len = Vec.length
local norm = Vec.normalize
local dist = Vec.distance
local rand = math.random
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local Roll = require("src.physics.ball.ground_roll")

local BallActions = {}

function BallActions.install(M)
local function groundPassSpeed(distance) return Roll.speedFor(distance) * M.BALANCE.groundPass end

-- Shared aerial eligibility evaluator (used by live human input, AI & Dev Lab Aerial Tester!)
function M:evaluateAerial(p, action)
    local b = self.ball
    if not p then return { eligible = false, reason = "no player" } end
    if p.role == "GK" then return { eligible = false, reason = "GK uses catch/punch" } end
    if p.state == "header" or p.state == "bicycle" or p.state == "stun" or p.state == "frozen" then
        return { eligible = false, reason = "busy (" .. tostring(p.state) .. ")" }
    end
    if b.owner then return { eligible = false, reason = "ball owned" } end
    local defending = math.abs(self:oppGoalX(p.team) - p.x) > W / 2
    local reachBonus, headErr, headPower, canBicycle, bicycleChance = Attr.aerialProfile(p, defending)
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
    local isHuman = self:isCtrl(p)
    -- Human in valid bicycle zone gets reliable execution; AI rolls attribute-weighted bicycleChance!
    local bicycle = (ev.kind == "bicycle") and (isHuman or rand() < math.max(0.55, ev.bicycleChance or 0.55))
    local dx, dy, power, vz
    local isShot = (action == "shoot" or (action == "ai" and attacking))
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
        -- Defensive clearance header: decisive, high, upfield and back towards the middle (not into touch)
        dx, dy = norm(self:atkDir(p.team), (rand() - 0.5) * 0.5 + (H / 2 - p.y) / H * 0.9)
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
    local errScale = (self:isCtrl(p) and 0.90 or df.shotErr)
    local volStat = (p.attrs and p.attrs.volleys) or (50 + p.sht * 8)
    local spread = clamp(0.28 - (volStat - 37) * 0.0038 + heightPen * 0.14, 0.05, 0.36) * (0.7 + power * 0.5) * errScale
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
                -- Aim for the best header of the ball, not just the nearest striker.
                local sc = (230 - dxGoal) + (q.role == "FWD" and 65 or 20) + Str.aerial(q) * 110
                    - AI.laneRisk(self, p, q.x, q.y) * 90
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
    -- Crossing attribute: delivery direction error and weight.
    local cErr, cWeight = Attr.crossProfile(p)
    local cAng = atan2(dy, dx) + (rand() - 0.5) * cErr * 2
    dx, dy = math.cos(cAng), math.sin(cAng)
    d = d * cWeight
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
    if self:isHumanTeam(p.team) and self:ctrlOf(p.team) == p then
        local bestOut, bd
        for slot = 2, TEAM_SIZE do
            local q = self:get(p.team, slot)
            if q and not q.dismissed then
                local d = dist(q, self.ball)
                if not bd or d < bd then bestOut, bd = q, d end
            end
        end
        if bestOut then self:setCtrl(p.team, bestOut) end
    end
    return true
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
    local lob = not forceGround and d > 210
    local pErr, pWeight = Attr.passProfile(p, false, pressured, lob)
    local pAng = atan2(dy, dx) + (rand() - 0.5) * pErr * (pressured and 0.55 or 0.18)
    dx, dy = math.cos(pAng), math.sin(pAng)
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

BallActions.launch = launch
BallActions.applyAerialContact = applyAerialContact
end

return BallActions
