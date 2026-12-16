-- gameplay/ball/ball_update.lua — Per-frame ball update: possession, physics step, goal frame + net collisions, goals and celebrations.
-- Part of the Match class: install(M) adds these methods to Match (see src/gameplay/match/match.lua).

local Attr = require("src.gameplay.players.attributes.attributes")
local Skills = require("src.gameplay.players.skills.skill_moves")
local BallPhysics = require("src.physics.ball.ball_physics")
local Pitch = require("src.gameplay.match.pitch")
local W, H, GOAL_HALF, GOAL_H, GOAL_D, POST_R, BAR_R, DEF_HEAD_H, DEF_BODY_R = Pitch.W, Pitch.H, Pitch.GOAL_HALF, Pitch.GOAL_H, Pitch.GOAL_D, Pitch.POST_R, Pitch.BAR_R, Pitch.DEF_HEAD_H, Pitch.DEF_BODY_R
local inOwnBox = Pitch.inOwnBox
local Vec = require("src.physics.vectors.vector2d")
local clamp = require("src.physics.interpolation.interpolation").clamp
local len = Vec.length
local dist = Vec.distance
local rand = math.random

local BallUpdate = {}

function BallUpdate.install(M)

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
    if self.powers and not isOwnGoal then self:noteShotOnTarget(team) end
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
    for _, p in ipairs(self:onPitch()) do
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

-- What an AI player should do with a ball at head height: "ai" (header at goal), "clear", "pass" (+target),
-- or nil = let it drop and control it.
function M:aiHeaderChoice(p)
    local b = self.ball
    local gx = self:oppGoalX(p.team)
    local shotRange = p.role ~= "DEF" and math.abs(gx - p.x) < 200 and math.abs(p.y - H / 2) < GOAL_HALF + 90
    if shotRange then return "ai" end
    if b.lastTouch and b.lastTouch.team == p.team then return nil end
    if math.abs(self:ownGoalX(p.team) - p.x) < W / 2 then return "clear" end
    local atk, best, bd = self:atkDir(p.team), nil, nil
    for _, q in ipairs(self.players) do
        if q.team == p.team and q ~= p and not q.dismissed and q.role ~= "GK" and (q.x - p.x) * atk > -20 then
            local dq = dist(p, q)
            if dq < 300 and (not bd or dq < bd) then best, bd = q, dq end
        end
    end
    return "pass", best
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
        b.spinnerCurve = nil   -- a touched curve shot is over (catch, block, pickup)
        if b.passTarget and b.passTarget ~= o then b.passTarget, b.passTargetX, b.passTargetY = nil, nil, nil end
        local tx, ty = o.x + o.dirx * 8, o.y + o.diry * 6
        if o.role == "GK" and o.keeperHands then tx, ty = o.x + o.dirx * 7, o.y end
        if o.skill and o.state == "skill" then tx, ty = Skills.anchor(o) end
        local k = math.min(1, dt * 16)
        b.x, b.y = b.x + (tx - b.x) * k, b.y + (ty - b.y) * k
        b.z = 0
        b.vx, b.vy, b.vz, b.spin = o.vx, o.vy, 0, 0
        b.rot = (b.rot or 0) + len(o.vx, o.vy) * dt * 0.16
        if b.handForbiddenTeam and o.team ~= b.handForbiddenTeam then b.handForbiddenTeam = nil end
        b.lastTouch = o
        if o.role ~= "GK" and o.gain > 0.5 then
            for _, q in ipairs(self.players) do
                if not q.dismissed and q.team ~= o.team and q.state ~= "stun" and q.state ~= "dive" and q.noPickup <= 0
                    and dist(q, b) < 10 and rand() < dt * (0.45 + 0.15 * q.def) * Skills.stealMul(o, q) then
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
            if sc.releaseU and u >= sc.releaseU then
                b.spinnerCurve = nil   -- saveable curve (Phantom Curve): real physics, keeper and frame from here
            elseif u >= 1 or (goalX == W and b.x >= W) or (goalX == 0 and b.x <= 0) then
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

    local loadoutShot = b.specialShot == "power" and not b.powerKickGoal   -- loadout power shots are saveable
    if self.phase == "play" and not b.owner and (not b.powerShot or loadoutShot) then
        for _, g in ipairs(self.players) do
            local speed = len(b.vx, b.vy)
            local diving = g.state == "dive"
            local handForbidden = (b.handForbiddenTeam == g.team)
                or (b.passFrom and b.passFrom.team == g.team)
                or (b.restartKind == "throw" and b.lastTouch and b.lastTouch.team == g.team)
            local slowLob = (b.vz or 0) < 0 and speed < 255
            local reachZ = diving and 44 or (slowLob and 36 or 30)
            local reachD = diving and 12 or (slowLob and 12.5 or 7.5)
            if not g.dismissed and g.role == "GK" and not b.owner and g.noPickup <= 0 and b.z <= reachZ and g.state ~= "stun" and g.state ~= "frozen"
                and inOwnBox(self, g, b.x, b.y)
                and dist(g, b) < reachD then
                local wasShot = b.lastTouch and b.lastTouch.team ~= g.team and speed > 120
                if wasShot then
                    self.stats[g.team].saves = self.stats[g.team].saves + 1
                    self.stats[g.team].shotsOnTarget = self.stats[g.team].shotsOnTarget + 1
                    if self.powers then self:noteShotOnTarget(b.lastTouch.team) end
                    self:recordEvent("save", g.name .. " save", g.team, g)
                    local ownGX = self:ownGoalX(g.team)
                    if speed > 265 and len(g.x - ownGX, g.y - H / 2) < 92 then
                        self:recordCloseChance("gk_save", b.x, b.y, b.z, b.lastTouch, ownGX)
                    end
                end
                local catchLimit = (diving and 150 or 185) + Attr.keeperProfile(g).catchBonus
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
                if not p.dismissed and p.role ~= "GK" and p.noPickup <= 0 and p.state ~= "stun" and p.state ~= "kick" and p.state ~= "frozen" then
                    local d = dist(p, b)
                    -- True 3D defender block/collision on fast free kicks & shots (NEVER hits balls flying above DEF_HEAD_H!)
                    if (b.restartKind == "freekick" or bSpd > 310) and b.lastTouch and b.lastTouch.team ~= p.team then
                        -- Distance to the ball's path this frame (not just its end point) so fast
                        -- shots cannot tunnel between shoulder-to-shoulder wall players.
                        local sx, sy = b.vx * dt, b.vy * dt
                        local s2 = sx * sx + sy * sy
                        local u = (s2 > 0) and clamp(((p.x - b.x + sx) * sx + (p.y - b.y + sy) * sy) / s2, 0, 1) or 1
                        local segD = len(p.x - (b.x - sx + sx * u), p.y - (b.y - sy + sy * u))
                        if b.z <= DEF_HEAD_H and segD <= DEF_BODY_R * Attr.blockMul(p) then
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
                        if b.z >= 10 and b.z <= 26 and d < 15 and not self:isCtrl(p) then
                            local attacking = math.abs(self:oppGoalX(p.team) - p.x) < 230
                            if attacking and p.role == "FWD" and rand() < 0.65 then
                                if self:performVolley(p, 0.58 + rand() * 0.28) then break end
                            end
                        end
                        -- AI Headers & Bicycle Kicks on reachable crosses/lobs (never snatching fast >305px/s shots!)
                        -- A header must have a reason: shot in range, clearance in own half, or a header pass.
                        -- A team-mate's lob outside shooting range is let down and controlled (no header).
                        if b.z >= 14 and b.z <= 40 and bSpd < 305 and d < 15 and not self:isCtrl(p) then
                            local action, target = self:aiHeaderChoice(p)
                            if action and self:performHeader(p, action, target, true) then break end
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

BallUpdate.collideGoalFrame = collideGoalFrame
end

return BallUpdate
