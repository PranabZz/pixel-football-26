-- In-match pause menu: header (teams, score, clock, formation, subs), left navigation, and one panel per
-- section. Panels only call real match APIs; this file handles navigation, input routing and drawing.
--   PM.open(match)                      when the match is paused
--   PM.draw(match, tick, ctx)           ctx = { diffName, hasReplay, teamCol, gkCol, textCol }
--   PM.key(match, k, ctx) -> action     action: "resume" | "quit" | "replay" | "diff+" | "diff-" | nil
--   PM.pointer(match, kind, ux, uy, ctx) kind: "press" | "move" | "release"  (mouse and touch, UI canvas coords)
local Match = require("src.gameplay.match.match")
local Pix   = require("src.ui.pixfont")
local C     = require("src.ui.pause.common")
local SI    = require("src.input.skill_input")
local Icons = require("src.ui.icons")
local Anim  = require("src.ui.anim")

local PANELS = {
  team      = require("src.ui.pause.team_panel"),
  formation = require("src.ui.pause.formation_panel"),
  tactics   = require("src.ui.pause.tactics_panel"),
  subs      = require("src.ui.pause.subs_panel"),
}

local PM = {}
PM.NAV = {
  { id = "resume",    label = "RESUME",      icon = "play" },
  { id = "team",      label = "TEAM",        icon = "squad" },
  { id = "formation", label = "FORMATION",   icon = "tactics" },
  { id = "tactics",   label = "TACTICS",     icon = "controls" },
  { id = "subs",      label = "SUBSTITUTES", icon = "sub" },
  { id = "settings",  label = "SETTINGS",    icon = "settings" },
  { id = "quit",      label = "QUIT MATCH",  icon = "back" },
}
PM.state = { nav = 1, section = "team", focus = "nav", panel = {}, drag = nil, confirmQuit = false }

function PM.open(match)
  local s = PM.state
  s.forMatch = match
  s.nav, s.section, s.focus, s.drag, s.confirmQuit, s.pending = 2, "team", "nav", nil, false, nil
  for id, P in pairs(PANELS) do s.panel[id] = {}; P.open(match, s.panel[id]) end
end

function PM.openSection(match, id)
  local s = PM.state
  for i, n in ipairs(PM.NAV) do if n.id == id then s.nav = i end end
  s.section, s.focus = id, "panel"
  if PANELS[id] then PANELS[id].open(match, s.panel[id]) end
end

function PM.update(dt)
  local f = PM.state.panel.formation
  if f then PANELS.formation.update(f, dt) end
end

local function clockText(match)
  local displayLimit = ((match.scheduledDuration or (2 * match.half)) / (2 * match.half)) * 90
  local totalSec = math.min(displayLimit * 60, math.floor((match.clock / (2 * match.half)) * 90 * 60))
  return ("%02d:%02d"):format(math.floor(totalSec / 60), totalSec % 60)
end

local function header(match, ctx)
  local col, UW = C.col, C.UW
  C.set(col.surface); C.rect(0, 0, UW, 24)
  C.set(col.line); C.rect(0, 24, UW, 1)
  Pix.arcadeTitle("PAUSED", 8, 5, 2, "left")
  local a, b = match.teams[1], match.teams[2]
  local cx = UW / 2
  C.set(ctx.teamCol); C.rect(cx - 74, 6, 4, 13)
  C.set(ctx.oppCol or col.text2); C.rect(cx + 70, 6, 4, 13)
  C.text(a.short or "", cx - 66, 9, col.text, "left", 40)
  C.text(("%d - %d"):format(match.score[1], match.score[2]), cx - 20, 9, col.gold, "center", 40)
  C.text(b.short or "", cx + 26, 9, col.text, "right", 40)
  C.text(clockText(match), UW - 88, 4, col.text, "right", 80)
  C.text((a.formation or "4-4-2") .. "  SUBS " .. (match.substitutionsUsed[1] or 0) .. "/3", UW - 128, 14, col.text2, "right", 120)
end

local SKILL_ROWS = {
  { key = "doubleTap", label = "DOUBLE-TAP TIME", fmt = "%.2fS" },
  { key = "dirThreshold", label = "SKILL DIRECTION", fmt = "%.2f" },
  { key = "padDeadZone", label = "PAD DEAD ZONE", fmt = "%.2f" },
  { key = "flickOn", label = "PAD FLICK FORCE", fmt = "%.2f" },
}
local function stepSetting(row, dir)
  if row == 1 then PM.state.pending = (dir > 0) and "diff+" or "diff-"; return end
  SI.adjust(SKILL_ROWS[row - 1].key, dir)
  SI.save()
end

local function settings(match, x, y, w, ctx)
  local col = C.col
  local row = PM.state.setRow or 1
  local focus = PM.state.focus == "panel"
  C.text("DIFFICULTY", x, y + 6, (focus and row == 1) and col.gold or col.text2)
  C.button(x + 80, y, 18, 18, "<", function() stepSetting(1, -1) end)
  C.text(ctx.diffName or "", x + 100, y + 6, col.text, "center", 80)
  C.button(x + 182, y, 18, 18, ">", function() stepSetting(1, 1) end)
  C.button(x, y + 24, 120, 18, "INSTANT REPLAY", function() PM.state.pending = "replay" end, { disabled = not ctx.hasReplay })
  C.button(x + 128, y + 24, 120, 18, "TOUCH CONTROLS", function() PM.state.pending = "touch" end)
  C.text("SKILL MOVES", x, y + 50, col.text2)
  for i, r in ipairs(SKILL_ROWS) do
    local ry = y + 60 + (i - 1) * 14
    C.text(r.label, x, ry + 3, (focus and row == i + 1) and col.gold or col.text)
    C.button(x + 100, ry, 14, 12, "<", function() stepSetting(i + 1, -1) end)
    C.text(r.fmt:format(SI.settings[r.key]), x + 116, ry + 3, col.text, "center", 44)
    C.button(x + 162, ry, 14, 12, ">", function() stepSetting(i + 1, 1) end)
  end
  local keys = {
    "ARROWS MOVE  SHIFT SPRINT  S PASS  X THROUGH",
    "D LOB/CROSS/SLIDE  A SHOOT  E CURL  Q SWITCH",
    "SKILL: SHIFT x2 + ARROW (NO ARROW = KNOCK-ON)",
    "TOUCH: SPRINT x2 + STICK   PAD: FLICK R-STICK",
    "F POWER   P / ESC PAUSE",
  }
  for i, l in ipairs(keys) do C.text(l, x, y + 122 + (i - 1) * 11, col.text) end
end

local function quitBox(x, y, w)
  local col = C.col
  Pix.box(x, y, w, 70, col.raised, col.redHi)
  C.text("QUIT THIS MATCH?", x, y + 10, col.text, "center", w)
  C.text("THE RESULT WILL NOT COUNT", x, y + 22, col.text2, "center", w)
  C.button(x + 10, y + 42, w / 2 - 15, 20, "KEEP PLAYING", function() PM.state.confirmQuit = false end)
  C.button(x + w / 2 + 5, y + 42, w / 2 - 15, 20, "QUIT", function() PM.state.pending = "quit" end, { kind = "danger" })
end

function PM.draw(match, tick, ctx)
  local s, col = PM.state, C.col
  if s.forMatch ~= match then PM.open(match) end
  C.reset()
  -- Dimmed gameplay shines through behind this translucent broadcast plate
  C.set(col.base, 0.58); C.rect(0, 0, C.UW, C.UH)
  header(match, ctx)
  -- navigation rail with pixel-art icons & animated focus bar
  local nx, ny, nw, nh = 6, 30, 90, 26
  local targetY = ny + (s.nav - 1) * (nh + 3)
  local barY = Anim.damp("pause_nav_y", targetY, 20)
  for i, n in ipairs(PM.NAV) do
    local by = ny + (i - 1) * (nh + 3)
    local active = (s.section == n.id)
    local focus = (s.focus == "nav" and s.nav == i)
    local kind = (n.id == "resume") and "primary" or ((n.id == "quit") and "danger" or nil)
    local fill = (kind == "primary" and col.green) or (kind == "danger" and col.red) or (active and col.hover) or col.surface
    local border = focus and col.gold or (active and col.lineHi or col.line)
    Pix.box(nx, by, nw, nh, { fill[1], fill[2], fill[3], 0.92 }, border)
    if n.icon then
      Icons.draw(n.icon, nx + 6, by + 5, 16, { tint = focus and col.gold or col.text })
    end
    local tc = (kind == "primary") and col.ink or (focus and col.gold or col.text)
    Pix.print(C.fit(n.label, nw - 26), nx + 24, by + 9, 1, tc, "left", nw - 26)
    C.hit(nx, by, nw, nh, function()
      s.nav = i
      if n.id == "resume" then s.pending = "resume"
      elseif n.id == "quit" then s.confirmQuit, s.section = true, "quit"
      else PM.openSection(match, n.id); s.focus = "nav" end
    end)
  end
  if s.focus == "nav" then
    C.set(col.gold); C.rect(nx, math.floor(barY) + 3, 2, nh - 6)
  end
  -- content glass panel
  local cx, cy, cw, ch = nx + nw + 8, 30, C.UW - nx - nw - 14, C.UH - 36
  C.set(col.surface, 0.92); C.rect(cx - 2, cy - 2, cw + 4, ch + 4)
  C.set(s.focus == "panel" and col.gold or col.lineHi); C.lg().rectangle("line", cx - 1.5, cy - 1.5, cw + 3, ch + 3)
  local P = PANELS[s.section]
  if P then P.draw(match, s.panel[s.section], cx + 2, cy + 2, cw - 4, ch - 4, ctx)
  elseif s.section == "settings" then settings(match, cx + 6, cy + 6, cw - 12, ctx)
  elseif s.section == "quit" then quitBox(cx + (cw - 220) / 2, cy + 50, 220) end
end

local function take()
  local a = PM.state.pending
  PM.state.pending = nil
  return a
end

function PM.key(match, k, ctx)
  local s = PM.state
  if s.confirmQuit then
    if k == "return" or k == "kpenter" or k == "y" then return "quit" end
    if k == "escape" or k == "n" or k == "backspace" then s.confirmQuit, s.section = false, "team"; return nil end
    return nil
  end
  if s.focus == "panel" then
    if k == "escape" or k == "backspace" then s.focus = "nav"; return nil end
    local P = PANELS[s.section]
    if P and P.key(match, s.panel[s.section], k) then return take() end
    if s.section == "settings" then
      local n = #SKILL_ROWS + 1
      if k == "up" or k == "down" then s.setRow = ((s.setRow or 1) - 1 + (k == "down" and 1 or -1)) % n + 1; return nil end
      if k == "left" or k == "right" then stepSetting(s.setRow or 1, (k == "right") and 1 or -1); return take() end
    end
    if k == "left" then s.focus = "nav" end
    return take()
  end
  -- navigation column
  if k == "up" then s.nav = (s.nav - 2) % #PM.NAV + 1
  elseif k == "down" then s.nav = s.nav % #PM.NAV + 1
  elseif k == "escape" or k == "p" then return "resume"
  elseif k == "return" or k == "kpenter" or k == "space" or k == "right" then
    local n = PM.NAV[s.nav]
    if n.id == "resume" then return "resume" end
    if n.id == "quit" then s.confirmQuit, s.section = true, "quit"; return nil end
    PM.openSection(match, n.id)
  end
  return take()
end

-- Mouse/touch. Drags (formation tokens) follow the pointer until release.
function PM.pointer(match, kind, ux, uy, ctx)
  local s = PM.state
  if kind == "press" then
    local h = C.hitAt(ux, uy)
    if h then
      if h.fn then h.fn(ux, uy) end
      if h.drag then s.drag = h.drag end
    end
  elseif kind == "move" then
    if s.drag and s.drag.move then s.drag.move(ux, uy) end
  elseif kind == "release" then
    if s.drag and s.drag.release then s.drag.release(ux, uy) end
    s.drag = nil
  end
  return take()
end

return PM
