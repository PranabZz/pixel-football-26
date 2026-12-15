-- gameplay/abilities/powers/power_runtime.lua — In-match power state and the ONE activation path.
-- Human input and AI both call match:usePower(team, id); this validates (phase, cooldown, uses, the
-- power's own conditions) and runs the power's effect module. AI only decides WHICH power and WHEN.
-- Part of the Match class: install(M) adds methods (see src/gameplay/match/match.lua). No love.*.
local C = require("src.gameplay.abilities.powers.catalog")

-- One effect module per implemented power (keep in step with `implemented = true` in catalog.lua;
-- tests/powers.lua checks both lists match).
local EFFECTS = {
  power_shot = require("src.gameplay.abilities.powers.effects.power_shot"),
}

local Runtime = { EFFECTS = EFFECTS }

function Runtime.install(M)

-- loadouts[team] = { {id, level}, ... } (already validated by progression; re-checked here).
function M:setupPowers(loadouts)
  self.powers, self.powerLog, self.powerBuild = { {}, {} }, {}, { 0, 0 }
  for team = 1, 2 do
    local seen = {}
    for _, s in ipairs((loadouts and loadouts[team]) or {}) do
      local def = C.BY_ID[s.id]
      if def and EFFECTS[s.id] and not seen[s.id] and #self.powers[team] < C.LOADOUT_SLOTS then
        seen[s.id] = true
        local level = math.max(1, math.min(C.MAX_LEVEL, math.floor(s.level or 1)))
        self.powers[team][#self.powers[team] + 1] = { id = s.id, def = def, level = level, uses = 0, cooldown = 0 }
      end
    end
  end
end

function M:powerSlot(team, id)
  for _, s in ipairs((self.powers and self.powers[team]) or {}) do if s.id == id then return s end end
end

-- Why `id` cannot be used by `team` right now (nil = it can). Pure check.
function M:powerBlocked(team, id)
  local s = self:powerSlot(team, id)
  if not s then return "NOT EQUIPPED" end
  if self.phase ~= "play" then return "NOT IN PLAY" end
  if s.def.maxUses and s.uses >= s.def.maxUses then return "NO USES LEFT" end
  if s.cooldown > 0 then return ("COOLDOWN %ds"):format(math.ceil(s.cooldown)) end
  if self.powerLive and self.powerLive[team] then return "POWER ACTIVE" end
  return EFFECTS[id].blocked(self, team, s)
end

-- The single activation entry point (human and AI).
function M:usePower(team, id)
  local why = self:powerBlocked(team, id)
  if why then return false, why end
  local s = self:powerSlot(team, id)
  local live = EFFECTS[id].activate(self, team, s)
  if not live then return false, "FAILED" end
  s.uses, s.cooldown = s.uses + 1, s.def.cooldown or 0
  self.powerBuild[team] = 0
  if team == 1 then self.powerKickPasses = 0 end
  live.id, live.team, live.level, live.t = id, team, s.level, 0
  self.powerLive = self.powerLive or {}
  self.powerLive[team] = live
  self.powerLog[#self.powerLog + 1] = { team = team, id = id, level = s.level, result = "activated", minute = self:minute() }
  self.powerNotice = { team = team, id = id, name = s.def.name, level = s.level, t = 2.2 }
  return true
end

function M:notePowerPass(team)
  if self.powerBuild then self.powerBuild[team] = self.powerBuild[team] + 1 end
end

-- Cooldowns tick in play only; live effects resolve to an outcome that is logged for XP.
function M:updatePowers(dt)
  if not self.powers then return end
  if self.powerNotice then
    self.powerNotice.t = self.powerNotice.t - dt
    if self.powerNotice.t <= 0 then self.powerNotice = nil end
  end
  for team = 1, 2 do
    if self.phase == "play" then
      for _, s in ipairs(self.powers[team]) do s.cooldown = math.max(0, s.cooldown - dt) end
    end
    local live = self.powerLive and self.powerLive[team]
    if live then
      live.t = live.t + dt
      local result = EFFECTS[live.id].resolve(self, team, live)
      if result then
        self.powerLive[team] = nil
        self.powerLog[#self.powerLog + 1] = { team = team, id = live.id, level = live.level, result = result, minute = self:minute() }
      end
    end
  end
end

end

return Runtime
