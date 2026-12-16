-- gameplay/match/discipline.lua — Fouls, cards, send-offs (incl. the walk-off), keeper replacement, captaincy.
-- Part of the Match class: install(M) adds these methods to Match (see src/gameplay/match/match.lua).

local Attr = require("src.gameplay.players.attributes.attributes")
local Catalog = require("src.gameplay.players.attributes.catalog")
local Pitch = require("src.gameplay.match.pitch")
local W, H, TEAM_SIZE = Pitch.W, Pitch.H, Pitch.TEAM_SIZE
local inOwnBox = Pitch.inOwnBox
local Vec = require("src.physics.vectors.vector2d")
local clamp = require("src.physics.interpolation.interpolation").clamp
local dist = Vec.distance
local Pacing = require("src.gameplay.match.pacing")

local Discipline = {}

function Discipline.install(M)

-- Red card: the player leaves play at once and walks to the nearest touchline (walkOff), then is hidden.
-- Sent-off players are never replaced; a sent-off keeper is replaced by a substitute keeper when one and a
-- substitution are left (an outfield player makes way), otherwise an outfield player goes in goal.
function M:sendOff(p, reason)
    local team = p.team
    p.dismissed, p.cardRed, p.sentOff, p.cardT = true, true, true, 2.2
    p.state, p.vx, p.vy, p.t, p.charge = "walkoff", 0, 0, 0, 0
    p.walkOff = { x = clamp(p.x, 60, W - 60), y = (p.y < H / 2) and -22 or (H + 22) }
    local b = self.ball
    if b.owner == p then b.owner = nil end
    if b.passTarget == p then b.passTarget = nil end
    if self.ctrl == p then self.ctrl = nil end
    if self.ctrl2 == p then self.ctrl2 = nil end
    for _, list in ipairs(self.chasers or {}) do
        for i = #list, 1, -1 do if list[i] == p then table.remove(list, i) end end
    end
    for i = #self.subQueue[team], 1, -1 do
        if self.subQueue[team][i].outSlot == p.slot then table.remove(self.subQueue[team], i) end
    end
    self.redCardShow = { team = team, name = p.name, num = p.num, reason = reason, t = 3.0, p = p }
    if p.slot == 1 then self:replaceKeeper(team) end
    self:reshapeForDismissals(team, (p.slot ~= 1) and p.role or nil)
end

function M:replaceKeeper(team)
    local outSlot, worst
    for i = 2, TEAM_SIZE do      -- the attacker with the least left in the legs makes way
        local q = self:get(team, i)
        if q and not q.dismissed then
            local w = ((q.role == "FWD") and 0 or (q.role == "MID") and 1 or 2) + (q.stamina or 1) * 0.5
            if not worst or w < worst then outSlot, worst = i, w end
        end
    end
    if not outSlot then return end
    local gi
    for i, bp in ipairs(self.bench[team]) do if bp.role == "GK" then gi = i; break end end
    self.keeperSwapped = self.keeperSwapped or {}
    self.keeperSwapped[team] = true
    if gi and self:subsLeft(team) > 0 then
        local ok, inn = self:makeSubstitution(team, outSlot, gi, true)
        if ok then
            self:swapSlots(team, 1, outSlot)
            inn.role = "GK"
            self:say(inn.name:upper() .. " COMES ON IN GOAL", 2.4)
            return
        end
    end
    local best, bd
    for i = 2, TEAM_SIZE do
        local q = self:get(team, i)
        if q and not q.dismissed and q.role == "DEF" then
            local d = math.abs((q.y or 0) - H / 2)
            if not bd or d < bd then best, bd = q, d end
        end
    end
    best = best or self:get(team, outSlot)
    local from = best.slot
    self:swapSlots(team, 1, from)
    best.role = "GK"
    self:say(best.name:upper() .. " GOES IN GOAL", 2.4)
end

-- Walk dismissed and substituted-off players to their exit. Runs in every phase (they are out of play).
M.WALK_SPEED = 46
function M:updateWalkOffs(dt)
    local function step(p, tx, ty)
        local dx, dy = tx - p.x, ty - p.y
        local d = math.sqrt(dx * dx + dy * dy)
        p.anim = (p.anim or 0) + dt * 0.7
        if d < 2 then return true end
        local s = math.min(d, M.WALK_SPEED * dt)
        p.x, p.y = p.x + dx / d * s, p.y + dy / d * s
        p.dirx, p.diry = dx / d, dy / d
        p.state = "walkoff"
        return false
    end
    for _, p in ipairs(self.players) do
        if p.walkOff and not p.offPitch and step(p, p.walkOff.x, p.walkOff.y) then
            p.offPitch, p.state = true, "dismissed"
        end
    end
end

function M:whistleFoul(offender, victim, x, y, reason, severity)
    if self.phase ~= "play" then return false end
    local team = victim.team
    self.stats[offender.team].fouls = self.stats[offender.team].fouls + 1
    self:recordEvent("foul", offender.name .. " — " .. reason, offender.team)
    local cardText
    if severity >= 3 then
        self.stats[offender.team].redCards = self.stats[offender.team].redCards + 1
        cardText = "RED CARD — " .. offender.name
        self:recordEvent("red", cardText, offender.team)
        self:sendOff(offender, "SERIOUS FOUL PLAY")
    elseif severity >= 2 then
        offender.yellowCards = (offender.yellowCards or 0) + 1
        self.stats[offender.team].yellowCards = self.stats[offender.team].yellowCards + 1
        offender.cardT, offender.cardRed = 2.2, false
        cardText = "YELLOW CARD — " .. offender.name
        if offender.yellowCards >= 2 then
            self.stats[offender.team].redCards = self.stats[offender.team].redCards + 1
            cardText = "SECOND YELLOW — RED CARD — " .. offender.name
            self:recordEvent("red", cardText, offender.team)
            self:sendOff(offender, "SECOND YELLOW CARD")
        else
            self:recordEvent("yellow", cardText, offender.team)
        end
    end

    local isPenalty = inOwnBox(self, offender, x, y)
    if isPenalty then self.stats[team].penalties = self.stats[team].penalties + 1 end
    self.foulSeq = (self.foulSeq or 0) + 1
    self.lastFoul = {
        seq = self.foulSeq,
        offenderTeam = offender.team,
        offenderSlot = offender.slot,
        offenderName = offender.name,
        victimTeam = victim.team,
        victimSlot = victim.slot,
        victimName = victim.name,
        x = x,
        y = y,
        reason = reason,
        severity = severity,
        isPenalty = isPenalty,
        cardText = cardText,
    }
    -- Dead ball first (reaction, referee, replay), then the set piece; fastSim restarts at once.
    self:beginOutOfPlay(isPenalty and "penalty" or "freekick", team, x, y, {
        cause = "foul", actor = offender, victim = victim, wantsReplay = true,
        customLabel = isPenalty and "PENALTY!" or "FREE KICK!",
        minDuration = Pacing.foulWindow(severity, isPenalty), severity = severity })
    self:say(isPenalty and ("PENALTY! — " .. offender.name .. ": " .. reason)
        or (cardText and (cardText .. " — " .. reason)) or (offender.name .. " — " .. reason), 2.6)
    return true
end

-- Opponent's active player (ball carrier if team 2 has ball, else nearest opponent to ball)
-- Captain: the best-rated starter (chosen at kick-off). If he leaves the pitch the armband passes to
-- the best-rated player still on it. Keyed by name because Team Management swaps identities between slots.
function M:captainOf(team)
    self.captainName = self.captainName or {}
    local best, bo
    for _, p in ipairs(self.players) do
        if p.team == team and not p.dismissed then
            if p.name == self.captainName[team] then return p end
            local o = Catalog.overall(p.role, Attr.attrsOf(p))
            if not bo or o > bo then best, bo = p, o end
        end
    end
    if best then self.captainName[team] = best.name end
    return best
end

function M:challengeFoul(p, victim, sliding)
    local b = self.ball
    local rx, ry = p.x - victim.x, p.y - victim.y
    local behind = rx * victim.dirx + ry * victim.diry < -5
    local ballContact = dist(p, b) < 25 and b.z < 14
    local speed = sliding and 245 or 115
    local lateMiss = not ballContact and (sliding or p.t > 0.28)
    local reckless = behind and sliding and p.t > 0.30 and speed > 215
    if not lateMiss and not reckless then return false end
    local yellow = behind or (sliding and p.t > 0.22)
    local severity = reckless and 3 or (yellow and 2 or 1)
    local reason = reckless and "dangerous tackle from behind"
        or (lateMiss and (sliding and "missed-ball slide" or "late tackle") or "reckless challenge")
    return self:whistleFoul(p, victim, victim.x, victim.y, reason, severity)
end

end

return Discipline
