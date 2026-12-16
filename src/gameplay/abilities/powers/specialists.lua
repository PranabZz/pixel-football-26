-- gameplay/abilities/powers/specialists.lua — Who carries each specialist power (attack / midfield / defence).
-- Pure Lua, no love.*, no I/O. Works on a team's squad list (store views: id, role = database position, ovr)
-- and a saved assignment { [role] = { player = <stable player id>, power = <power id> } }.
-- Rules: one squad player per role, position must match (GK never), no player in two roles, power must be
-- implemented, fit the role (catalog `roles`) and be usable (`canUse(id)`, e.g. unlocked for the human).
-- Anything invalid or missing is replaced by a sensible default, never silently moved mid-match.
local C = require("src.gameplay.abilities.powers.catalog")

local S = {}

function S.eligible(entry, role)
  local spec = C.SPECIALIST_BY_ROLE[role]
  return spec ~= nil and type(entry) == "table" and entry.role == spec.pos and entry.id ~= nil
end

-- Eligible squad entries for a role, starters first, then by overall.
function S.candidates(squad, role)
  local out = {}
  for i, e in ipairs(squad or {}) do
    if S.eligible(e, role) then out[#out + 1] = { e = e, starter = i <= 11, i = i } end
  end
  table.sort(out, function(a, b)
    if a.starter ~= b.starter then return a.starter end
    if (a.e.ovr or 0) ~= (b.e.ovr or 0) then return (a.e.ovr or 0) > (b.e.ovr or 0) end
    return a.i < b.i
  end)
  for i, c in ipairs(out) do out[i] = c.e end
  return out
end

-- Powers a role may carry (implemented + compatible + allowed), catalog order.
function S.powersFor(role, canUse)
  local out = {}
  for _, def in ipairs(C.POWERS) do
    if def.implemented and C.fits(def, role) and (not canUse or canUse(def.id)) then out[#out + 1] = def end
  end
  return out
end

local function byId(squad, id)
  for _, e in ipairs(squad or {}) do if e.id == id then return e end end
end

-- Valid assignment for this squad: keeps every saved choice that is still legal, fills the rest.
-- Returns { [role] = { player = id|nil, power = id|nil, name, pos } } and a list of repair notes.
function S.resolve(squad, saved, canUse)
  saved = type(saved) == "table" and saved or {}
  local out, used, notes = {}, {}, {}
  -- pass 1: keep legal saved players (in role order, so a clash keeps the earlier role)
  for _, spec in ipairs(C.SPECIALISTS) do
    local sv = type(saved[spec.role]) == "table" and saved[spec.role] or {}
    local e = byId(squad, sv.player)
    if e and S.eligible(e, spec.role) and not used[e.id] then
      out[spec.role] = { player = e.id }; used[e.id] = true
    elseif sv.player ~= nil then
      notes[#notes + 1] = spec.label .. " SPECIALIST REPLACED"
    end
  end
  -- pass 2: fill gaps with the best free eligible player
  for _, spec in ipairs(C.SPECIALISTS) do
    if not out[spec.role] then
      out[spec.role] = {}
      for _, e in ipairs(S.candidates(squad, spec.role)) do
        if not used[e.id] then out[spec.role].player = e.id; used[e.id] = true; break end
      end
    end
  end
  -- powers
  for _, spec in ipairs(C.SPECIALISTS) do
    local slot, sv = out[spec.role], type(saved[spec.role]) == "table" and saved[spec.role] or {}
    local def = C.BY_ID[sv.power]
    if def and def.implemented and C.fits(def, spec.role) and (not canUse or canUse(def.id)) then
      slot.power = def.id
    else
      local first = S.powersFor(spec.role, canUse)[1]
      slot.power = first and first.id or nil
      if sv.power ~= nil then notes[#notes + 1] = spec.label .. " POWER RESET" end
    end
    local e = byId(squad, slot.player)
    slot.name, slot.pos = e and e.name, e and e.role
  end
  return out, notes
end

-- Is `saved` exactly legal for this squad (nothing would be repaired)?
function S.valid(squad, saved, canUse)
  local res, notes = S.resolve(squad, saved, canUse)
  if #notes > 0 then return false, notes[1] end
  for _, spec in ipairs(C.SPECIALISTS) do
    local sv = saved and saved[spec.role]
    if type(sv) ~= "table" or sv.player ~= res[spec.role].player or sv.power ~= res[spec.role].power then
      return false, spec.label .. " NOT SET"
    end
  end
  return true
end

return S
