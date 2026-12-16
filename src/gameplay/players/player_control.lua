-- gameplay/players/player_control.lua — Which player the human controls (auto-switch) and who chases the ball.
-- Part of the Match class: install(M) adds these methods to Match (see src/gameplay/match/match.lua).

local Str = require("src.ai.core.strengths")
local Pitch = require("src.gameplay.match.pitch")
local W, TEAM_SIZE = Pitch.W, Pitch.TEAM_SIZE
local Vec = require("src.physics.vectors.vector2d")
local dist = Vec.distance

local PlayerControl = {}

function PlayerControl.install(M)

---------------------------------------------------------------- control + main loop
function M:selectControlled(input, dt, team)
    team = team or 1
    local lk = (team == 1) and "lockT" or "lockT2"
    local b, cur = self.ball, self:ctrlOf(team)
    self[lk] = math.max(0, (self[lk] or 0) - dt)
    if cur and cur.dismissed then cur = nil; self:setCtrl(team, nil) end
    -- Confirmed GK catch -> switch user control to GK until ball is distributed!
    if b.owner and b.owner.team == team and b.owner.role == "GK" and b.owner.keeperHands then
        self:setCtrl(team, b.owner)
        return
    end
    if b.owner and b.owner.team == team and b.owner.role ~= "GK" then
        self:setCtrl(team, b.owner); return
    end
    local best, bd
    for slot = 2, TEAM_SIZE do
        local p = self:get(team, slot)
        if not p.dismissed then
            local d = dist(p, b)
            if not bd or d < bd then best, bd = p, d end
        end
    end
    if input.switch then
        local o, od
        for slot = 2, TEAM_SIZE do
            local p = self:get(team, slot)
            if p ~= cur and not p.dismissed then
                local d = dist(p, b); if not od or d < od then o, od = p, d end
            end
        end
        if o then self:setCtrl(team, o); self[lk] = 1.0 end
        return
    end
    if self[lk] > 0 and cur and cur.role ~= "GK" then return end
    if not cur or cur.role == "GK" or dist(cur, b) > bd + 18 then self:setCtrl(team, best) end
end

-- Strict anti-clump chaser assignment:
-- Human team: if human is near the ball (<130px), 0 AI teammates chase; otherwise max 1 AI presser!
-- CPU team: max 1 primary presser (+ 1 wide cover defender in gegenpress/own half), NEVER 3-4 players clumping!
function M:computeChasers()
    for team = 1, 2 do
        local tac = self:tacticOf(team)
        if self:isHumanTeam(team) and self:ctrlOf(team) and dist(self:ctrlOf(team), self.ball) < 130 then
            self.chasers[team] = {}
        else
            local cand = {}
            for slot = 2, TEAM_SIZE do
                local p = self:get(team, slot)
                if not p.dismissed and not self:isCtrl(p) and p.state ~= "stun" then
                    local d = dist(p, self.ball)
                    -- High ball: the better header of the ball "counts as" up to 30px closer.
                    if (self.ball.z or 0) > 14 and not self.ball.owner then
                        local own = math.abs(self:ownGoalX(team) - self.ball.x) < W / 2
                        d = d - 30 * (own and Str.aerialDefence(p) or Str.aerial(p))
                    end
                    cand[#cand + 1] = { p = p, d = d }
                end
            end
            table.sort(cand, function(a, b) return a.d < b.d end)
            local want = self:isHumanTeam(team) and 1 or ((tac.pressers >= 3) and 2 or 1)
            local list = {}
            local first = cand[1] and cand[1].p or nil
            local incumbent = self.chasers[team] and self.chasers[team][1]
            if first and incumbent and not incumbent.dismissed and incumbent.state ~= "frozen" and incumbent.state ~= "stun" then
                for _, candidate in ipairs(cand) do
                    if candidate.p == incumbent and candidate.d <= cand[1].d + 28 then
                        first = incumbent; break
                    end
                end
            end
            if first then list[#list + 1] = first end
            for i = 1, math.min(want, #cand) do
                if #list < want and cand[i].p ~= first and (i == 1 or cand[i].d <= 180) then
                    list[#list + 1] = cand[i].p
                end
            end
            self.chasers[team] = list
        end
    end
end

end

return PlayerControl
