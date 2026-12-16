-- ai/controllers/match_ai.lua — Per-frame AI controller for every non-human player and the keepers. Decides; acts only via Match action methods.
-- Part of the Match class: install(M) adds these methods to Match (see src/gameplay/match/match.lua).

local AI = require("src.ai.core.player_ai")
local Attr = require("src.gameplay.players.attributes.attributes")
local Str = require("src.ai.core.strengths")
local Skills = require("src.gameplay.players.skills.skill_moves")
local Shooting = require("src.gameplay.ball.shooting")
local Pitch = require("src.gameplay.match.pitch")
local W, H, GOAL_HALF, GOAL_H, PEN_W, PEN_HALF, TEAM_SIZE = Pitch.W, Pitch.H, Pitch.GOAL_HALF, Pitch.GOAL_H, Pitch.PEN_W, Pitch.PEN_HALF, Pitch.TEAM_SIZE
local inOwnBox = Pitch.inOwnBox
local Vec = require("src.physics.vectors.vector2d")
local clamp = require("src.physics.interpolation.interpolation").clamp
local len = Vec.length
local norm = Vec.normalize
local dist = Vec.distance
local rand = math.random

local MatchAi = {}

function MatchAi.install(M)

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
        if not mate.dismissed and mate.team == p.team and mate ~= p and mate.role ~= "GK" then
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
    if (p.team == 1 and self.gkRush) or (p.team == 2 and self.gkRush2) then
        local leftG = (self:atkDir(1) > 0)
        local tx = leftG and clamp(b.x, 14, PEN_W - 8) or clamp(b.x, W - PEN_W + 8, W - 14)
        local ty = clamp(b.y, H / 2 - PEN_HALF + 10, H / 2 + PEN_HALF - 10)
        local dx, dy = norm(tx - p.x, ty - p.y)
        return dx, dy, true
    end

    -- Smart angle-narrowing base line inside the 6-yard area
    local dGoal = len(b.x - own, b.y - H / 2)
    local standDist = clamp(16 + (1 - clamp(dGoal / 280, 0, 1)) * 14, 16, 30)
    local kp = Attr.keeperProfile(p)
    -- 1v1: a lone attacker in range -> come out to narrow the angle (depth from gkOneOnOne).
    local o = b.owner
    if o and o.team ~= p.team and dGoal < 150 and self:isOneOnOne(o) then
        standDist = standDist + kp.rushDepth * (1 - dGoal / 150)
    end
    local gxl = own + atk * standDist
    local ty = H / 2 + (b.y - H / 2) * kp.angleMul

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
                local delay = math.max(0.06, df.react - Attr.keeperProfile(p).reactBonus) * M.BALANCE.keeperReaction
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
        if p ~= b.lastTouch and p.state ~= "stun" and not self:isCtrl(p) then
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
        self.aiAttackPlan        = self.aiAttackPlan or {}
        self.aiPlanTimer         = self.aiPlanTimer or { 0, 0 }
        self.aiPlanTimer[p.team] = (self.aiPlanTimer[p.team] or 0) - dt
        if self.aiPlanTimer[p.team] <= 0 then
            -- Plan weights come from the players on the pitch (aerial target man -> crosses,
            -- long-range shooter -> long_range, dribbler -> dribble, passing midfield -> combos).
            local weights, who, best = Str.planWeights(self, p.team)
            local pick = Str.pickPlan(weights, self.aiAttackPlan[p.team], rand)
            self.aiAttackPlan[p.team] = pick
            local star = who[pick]
            Str.record(self, p, "PLAN " .. pick, star and { { star.name, math.floor((best[pick] or 0) * 100) } } or {},
                weights[pick])
            self.aiPlanTimer[p.team] = 5.5 + rand() * 4.5
        end
        local plan = self.aiAttackPlan[p.team]
        local dg = len(gx - p.x, H / 2 - p.y)
        local near, nd = self:nearestEnemy(p)

        -- A. LONG-RANGE SCREAMERS (when plan == "long_range" or skilled MID/FWD has space outside box)
        local lr = Str.longRange(p) -- 0 ordinary .. 1 elite long-range shooter
        if (plan == "long_range" or (p.role == "MID" and rand() < 0.20 + lr * 0.45))
            and p.role ~= "DEF" and dg >= 185 and dg <= 315 and math.abs(p.y - H / 2) < 135
            and (not nd or nd > 30) and p.aiT <= 0
            and rand() < dt * (plan == "long_range" and 2.6 or 0.7) * (0.45 + lr * 1.1) then
            local a = Attr.attrsOf(p)
            local mode = (rand() < Shooting.curveSuitability(self, p, dg, nd) * 0.75) and "curve" or nil
            Str.record(self, p, "LONG_SHOT", { { "longShots", a.longShots }, { "shotPower", a.shooting }, { "curve", a.curve } }, lr)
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
                    ((rand() < Shooting.curveSuitability(self, p, dg, nd) * 0.55) and "curve" or nil)
                local pwr = (dg < 165) and (0.52 + rand() * 0.30) or (0.64 + rand() * 0.32)
                self:shootBall(p, pwr, true, aiMode)
            end
            return 0, 0
        end

        -- B. CROSSES & HEADERS: wide in final third -> lofted aerial cross into box runners!
        local crossZoneX = (plan == "cross_header") and 295 or 235
        local crossZoneY = (plan == "cross_header") and 105 or 130
        if math.abs(gx - p.x) < crossZoneX and math.abs(p.y - H / 2) > crossZoneY and p.aiT <= 0
            and rand() < dt * (plan == "cross_header" and 4.2 or 2.8) * (0.6 + Str.crosser(p) * 0.8) then
            Str.record(self, p, "CROSS", { { "crossing", Attr.attrsOf(p).crossing } }, Str.crosser(p))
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
        -- Individual tendency: elite dribblers take men on more, poor ones release it sooner.
        passMult = passMult * (1.25 - Str.takeOn(p) * 0.55)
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
        if not p.aiWhy or p.aiWhy.action ~= "DRIBBLE" then
            local a = Attr.attrsOf(p)
            Str.record(self, p, "DRIBBLE", { { "dribbling", a.dribbling }, { "oneOnOne", a.oneOnOne } }, Str.takeOn(p))
        end
        -- Take the man on with a skill move when a defender closes in front (dribblers more often)
        if near and nd < 36 and p.aiSkillT <= 0 and (near.x - p.x) * atk > -4
            and rand() < dt * (0.6 + 2.2 * Str.takeOn(p)) * (plan == "dribble" and 1.6 or 1) then
            p.aiSkillT = 1.6
            local lateral = (near.y - p.y) * atk                  -- >0: defender on our right side
            local pick = (math.abs(gx - p.x) > 500 and rand() < 0.3) and { -atk, 0 }      -- drag back far from goal
                or (rand() < 0.5 and { atk, lateral > 0 and -0.8 or 0.8 })              -- feint away from him
                or { atk, 0 }                                                            -- step over
            local r = not Skills.blocked(self, p) and Skills.choose(self, p, pick[1], pick[2])
            if r and Skills.start(self, p, r.id, r.side, "ai", r.zone, r.pool) then return 0, 0 end
        end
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

    -- Training Ground drill roles (always nil in real matches): a scripted forward run, or holding a
    -- support spot while the team has the ball so the drill keeps its shape.
    if p.trainingRun then
        local dx, dy, d = norm(p.trainingRun.x - p.x, p.trainingRun.y - p.y)
        if d > 10 then return dx, dy, true end
        p.trainingRun = nil
    end
    if p.trainingAnchor and teamHasBall then
        local dx, dy, d = norm(p.trainingAnchor.x - p.x, p.trainingAnchor.y - p.y)
        if d > 12 then return dx, dy, false end
        return 0, 0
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


-- AI teams consider their equipped powers a few times per second (rate set by difficulty).
-- Decision only: execution is match:usePower, the same path human input takes.
function M:aiPowers(dt)
    if not self.powers or self.phase ~= "play" then return end
    local C = require("src.gameplay.abilities.powers.catalog")
    local skill = C.AI_SKILL[self.difficulty] or C.AI_SKILL.normal
    self.powerAiT = self.powerAiT or { 0, 0 }
    self.powerAiDebug = self.powerAiDebug or {}
    for team = 1, 2 do
        if team > self.humans and #self.powers[team] > 0 then
            self.powerAiT[team] = self.powerAiT[team] - dt
            if self.powerAiT[team] <= 0 then
                self.powerAiT[team] = skill.think
                local persona = self.powerPersona and self.powerPersona[team]
                local id, dbg = AI.choosePower(self, team, self.difficulty, persona)
                self.powerAiDebug[team] = { choice = id, candidates = dbg, minute = self:minute() }
                if id then
                    self:specNote(team, "ai", "AI decides " .. id)
                    self:usePower(team, id)
                end
            end
        end
    end
end
end

return MatchAi
