-- gameplay/ball/pass_targeting.lua — Choosing who a pass goes to for human players (assisted aim) and pressure checks.
-- Part of the Match class: install(M) adds these methods to Match (see src/gameplay/match/match.lua).

local Pitch = require("src.gameplay.match.pitch")
local W, H = Pitch.W, Pitch.H
local Vec = require("src.physics.vectors.vector2d")
local clamp = require("src.physics.interpolation.interpolation").clamp
local len = Vec.length
local norm = Vec.normalize
local dist = Vec.distance

local PassTargeting = {}

function PassTargeting.install(M)

---------------------------------------------------------------- helpers
function M:nearestEnemy(p)
    local best, bd
    for _, q in ipairs(self.players) do
        if not q.dismissed and q.team ~= p.team then
            local d = dist(p, q)
            if not bd or d < bd then best, bd = q, d end
        end
    end
    return best, bd or 999
end

-- True when no outfield opponent is between this attacker and the goal he attacks.
function M:isOneOnOne(p)
    local gx = self:oppGoalX(p.team)
    for _, q in ipairs(self.players) do
        if q.team ~= p.team and q.role ~= "GK" and not q.dismissed
            and math.abs(gx - q.x) < math.abs(gx - p.x) and math.abs(q.y - p.y) < 60 then
            return false
        end
    end
    return true
end

function M:bestPassTarget(p, ahead, maxDist)
    local best, bs
    local atk = self:atkDir(p.team)
    local lim = maxDist or 380
    for _, q in ipairs(self.players) do
        if not q.dismissed and q.team == p.team and q ~= p and q.role ~= "GK" and q.state ~= "stun" then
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
        if not q.dismissed and q.team == p.team and q ~= p and q.role ~= "GK" and q.state ~= "stun" then
            local fwd = (q.x - p.x) * atk
            local d = dist(p, q)
            local roomAhead = math.abs(gx - q.x)
            if fwd > 25 and d > 58 and d < 270 + power * 260 and roomAhead > 85 then
                local runT = clamp(0.20 + power * 0.42, 0.20, 0.62)
                local leadX = clamp(q.x + atk * (34 + power * 68) + q.vx * runT, 40, W - 40)
                local leadY = clamp(q.y + q.vy * runT, 32, H - 32)
                local space, lane = 999, 999
                for _, e in ipairs(self.players) do
                    if not e.dismissed and e.team ~= p.team and e.role ~= "GK" then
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
        if not q.dismissed and q.team == p.team and q ~= p and (q.role == "FWD" or q.role == "MID") and q.state ~= "stun" then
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
        if not q.dismissed and q.team == p.team and q ~= p and q.role ~= "GK" and q.state ~= "stun" then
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

end

return PassTargeting
