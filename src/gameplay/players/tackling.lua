-- gameplay/players/tackling.lua — Slide and standing tackles and the tackle duel.
-- Part of the Match class: install(M) adds these methods to Match (see src/gameplay/match/match.lua).

local rand = math.random

local Tackling = {}

function Tackling.install(M)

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
    if self.powers then self:noteTackle(p) end
    self:queueAudio("tackle", 0.8, p)
end

end

return Tackling
