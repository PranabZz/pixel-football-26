-- power_lab_ui.lua — Power Lab (1280x720 HD UI): the team's three SPECIALISTS (attack / midfield / defence).
-- Each panel = the assigned player (live baked sprite), position, power, level/XP and what charges it.
-- PLAYER row cycles eligible squad players; POWER row opens the picker (role-compatible powers only, with a
-- preview and Level 1 vs current stats). Q / E switch team. Saves through progression.setSpecialist.
-- Backed by src/gameplay/abilities/powers/{catalog,progression,specialists}.lua and src/data/power_profile.lua.
local T        = require("src.ui.theme")
local Typo     = require("src.ui.typography")
local Anim     = require("src.ui.anim")
local Icons    = require("src.ui.icons")
local UI       = require("src.ui.components")
local MenuUI   = require("src.ui.menu_ui")
local Catalog  = require("src.gameplay.abilities.powers.catalog")
local Prog     = require("src.gameplay.abilities.powers.progression")
local Spec     = require("src.gameplay.abilities.powers.specialists")
local Profile  = require("src.data.power_profile")

local PL = { teams = {}, teamIdx = 1, col = 1, row = 1, picker = nil, notice = nil, noticeT = 0, actorFor = nil, flash = {} }
local C = T.col
local lg = love and love.graphics

local ROLE_COL = { attack = T.category.attack, midfield = T.category.movement, defence = T.category.defence }
local POS_NAME = { FWD = "FORWARD", MID = "MIDFIELDER", DEF = "DEFENDER" }
local STAT = {   -- level-scaled numbers shown in the picker: field, label, format
  { "speed", "PACE", "%d" }, { "radius", "RADIUS", "%d" }, { "duration", "SLOW TIME", "%.1fS" },
  { "slow", "OPP SPEED", "%d%%", 100 }, { "flight", "FLIGHT", "%.2fS" }, { "lead", "LEAD", "%.2fS" },
}

local function team() return PL.teams[PL.teamIdx] end
local function say(msg, t) PL.notice, PL.noticeT = msg, t or 1.8 end

local function entryById(tm, id)
  for i, e in ipairs((tm and tm.squad) or {}) do if e.id == id then return e, i end end
end

-- teams = list of match teams with squads; defaultId = team to open on; actorFor(team, squadSlot) -> sprite.
function PL.open(teams, defaultId, actorFor)
  PL.teams, PL.actorFor = teams or {}, actorFor
  PL.teamIdx, PL.col, PL.row, PL.picker, PL.notice = 1, 1, 1, nil, nil
  for i, t in ipairs(PL.teams) do if t.id == defaultId then PL.teamIdx = i end end
end

local function cyclePlayer(role, step)
  local tm, prof = team(), Profile.get()
  local list = Spec.candidates(tm and tm.squad, role)
  if #list == 0 then say("NO ELIGIBLE PLAYER IN THIS SQUAD"); return end
  local cur = Prog.specialists(prof, tm)[role].player
  local idx = 1
  for i, e in ipairs(list) do if e.id == cur then idx = i end end
  local nxt = list[(idx - 1 + (step or 1)) % #list + 1]
  local ok, why = Prog.setSpecialist(prof, tm, role, "player", nxt.id)
  if ok then Profile.save(prof); PL.flash[role] = 0.35; say(nxt.name:upper() .. " IS YOUR " .. Catalog.SPECIALIST_BY_ROLE[role].label .. " SPECIALIST")
  else say(why) end
end

local function rolePowers(role)
  local out = {}
  for _, d in ipairs(Catalog.POWERS) do if Catalog.fits(d, role) then out[#out + 1] = d end end
  return out
end

local function openPicker(role)
  local list = rolePowers(role)
  local cur = Prog.specialists(Profile.get(), team())[role].power
  local sel = 1
  for i, d in ipairs(list) do if d.id == cur then sel = i end end
  PL.picker = { role = role, list = list, sel = sel, t = 0 }
end

local function choosePower(def)
  local prof, role = Profile.get(), PL.picker.role
  if not def.implemented then say("IN DEVELOPMENT — NOT PLAYABLE YET"); return end
  if not prof.powers[def.id].unlocked then say("LOCKED — " .. Catalog.unlockText(def):upper()); return end
  local ok, why = Prog.setSpecialist(prof, team(), role, "power", def.id)
  if ok then Profile.save(prof); PL.flash[role] = 0.35; PL.picker = nil; say(def.name .. " EQUIPPED")
  else say(why) end
end

function PL.key(k)
  local pk = PL.picker
  if pk then
    if k == "escape" or k == "backspace" then PL.picker = nil
    elseif k == "up" then pk.sel = math.max(1, pk.sel - 1)
    elseif k == "down" then pk.sel = math.min(#pk.list, pk.sel + 1)
    elseif k == "return" or k == "kpenter" or k == "space" then choosePower(pk.list[pk.sel]) end
    return nil
  end
  if k == "escape" or k == "backspace" then return "back" end
  local role = Catalog.SPECIALISTS[PL.col].role
  if k == "left" then PL.col = math.max(1, PL.col - 1)
  elseif k == "right" then PL.col = math.min(#Catalog.SPECIALISTS, PL.col + 1)
  elseif k == "up" then PL.row = 1
  elseif k == "down" then PL.row = 2
  elseif k == "q" or k == "tab" or k == "e" then
    if #PL.teams > 0 then PL.teamIdx = (PL.teamIdx - 1 + (k == "q" and -1 or 1)) % #PL.teams + 1 end
  elseif k == "return" or k == "kpenter" or k == "space" then
    if PL.row == 1 then cyclePlayer(role, 1) else openPicker(role) end
  end
  return nil
end

local function statLine(def, s, level)
  local r = def[s[1]]
  if type(r) ~= "table" then return nil end
  local v = Catalog.scale(r, Catalog.effectiveness(def, level)) * (s[4] or 1)
  return s[3]:format(v)
end

local function drawPanel(i, spec, x, y, w, h, prof, res, t)
  local tm = team()
  local role, rc = spec.role, ROLE_COL[spec.role] or C.cyan
  local focused = PL.col == i and not PL.picker
  local r = res[role]
  local e, slot = entryById(tm, r.player)
  local def = Catalog.BY_ID[r.power]
  local rec = def and prof.powers[def.id]
  local fl = PL.flash[role] or 0

  UI.panel(x, y, w, h, { fill = focused and C.cardHover or C.card, border = focused and C.gold or C.line,
    accent = rc, focus = focused, radius = 12, enter = i })
  if lg then
    UI.set(rc, 0.9); lg.rectangle("fill", x, y, w, 40, 12, 12); lg.rectangle("fill", x, y + 20, w, 20)
  end
  Typo.draw(spec.label .. " SPECIALIST", x + 16, y + 12, "label", C.ink, { bold = true })
  UI.chip(spec.input:upper(), x + w - 44, y + 9, C.ink)

  -- sprite on a little pitch spot
  local cx, feet = x + 74, y + 168
  if lg then
    UI.set(rc, 0.16 + 0.25 * fl); lg.ellipse("fill", cx, feet, 46, 12)
  end
  local actor = e and PL.actorFor and PL.actorFor(tm, slot)
  if actor then lg.setColor(1, 1, 1, 1); actor:draw("idle", t, cx, feet, 4, "front") end
  local tx = x + 150
  if e then
    Typo.draw(("#%d"):format(e.num or slot), tx, y + 58, "numMd", rc, { bold = true })
    Typo.draw((e.name or "?"):upper(), tx, y + 92, "h3", C.text, { fit = true, w = w - 166, bold = true })
    Typo.draw(POS_NAME[e.role] or e.role, tx, y + 118, "micro", C.text2, { bold = true })
    Typo.draw(("OVR %d"):format(e.ovr or 0), tx, y + 136, "micro", C.goldHi, { bold = true })
  else
    Typo.draw("NO " .. spec.pos .. " IN SQUAD", tx, y + 92, "label", C.muted)
  end

  -- PLAYER row
  local ry = y + 192
  local rowFocus = focused and PL.row == 1
  UI.button("pl_player_" .. role, x + 16, ry, w - 32, 38, e and ("< " .. (e.name or ""):upper() .. " >") or "NO PLAYER",
    function() PL.col, PL.row = i, 1; cyclePlayer(role, 1) end, { style = rowFocus and "primary" or "back", enabled = e ~= nil })

  -- POWER row
  local py = ry + 52
  local powFocus = focused and PL.row == 2
  if lg then
    UI.set(C.base, 0.8); lg.rectangle("fill", x + 16, py, w - 32, 96, 10, 10)
    UI.set(powFocus and C.gold or C.line, powFocus and 1 or 0.7); lg.rectangle("line", x + 16.5, py + 0.5, w - 33, 95, 10, 10)
  end
  if def then
    local icon = Icons.exists(def.id) and def.id or def.category
    Icons.badge(icon, x + 28, py + 14, 48, rc, { radius = 6, iconSize = 34 })
    Typo.draw(def.name, x + 88, py + 14, "h3", powFocus and C.goldHi or C.text, { fit = true, w = w - 180, bold = true })
    Typo.draw("LV " .. rec.level, x + w - 90, py + 16, "numSm", C.goldHi, { align = "right", w = 60, bold = true })
    local need = Catalog.LEVEL_XP[rec.level]
    UI.xpBar("pl_xp_" .. role, x + 88, py + 44, w - 120, 8, need and (rec.xp / need) or 1, { color = rc })
    Typo.draw(need and ("%d / %d XP"):format(rec.xp, need) or "MAX LEVEL", x + 88, py + 58, "micro", C.text2)
    Typo.draw(powFocus and "ENTER  CHANGE POWER" or "", x + 88, py + 74, "micro", C.cyan, { bold = true })
  else
    Typo.draw("NO COMPATIBLE POWER", x + 28, py + 38, "label", C.muted)
  end
  MenuUI.register("pl_power_" .. role, x + 16, py, w - 32, 96, function() PL.col, PL.row = i, 2; openPicker(role) end)

  -- charge rule + what it does
  local qy = py + 112
  Typo.draw("CHARGE", x + 16, qy, "micro", C.muted, { bold = true })
  Typo.draw(("%d %s"):format(spec.need, spec.unit), x + 28 + Typo.width("CHARGE", "micro"), qy, "micro", rc, { bold = true })
  if def then Typo.wrap(def.desc or "", x + 16, qy + 22, w - 32, "bodySm", C.text2, { maxLines = 3 }) end
end

local function drawPicker(prof, t)
  local pk = PL.picker
  local spec = Catalog.SPECIALIST_BY_ROLE[pk.role]
  local rc = ROLE_COL[pk.role] or C.cyan
  pk.t = pk.t + Anim.dt()
  local k = math.min(1, pk.t / 0.18)
  local w, h = 960, 470
  local x, y = math.floor((UI.W - w) / 2), math.floor((UI.H - h) / 2 + (1 - k) * 30)
  if lg then UI.set(C.base, 0.7 * k); lg.rectangle("fill", 0, 0, UI.W, UI.H) end
  UI.panel(x, y, w, h, { fill = C.card, border = rc, accent = rc, radius = 14, title = spec.label .. " POWERS", icon = "powerlab" })
  local lx, ly, lw = x + 20, y + 60, 360
  for i, d in ipairs(pk.list) do
    local ry = ly + (i - 1) * 48
    if ry + 42 > y + h - 20 then break end
    local rec = prof.powers[d.id]
    local sel = i == pk.sel
    if lg then
      UI.set(sel and rc or C.base, sel and 0.32 or 0.6); lg.rectangle("fill", lx, ry, lw, 42, 8, 8)
      if sel then UI.set(C.gold); lg.rectangle("line", lx + 0.5, ry + 0.5, lw - 1, 41, 8, 8) end
    end
    if sel then UI.cursor(lx - 14, ry + 21, C.gold, 3) end
    local icon = Icons.exists(d.id) and d.id or d.category
    Icons.draw(icon, lx + 10, ry + 9, 24, { tint = rc, alpha = (d.implemented and rec.unlocked) and 1 or 0.45 })
    Typo.draw(d.name, lx + 44, ry + 13, "label", (d.implemented and rec.unlocked) and C.text or C.muted, { bold = true })
    local tag = not d.implemented and "SOON" or (not rec.unlocked and "LOCKED" or ("LV " .. rec.level))
    Typo.draw(tag, lx + lw - 90, ry + 13, "micro", d.implemented and rec.unlocked and C.goldHi or C.muted, { align = "right", w = 78, bold = true })
    MenuUI.register("pl_pick_" .. d.id, lx, ry, lw, 42, function() if pk.sel == i then choosePower(d) else pk.sel = i end end)
  end
  -- preview
  local d = pk.list[pk.sel]
  local rec = prof.powers[d.id]
  local px, pw = x + lw + 44, w - lw - 64
  Typo.draw(d.name, px, y + 62, "h2", C.text, { fit = true, w = pw, bold = true })
  Typo.wrap(d.desc or "", px, y + 100, pw, "body", C.text, { maxLines = 2 })
  Typo.wrap(d.counter or "", px, y + 146, pw, "bodySm", C.text2, { maxLines = 2 })
  local sy = y + 196
  local cells = { { "COOLDOWN", d.cooldown and (d.cooldown .. "S") or "-" }, { "USES / MATCH", d.maxUses and tostring(d.maxUses) or "-" },
    { "CHARGE", ("%d %s"):format(spec.need, spec.short) } }
  local cw = math.floor((pw - 16) / 3)
  for i, c in ipairs(cells) do
    local cx = px + (i - 1) * (cw + 8)
    if lg then UI.set(C.base, 0.72); lg.rectangle("fill", cx, sy, cw, 50, 8, 8) end
    Typo.draw(c[1], cx, sy + 8, "micro", C.muted, { align = "center", w = cw })
    Typo.draw(c[2], cx, sy + 26, "numSm", C.goldHi, { align = "center", w = cw, bold = true })
  end
  local ty = sy + 66
  if d.implemented then
    Typo.draw("LEVEL 1", px + 150, ty, "micro", C.muted, { bold = true })
    Typo.draw("YOUR LV " .. rec.level, px + 260, ty, "micro", C.cyan, { bold = true })
    ty = ty + 20
    for _, s in ipairs(STAT) do
      local a = statLine(d, s, 1)
      if a then
        Typo.draw(s[2], px, ty, "micro", C.text2, { bold = true })
        Typo.draw(a, px + 150, ty, "label", C.text, { bold = true })
        Typo.draw(statLine(d, s, rec.level), px + 260, ty, "label", C.cyan, { bold = true })
        ty = ty + 22
      end
    end
  end
  local state = not d.implemented and "IN DEVELOPMENT" or (not rec.unlocked and ("UNLOCK: " .. Catalog.unlockText(d):upper()) or nil)
  if state then Typo.draw(state, px, y + h - 92, "label", C.amber, { fit = true, w = pw, bold = true }) end
  UI.button("pl_equip", px, y + h - 60, pw, 40, state and "NOT AVAILABLE" or "EQUIP " .. d.name,
    function() choosePower(d) end, { style = "primary", enabled = state == nil })
end

function PL.draw(onBack)
  Anim.enterScreen("power_lab")
  local dt = Anim.dt()
  if PL.noticeT > 0 then PL.noticeT = math.max(0, PL.noticeT - dt) end
  for k, v in pairs(PL.flash) do PL.flash[k] = math.max(0, v - dt) end
  local prof, tm, t = Profile.get(), team(), Anim.time()
  local res = Prog.specialists(prof, tm)

  UI.background("lab", T.mode.powers, { dark = 0.84, atmosphere = 0.9 })
  local top = UI.header("SPECIALISTS  ·  KICK-OFF, WORLD CUP, CAREER", "POWER LAB", {
    icon = "powerlab", accent = T.mode.powers,
    rightPill = tm and ("Q  " .. (tm.name or "?"):upper() .. "  E") or "NO TEAM",
  })
  local pad, gap = T.padX, 20
  local bottom = UI.contentBottom()
  local pw = math.floor((UI.W - pad * 2 - gap * 2) / 3)
  for i, spec in ipairs(Catalog.SPECIALISTS) do
    local x = pad + (i - 1) * (pw + gap)
    drawPanel(i, spec, x, top + 6, pw, bottom - top - 6, prof, res, t)
  end
  if PL.picker then drawPicker(prof, t) end

  if PL.notice and PL.noticeT > 0 and lg then
    local nw = 520
    local nx = math.floor((UI.W - nw) / 2)
    UI.set(C.base, 0.94); lg.rectangle("fill", nx, top - 40, nw, 32, 16, 16)
    UI.set(C.gold); lg.rectangle("line", nx + 0.5, top - 39.5, nw - 1, 31, 16, 16)
    Typo.draw(PL.notice, nx, top - 32, "label", C.goldHi, { align = "center", w = nw, bold = true, fit = true })
  end

  if PL.picker then
    UI.footer({ { "UP/DOWN", "POWER" }, { "ENTER", "EQUIP" }, { "ESC", "CLOSE" } }, { "CLOSE", function() PL.picker = nil end })
  else
    UI.footer({ { "ARROWS", "SPECIALIST" }, { "ENTER", "CHANGE" }, { "Q / E", "TEAM" }, { "ESC", "BACK" } }, { "BACK", onBack })
  end
end

return PL
