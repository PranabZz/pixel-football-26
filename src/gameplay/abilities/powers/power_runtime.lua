-- gameplay/abilities/powers/power_runtime.lua — In-match specialist powers and the ONE activation path.
-- Each team has up to three specialists (attack / midfield / defence, catalog.SPECIALISTS): one named player,
-- one power, its own progress. Progress comes only from real match events, each counted once; a full bar
-- makes the power READY. Human input and AI both call match:usePower(team, key) (key = role or power id):
-- it validates (phase, specialist on the pitch, ready, cooldown, uses, the power's own conditions) and runs
-- the power's effect module with the SPECIALIST as the actor. A failed activation never consumes the charge.
-- Part of the Match class: install(M) adds methods (see src/gameplay/match/match.lua). No love.*.
local C = require("src.gameplay.abilities.powers.catalog")

-- One effect module per implemented power (keep in step with `implemented = true` in catalog.lua;
-- tests/powers.lua checks both lists match).
local EFFECTS = {
  power_shot    = require("src.gameplay.abilities.powers.effects.power_shot"),
  phantom_curve = require("src.gameplay.abilities.powers.effects.phantom_curve"),
  thunder_pass  = require("src.gameplay.abilities.powers.effects.thunder_pass"),
  freeze_field  = require("src.gameplay.abilities.powers.effects.freeze_field"),
}

local Runtime = { EFFECTS = EFFECTS }
local LOG_MAX = 14

function Runtime.install(M)

-- loadouts[team] = { {role, id, level, player = stable player id}, ... } (validated by progression;
-- re-checked here: known role, compatible implemented power, one slot per role).
function M:setupPowers(loadouts)
  self.powers, self.powerLog, self.specLog = { {}, {} }, {}, {}
  self.specTrack = { ownerTeam = nil, tackle = nil }
  for team = 1, 2 do
    local seen = {}
    for _, s in ipairs((loadouts and loadouts[team]) or {}) do
      local def, spec = C.BY_ID[s.id], C.SPECIALIST_BY_ROLE[s.role]
      if def and spec and EFFECTS[s.id] and C.fits(def, s.role) and not seen[s.role] then
        seen[s.role] = true
        local level = math.max(1, math.min(C.MAX_LEVEL, math.floor(s.level or 1)))
        self.powers[team][#self.powers[team] + 1] = { id = s.id, def = def, level = level, role = s.role, spec = spec,
          player = s.player, progress = 0, ready = false, uses = 0, cooldown = 0, counted = {} }
      end
    end
  end
end

-- Debug trail: counted / rejected events, readiness, activation attempts (F1 overlay, tests).
function M:specNote(team, kind, text)
  local log = self.specLog
  if not log then return end
  log[#log + 1] = { team = team, kind = kind, text = text, t = self.time or 0 }
  if #log > LOG_MAX then table.remove(log, 1) end
end

-- key = role ("attack") or power id ("power_shot").
function M:powerSlot(team, key)
  for _, s in ipairs((self.powers and self.powers[team]) or {}) do
    if s.role == key or s.id == key then return s end
  end
end

-- The specialist's on-pitch player, or nil + why not (never another player).
function M:specialistPlayer(team, slot)
  if not slot or not slot.player then return nil, "NO SPECIALIST" end
  for _, p in ipairs(self.players) do
    if p.team == team and p.pid == slot.player then
      if p.dismissed then return nil, "SPECIALIST SENT OFF" end
      return p
    end
  end
  return nil, "SPECIALIST OFF THE PITCH"
end

function M:specialistProgressText(slot)
  if slot.ready then return "READY" end
  return ("%d/%d %s"):format(slot.progress, slot.spec.need, slot.spec.short)
end

-- Why `key` cannot be used by `team` right now (nil = it can). Pure check.
function M:powerBlocked(team, key)
  local s = self:powerSlot(team, key)
  if not s then return "NOT EQUIPPED" end
  if self.phase ~= "play" then return "NOT IN PLAY" end
  local p, why = self:specialistPlayer(team, s)
  if not p then return why end
  if not s.ready then return s.spec.label .. " " .. self:specialistProgressText(s) end
  if s.def.maxUses and s.uses >= s.def.maxUses then return "NO USES LEFT" end
  if s.cooldown > 0 then return ("COOLDOWN %ds"):format(math.ceil(s.cooldown)) end
  if self.powerLive and self.powerLive[team] then return "POWER ACTIVE" end
  return EFFECTS[s.id].blocked(self, team, s, p)
end

-- The single activation entry point (human and AI).
function M:usePower(team, key)
  local s = self:powerSlot(team, key)
  local why = self:powerBlocked(team, key)
  if why then
    self:specNote(team, "fail", ("%s: %s"):format(s and s.def.name or tostring(key), why))
    return false, why
  end
  local p = self:specialistPlayer(team, s)
  local live = EFFECTS[s.id].activate(self, team, s, p)
  if not live then
    self:specNote(team, "fail", s.def.name .. ": FAILED")
    return false, "FAILED"
  end
  s.uses, s.cooldown = s.uses + 1, s.def.cooldown or 0
  s.ready, s.progress = false, 0          -- consume the charge; only this role's progress resets
  live.id, live.team, live.level, live.role, live.actor, live.t = s.id, team, s.level, s.role, p, 0
  self.powerLive = self.powerLive or {}
  self.powerLive[team] = live
  self.powerLog[#self.powerLog + 1] = { team = team, id = s.id, role = s.role, level = s.level, result = "activated", minute = self:minute() }
  self.powerNotice = { team = team, id = s.id, name = s.def.name, level = s.level, role = s.role,
    player = p.name, t = 2.2 }
  self:specNote(team, "use", ("%s %s by %s"):format(s.spec.label, s.def.name, p.name or "?"))
  return true
end

-- One real event for a role. `key` identifies the event so it can never be counted twice.
function M:specEvent(team, role, key)
  local s = self:powerSlot(team, role)
  if not s then return false end
  if s.counted[key] then self:specNote(team, "reject", role .. " duplicate " .. key); return false end
  s.counted[key] = true
  if s.ready then self:specNote(team, "reject", role .. " already ready"); return false end
  s.progress = s.progress + 1
  self:specNote(team, "count", ("%s %s"):format(role, self:specialistProgressText(s)))
  if s.progress >= s.spec.need then
    s.progress, s.ready = s.spec.need, true
    self.specReady = { team = team, role = role, name = s.def.name, t = 2.0 }
    self:specNote(team, "ready", s.spec.label .. " READY")
    if team <= (self.humans or 0) then self:queueAudio("control", 0.42, nil, { pitch = 1.6 }) end
  end
  return true
end

-- Hooks called by the match code ----------------------------------------------------------------

-- A shot reached the target (goal or keeper save). One per struck shot: the key is the shot count.
function M:noteShotOnTarget(team)
  if not self.powers or self.phase == "shootout" then return end
  self:specEvent(team, "attack", "shot" .. (self.stats[team] and self.stats[team].shots or 0))
end

-- A pass reached a team-mate.
function M:notePowerPass(team)
  if not self.powers then return end
  self:specEvent(team, "midfield", "pass" .. (self.stats[team] and self.stats[team].passesCompleted or 0))
end

-- A tackle took the ball off an opponent (fouls never get here). It counts only once the tackler's
-- team really owns the ball, in play, within C.TACKLE_WIN_WINDOW (see updateSpecialists).
function M:noteTackle(p)
  if not self.powers then return end
  self.specTrack.tackle = { team = p.team, t = self.time or 0, seq = (self.stats[p.team] and self.stats[p.team].tackles or 0) }
end

-- Possession tracking: losing the ball breaks the passing streak; won tackles become clean.
function M:updateSpecialists()
  local tr, o = self.specTrack, self.ball.owner
  local tk = tr.tackle
  if tk then
    if self.phase ~= "play" or (self.time or 0) - tk.t > C.TACKLE_WIN_WINDOW then
      self:specNote(tk.team, "reject", "tackle did not win the ball")
      tr.tackle = nil
    elseif o and o.team == tk.team then
      self:specEvent(tk.team, "defence", "tackle" .. tk.seq)
      tr.tackle = nil
    end
  end
  if o then
    if tr.ownerTeam and o.team ~= tr.ownerTeam then
      local s = self:powerSlot(tr.ownerTeam, "midfield")
      if s and not s.ready and s.progress > 0 then
        s.progress = 0
        self:specNote(tr.ownerTeam, "reset", "midfield streak lost")
      end
    end
    tr.ownerTeam = o.team
  end
end

-- F1 overlay text: assignments, progress, readiness, last AI decision and the recent event trail.
function M:specDebugLines()
  local out = {}
  if not self.powers then return out end
  for team = 1, 2 do
    for _, s in ipairs(self.powers[team]) do
      local p, why = self:specialistPlayer(team, s)
      out[#out + 1] = ("T%d %-8s %-14s %-13s %s cd%d use%d %s"):format(team, s.spec.label, (p and p.name or "-"):sub(1, 14),
        s.id, self:specialistProgressText(s), math.ceil(s.cooldown), s.uses, why or (self:powerBlocked(team, s.role) or "CAN USE"))
    end
    local ai = self.powerAiDebug and self.powerAiDebug[team]
    if ai then
      local best = ""
      for _, c in ipairs(ai.candidates or {}) do
        if not c.blocked then best = best .. ("%s %.2f/%.2f "):format(c.role or c.id, c.value or 0, c.threshold or 0) end
      end
      out[#out + 1] = ("T%d AI choice %s  %s"):format(team, tostring(ai.choice), best)
    end
  end
  local log = self.specLog or {}
  for i = math.max(1, #log - 4), #log do
    local e = log[i]
    out[#out + 1] = ("  %5.1fs T%d %-6s %s"):format(e.t, e.team, e.kind, e.text)
  end
  return out
end

-- Cooldowns tick in play only; live effects resolve to an outcome that is logged for XP.
function M:updatePowers(dt)
  if not self.powers then return end
  if self.powerNotice then
    self.powerNotice.t = self.powerNotice.t - dt
    if self.powerNotice.t <= 0 then self.powerNotice = nil end
  end
  if self.specReady then
    self.specReady.t = self.specReady.t - dt
    if self.specReady.t <= 0 then self.specReady = nil end
  end
  self:updateSpecialists()
  local fx = self.freezeFieldFx   -- Freeze Field pulse (presentation) outlives the effect's resolve
  if fx then fx.t = fx.t + dt; if fx.t >= fx.dur then self.freezeFieldFx = nil end end
  for team = 1, 2 do
    if self.phase == "play" then
      for _, s in ipairs(self.powers[team]) do s.cooldown = math.max(0, s.cooldown - dt) end
    end
    local live = self.powerLive and self.powerLive[team]
    if live then
      live.t = live.t + dt
      local result = EFFECTS[live.id].resolve(self, team, live, dt)
      if result then
        self.powerLive[team] = nil
        self.powerLog[#self.powerLog + 1] = { team = team, id = live.id, role = live.role, level = live.level, result = result, minute = self:minute() }
      end
    end
  end
end

end

return Runtime
