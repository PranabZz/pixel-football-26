-- gameplay/match/substitutions.lua — Substitution windows, queue, limits and the instant swap at a stoppage.
-- Part of the Match class: install(M) adds these methods to Match (see src/gameplay/match/match.lua).

local SubsAI = require("src.ai.core.subs_ai")
local Pitch = require("src.gameplay.match.pitch")
local W, H, TEAM_SIZE = Pitch.W, Pitch.H, Pitch.TEAM_SIZE
local clamp = require("src.physics.interpolation.interpolation").clamp

local Substitutions = {}

function Substitutions.install(M)

function M:subsLeft(team)
    return 3 - (self.substitutionsUsed[team] or 0) - #(self.subQueue and self.subQueue[team] or {})
end

function M:substitutionWindow()
    return self.phase ~= "play" and self.phase ~= "intro" and self.phase ~= "over" and self.phase ~= "tikitaka"
end

function M:makeSubstitution(team, outSlot, benchIndex, force)
    if team ~= 1 and team ~= 2 then return false, "Invalid team" end
    if not force and not self:substitutionWindow() then return false, "Wait for a stoppage" end
    if (self.substitutionsUsed[team] or 0) >= 3 then return false, "No substitutions remaining" end
    local outgoing, incoming = self:get(team, outSlot), self.bench[team] and self.bench[team][benchIndex]
    if not outgoing or outgoing.dismissed then return false, "Player is unavailable" end
    if not incoming then return false, "Select a bench player" end
    local index
    for i, p in ipairs(self.players) do
        if p == outgoing then
            index = i; break
        end
    end
    if not index then return false, "Player is unavailable" end
    incoming.team, incoming.slot, incoming.role = team, outSlot, outgoing.role
    -- Made at a stoppage: the sub simply takes the outgoing player's spot (no walk-on/walk-off sequence;
    -- only red cards keep a visible walk-off). The restart then positions him like everyone else.
    incoming.x, incoming.y = clamp(outgoing.x, 8, W - 8), clamp(outgoing.y, 8, H - 8)
    incoming.dirx, incoming.diry = outgoing.dirx or 1, outgoing.diry or 0
    self.subEvents[#self.subEvents + 1] = { team = team, out = outgoing, inn = incoming, t = self.time }
    if #self.subEvents > 6 then table.remove(self.subEvents, 1) end   -- headless sims never drain the queue
    incoming.vx, incoming.vy, incoming.state, incoming.t = 0, 0, "idle", 0
    incoming.runTarget, incoming.stunT, incoming.noPickup = nil, 0, 0
    incoming.charge, incoming.passCharge, incoming.throughCharge = 0, 0, 0
    incoming.dismissed, incoming.keeperHands, incoming.gain, incoming.aiT = false, false, 0, 0
    self.substitutedOut[team][#self.substitutedOut[team] + 1] = outgoing
    self.players[index] = incoming
    table.remove(self.bench[team], benchIndex)
    self.substitutionsUsed[team] = self.substitutionsUsed[team] + 1
    if self.ctrl == outgoing then self.ctrl = incoming end
    if self.ctrl2 == outgoing then self.ctrl2 = incoming end
    if self.ball.owner == outgoing then self.ball.owner = incoming end
    if self.ball.passTarget == outgoing then self.ball.passTarget = incoming end
    if self.ball.passFrom == outgoing then self.ball.passFrom = incoming end
    if self.ball.lastTouch == outgoing then self.ball.lastTouch = incoming end
    if self.ball.releaseBy == outgoing then self.ball.releaseBy = incoming end
    if self.ball.offsidePlayers and self.ball.offsidePlayers[outgoing] then
        self.ball.offsidePlayers[incoming] = self.ball.offsidePlayers[outgoing]
        self.ball.offsidePlayers[outgoing] = nil
    end
    if self.setpiece and self.setpiece.taker == outgoing then self.setpiece.taker = incoming end
    if self.setpiece and self.setpiece.wall then
        for i, p in ipairs(self.setpiece.wall) do if p == outgoing then self.setpiece.wall[i] = incoming end end
    end
    for _, teamChasers in ipairs(self.chasers) do
        for i, p in ipairs(teamChasers) do if p == outgoing then teamChasers[i] = incoming end end
    end
    return true, incoming
end

-- Validate a substitution; made now at a stoppage, otherwise queued for the next one. Returns ok, msg.
function M:requestSubstitution(team, outSlot, benchIndex)
    if team ~= 1 and team ~= 2 then return false, "Invalid team" end
    if self:subsLeft(team) <= 0 then return false, "No substitutions remaining" end
    local outgoing, incoming = self:get(team, outSlot), self.bench[team] and self.bench[team][benchIndex]
    if not outgoing or outgoing.dismissed then return false, "Player is unavailable" end
    if not incoming then return false, "Select a bench player" end
    for _, q in ipairs(self.subQueue[team]) do
        if q.outSlot == outSlot then return false, "Already coming off" end
        if q.inn == incoming then return false, "Already coming on" end
    end
    if self:substitutionWindow() and #self.subQueue[team] == 0 then
        return self:makeSubstitution(team, outSlot, benchIndex)
    end
    self.subQueue[team][#self.subQueue[team] + 1] = { outSlot = outSlot, inn = incoming }
    return true, "queued"
end

function M:cancelQueuedSubstitution(team, i)
    table.remove(self.subQueue[team], i)
end

-- Every frame: make queued substitutions once play stops; AI teams decide theirs when a stoppage begins.
function M:updateSubstitutions()
    if not self.subQueue then return end
    local win = self:substitutionWindow() and self.phase ~= "shootout" and not self.trainingMode
    if win then
        for team = 1, 2 do
            local q = self.subQueue[team]
            while #q > 0 do
                local s = table.remove(q, 1)
                local idx
                for i, b in ipairs(self.bench[team]) do if b == s.inn then idx = i end end
                local out = self:get(team, s.outSlot)
                if idx and out and not out.dismissed then self:makeSubstitution(team, s.outSlot, idx) end
            end
        end
        if not self._subWin and not self.noAISubs then
            for team = 1, 2 do
                if not self:isHumanTeam(team) then
                    local plan = SubsAI.plan(self, team)
                    if plan then self:makeSubstitution(team, plan.outSlot, plan.benchIndex) end
                end
            end
        end
    end
    self._subWin = win
end

-- Swap two players' identities/names/numbers/stamina in a team's XI (used by Team Management)
function M:swapPlayers(team, slotA, slotB)
    if slotA == slotB or slotA < 1 or slotB < 1 or slotA > TEAM_SIZE or slotB > TEAM_SIZE then return end
    local a, b = self:get(team, slotA), self:get(team, slotB)
    a.name, b.name = b.name, a.name
    a.num, b.num = b.num, a.num
    a.stamina, b.stamina = b.stamina, a.stamina
    a.powerup, b.powerup = b.powerup, a.powerup
    a.powerUsed, b.powerUsed = b.powerUsed, a.powerUsed
    a.passes, b.passes = b.passes, a.passes
    a.pas, b.pas = b.pas, a.pas
    a.defStat, b.defStat = b.defStat, a.defStat
    a.shtStat, b.shtStat = b.shtStat, a.shtStat
    a.div, b.div = b.div, a.div
    local sq = self.teams[team].squad
    if sq and sq[slotA] and sq[slotB] then
        sq[slotA], sq[slotB] = sq[slotB], sq[slotA]
    end
end

end

return Substitutions
