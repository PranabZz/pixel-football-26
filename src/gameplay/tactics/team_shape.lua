-- gameplay/tactics/team_shape.lua — Formations in play, in-match tactic adjustments, team shape and slot swaps.
-- Part of the Match class: install(M) adds these methods to Match (see src/gameplay/match/match.lua).

local Pitch = require("src.gameplay.match.pitch")
local W, H, TEAM_SIZE = Pitch.W, Pitch.H, Pitch.TEAM_SIZE
local clamp = require("src.physics.interpolation.interpolation").clamp

local TeamShape = {}

function TeamShape.install(M)

-- In-match tactical adjustments on top of the team's style. Every option changes a field the AI reads
-- (defLine, atkPush, pressers/pressRange, pass/through/long frequencies, tackleAgg). Level 2 = style default.
M.TACTIC_MODS = {
    { key = "mentality", label = "MENTALITY", levels = { "DEFENSIVE", "BALANCED", "ATTACKING" },
      apply = function(t, l) t.atkPush = t.atkPush + (l - 2) * 0.06 end },
    { key = "line", label = "DEFENSIVE LINE", levels = { "DEEP", "NORMAL", "HIGH" },
      apply = function(t, l) t.defLine = t.defLine + (l - 2) * 0.06 end },
    { key = "press", label = "PRESSING", levels = { "LOW", "MEDIUM", "HIGH" },
      apply = function(t, l)
          t.pressers = math.max(1, t.pressers + (l - 2))
          t.pressRange = t.pressRange * (1 + (l - 2) * 0.18)
      end },
    { key = "passing", label = "PASSING", levels = { "SHORT", "MIXED", "DIRECT" },
      apply = function(t, l)
          local k = l - 2
          t.passFreq = t.passFreq * (1 - k * 0.25)
          t.longFreq = clamp(t.longFreq * (1 + k * 0.6) + math.max(0, k) * 0.08, 0, 1.2)
          t.throughFreq = t.throughFreq * (1 + k * 0.18)
      end },
    { key = "tackling", label = "TACKLING", levels = { "CAUTIOUS", "NORMAL", "AGGRESSIVE" },
      apply = function(t, l) t.tackleAgg = t.tackleAgg * (1 + (l - 2) * 0.2) end },
}

function M:setTacticMod(team, key, level)
    self.tacticMods = self.tacticMods or { {}, {} }
    self.tacticMods[team][key] = clamp(level, 1, 3)
    self._tacCache = nil
end

function M:tacticMod(team, key)
    return (self.tacticMods and self.tacticMods[team][key]) or 2
end

function M:tacticOf(team)
    local t = self.teams[team]
    local key = (t and t.tactic) or "counter"
    local base = M.TACTICS[key] or M.TACTICS.counter
    local mods = self.tacticMods and self.tacticMods[team]
    if not mods or not next(mods) then return base end
    self._tacCache = self._tacCache or {}
    local c = self._tacCache[team]
    if c and c.key == key then return c.t end
    local out = {}
    for k, v in pairs(base) do out[k] = v end
    for _, m in ipairs(M.TACTIC_MODS) do
        local l = mods[m.key]
        if l and l ~= 2 then m.apply(out, l) end
    end
    self._tacCache[team] = { key = key, t = out }
    return out
end

function M:formationOf(team)
    local t = self.teams[team]
    local key = (t and t.formation) or "4-4-2"
    return M.FORMATIONS[key] or M.FORMATIONS["4-4-2"], key
end

function M:applyFormation(team, key)
    local f = M.FORMATIONS[key]
    if not f then return false end
    self.teams[team].formation = key
    for i = 1, TEAM_SIZE do
        local p = self:get(team, i)
        if p then p.role = f.roles[i] end
    end
    if self.shape then self.shape[team] = nil end
    if self.keeperSwapped and self.keeperSwapped[team] then self:get(team, 1).role = "GK" end
    if self:activeCount(team) < TEAM_SIZE then self:reshapeForDismissals(team) end
    return true
end

-- Per-slot target positions (fractions of the pitch, own goal at x=0) used by home() and the AI roles.
function M:shapeOf(team)
    return (self.shape and self.shape[team]) or self:formationOf(team).pos
end

local function copyShape(pos)
    local out = {}
    for i = 1, TEAM_SIZE do out[i] = { pos[i][1], pos[i][2] } end
    return out
end

-- Where each role may stand (x = depth from own goal). Keeps manual positions tactically sane.
M.ROLE_ZONES = { DEF = { 0.10, 0.30 }, MID = { 0.20, 0.46 }, FWD = { 0.30, 0.52 } }
M.MIN_SPACING = 0.07

-- Manual positioning: move one outfield slot. Returns ok, reason. Never moves the keeper.
function M:setShapePos(team, slot, x, y)
    local p = self:get(team, slot)
    if not p or slot == 1 or p.role == "GK" then return false, "The keeper stays in goal" end
    if p.dismissed then return false, "Player is off the pitch" end
    local z = M.ROLE_ZONES[p.role] or M.ROLE_ZONES.MID
    x, y = clamp(x, z[1], z[2]), clamp(y, 0.06, 0.94)
    local pos = self.shape[team] or copyShape(self:formationOf(team).pos)
    for i = 2, TEAM_SIZE do
        local q = self:get(team, i)
        if i ~= slot and q and not q.dismissed then
            local dx, dy = (pos[i][1] - x) * (W / H), pos[i][2] - y
            if math.sqrt(dx * dx + dy * dy) < M.MIN_SPACING then return false, "Too close to " .. (q.name or "a teammate") end
        end
    end
    pos[slot] = { x, y }
    self.shape[team] = pos
    return true
end

function M:resetShape(team)
    self.shape[team] = nil
    if self:activeCount(team) < TEAM_SIZE then self:reshapeForDismissals(team) end
end

-- Down to fewer than 11: a forward drops into the line that lost a player (if there are 2+ forwards),
-- then every line is re-spread across the width so no hole is left.
function M:reshapeForDismissals(team, lostRole)
    local lines = { DEF = {}, MID = {}, FWD = {} }
    for i = 2, TEAM_SIZE do
        local p = self:get(team, i)
        if p and not p.dismissed and lines[p.role] then table.insert(lines[p.role], p) end
    end
    if (lostRole == "DEF" or lostRole == "MID") and #lines.FWD >= 2 then
        table.sort(lines.FWD, function(a, b) return a.slot > b.slot end)
        local f = table.remove(lines.FWD, 1)
        f.role = lostRole
        table.insert(lines[lostRole], f)
    end
    local base = self:formationOf(team).pos
    local pos = copyShape(self.shape[team] or base)
    local depth = { DEF = 0.16, MID = 0.33, FWD = 0.47 }
    for role, list in pairs(lines) do
        local n = #list
        if n > 0 then
            table.sort(list, function(a, b) return pos[a.slot][2] < pos[b.slot][2] end)
            local gap = (n > 1) and math.min(0.24, 0.72 / (n - 1)) or 0
            for k, p in ipairs(list) do
                pos[p.slot] = { depth[role], 0.5 + (k - (n + 1) / 2) * gap }
            end
        end
    end
    self.shape[team] = pos
end

-- Swap which slot two players fill (slot 1 is always the keeper position).
function M:swapSlots(team, a, b)
    local pa, pb = self:get(team, a), self:get(team, b)
    if not pa or not pb then return end
    pa.slot, pb.slot = b, a
    pa.role, pb.role = pb.role, pa.role
end

end

return TeamShape
