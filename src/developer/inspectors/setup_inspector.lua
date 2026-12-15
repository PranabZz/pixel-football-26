-- Dev Mode section 13: Team Selection / Kit / Match Setup / World Cup Power-Up / Skill-Move inspectors.
-- Everything runs on SANDBOX copies: its own team-selection table, kit selections, an in-memory World Cup
-- that is never saved, and the isolated dev match. The real World Cup save is only ever READ.
local Kits    = require("src.data.kits")
local Nations = require("src.data.nations")
local Env     = require("src.data.environment")
local Format  = require("src.competitions.match_format")
local WC      = require("src.competitions.worldcup")
local TeamSel = require("src.ui.team_selection")
local Skills  = require("src.gameplay.players.skills.skill_moves")
local SkillInspector = require("src.developer.inspectors.skill_inspector")

local I = { page = 1, log = "", a = 1, b = 2, sel = TeamSel.new(), cursor = 1, kitChoice = {}, wc = nil, last = nil }
I.PAGES = { "TEAMS", "KITS", "SETUP", "WC POWERS", "SKILLS" }

local function nations() return Nations.all() end
local function sandboxWC()
  if not I.wc then
    I.wc = WC.new(nations(), nations()[1], { size = 32, halfSecs = 120 })
    I.last = nil
  end
  return I.wc
end
local function nextUserFixture(w)
  for _, g in ipairs(w.groups) do
    for _, f in ipairs(g.matches) do
      if not f.played and (f.homeId == w.userId or f.awayId == w.userId) then return f end
    end
  end
end
local function recordUser(w, f, us, them)
  local home = f.homeId == w.userId
  return w:recordMatch(f, home and us or them, home and them or us, {})
end

---------------------------------------------------------------- pages (each returns text lines)
local P = {}

function P.TEAMS(button, x, y)
  local all = nations()
  local s = I.sel
  local t = all[I.cursor]
  button(x, y, 110, 26, "< Cursor", false, function() I.cursor = (I.cursor - 2) % #all + 1 end)
  button(x + 116, y, 110, 26, "Cursor >", false, function() I.cursor = I.cursor % #all + 1 end)
  button(x + 232, y, 120, 26, "Tap = Pick", false, function() TeamSel.pick(s, t); I.log = "picked " .. t.short .. " for " .. s.side end)
  button(x + 358, y, 120, 26, "Switch Side", false, function() TeamSel.setSide(s, s.side == "team" and "opponent" or "team") end)
  button(x + 484, y, 120, 26, "Confirm", false, function()
    local ok, why = TeamSel.canConfirm(s)
    I.log = ok and "CONFIRM OK -> next step" or ("CONFIRM BLOCKED: " .. why)
  end)
  button(x + 610, y, 90, 26, "Reset", false, function() I.sel = TeamSel.new(); I.log = "reset" end)
  local ok, why = TeamSel.canConfirm(s)
  return {
    ("Cursor: %s (%s)  OVR %s"):format(t.name, t.short, tostring(t.ratings and t.ratings.ovr)),
    ("Active side: %s"):format(s.side),
    ("Your team: %s   Opponent: %s"):format(s.user and s.user.name or "-", s.opp and s.opp.name or "-"),
    ("Confirm enabled: %s %s   (mirror allowed in Kick-Off: %s)"):format(tostring(ok), why or "", tostring(TeamSel.ALLOW_MIRROR)),
  }
end

function P.KITS(button, x, y, match)
  local all = nations()
  local A, B = all[I.a], all[I.b]
  button(x, y, 100, 26, "< Team A", false, function() I.a = (I.a - 2) % #all + 1; I.kitChoice = {} end)
  button(x + 106, y, 100, 26, "Team A >", false, function() I.a = I.a % #all + 1; I.kitChoice = {} end)
  button(x + 212, y, 100, 26, "< Team B", false, function() I.b = (I.b - 2) % #all + 1; I.kitChoice = {} end)
  button(x + 318, y, 100, 26, "Team B >", false, function() I.b = I.b % #all + 1; I.kitChoice = {} end)
  button(x + 424, y, 120, 26, "Cycle A kit", false, function() I.kitChoice.home = ((I.kitChoice.home or 1) % 3) + 1 end)
  button(x + 550, y, 120, 26, "Cycle B kit", false, function() I.kitChoice.away = ((I.kitChoice.away or 2) % 3) + 1 end)
  button(x + 676, y, 120, 26, "Force clash", false, function() I.b = I.a; I.kitChoice = { home = 1, away = 1 } end)
  button(x + 802, y, 90, 26, "Auto", false, function() I.kitChoice = {} end)
  local sel = Kits.select(A, B, I.kitChoice)
  local lines = {
    ("%s %s (%s)  vs  %s %s (%s)"):format(A.short, Kits.OUTFIELD_LABELS[sel.homeIndex], sel.home.jersey,
      B.short, Kits.OUTFIELD_LABELS[sel.awayIndex], sel.away.jersey),
    ("Keepers: %s / %s   Referee: %s   valid: %s"):format(sel.gkHome.label, sel.gkAway.label, sel.referee.label, tostring(Kits.valid(sel))),
    ("Third kits: %s %s %s  |  %s %s %s"):format(A.short, Kits.third(A).jersey, Kits.third(A).jerseyStyle,
      B.short, Kits.third(B).jersey, Kits.third(B).jerseyStyle),
  }
  local c = Kits.conflicts(sel)
  lines[#lines + 1] = #c == 0 and "Conflicts: none" or ("Conflicts: " .. table.concat(c, ", "))
  local ks = match and match.kitSelection
  if ks then
    lines[#lines + 1] = ("Dev match kits in use: home %s / away %s / GK %s, %s"):format(
      ks.home and ks.home.jersey or "?", ks.away and ks.away.jersey or "?", ks.gkHome and ks.gkHome.label or "?", ks.gkAway and ks.gkAway.label or "?")
  else
    lines[#lines + 1] = "Dev match kits in use: (dev match uses team defaults)"
  end
  return lines
end

function P.SETUP(button, x, y, match)
  local lines = {}
  local rows = {
    { "Friendly (2 min, draw)", { kickoff = true, halfSecs = 120, drawRule = "draw" } },
    { "Friendly (ET + pens)", { kickoff = true, halfSecs = 240, drawRule = "et_pens" } },
    { "World Cup group", { wc = { stage = "groups", halfSecs = 120 } } },
    { "World Cup knockout", { wc = { stage = "knockout", halfSecs = 120 } } },
    { "World League fixture", { league = { halfSecs = 120, week = 1 } } },
  }
  for _, r in ipairs(rows) do
    local f = Format.of(r[2])
    local bad = (r[2].wc and r[2].wc.stage == "groups" and f.extraTime) or (r[2].wc and r[2].wc.stage == "knockout" and not f.extraTime)
      or (r[2].league and f.penalties)
    lines[#lines + 1] = ("%-24s %-26s halves %dm  ET %-5s pens %-5s %s"):format(r[1], f.title, math.floor(f.halfSecs / 60),
      tostring(f.extraTime), tostring(f.penalties), bad and "RULE VIOLATION" or "ok")
  end
  if match then
    local sid = match.stadiumId or "?"
    local sd = Env.getStadium(sid)
    lines[#lines + 1] = ("Dev match: stadium %s (%s)  venue %s  weather %s  knockout %s  drawRule %s"):format(
      sid, sd and sd.name or "?", tostring(match.venue), tostring(match.weather), tostring(match.knockout), tostring(match.drawRule))
  end
  lines[#lines + 1] = "The setup screen preview and the match both read comp.stadiumIdx; formats come from match_format.lua."
  return lines
end

P["WC POWERS"] = function(button, x, y)
  local w = sandboxWC()
  button(x, y, 130, 26, "+1 goal (win 1-0)", false, function()
    local f = nextUserFixture(w)
    if f then recordUser(w, f, 1, 0); I.last = f; I.log = "recorded 1-0" else I.log = "no group fixture left" end
  end)
  button(x + 136, y, 130, 26, "+5 goals (5-0)", false, function()
    local f = nextUserFixture(w)
    if f then recordUser(w, f, 5, 0); I.last = f; I.log = "recorded 5-0" else I.log = "no group fixture left" end
  end)
  button(x + 272, y, 150, 26, "Reload same result", false, function()
    if not I.last then I.log = "record a result first"; return end
    local ok = recordUser(w, I.last, 9, 0)
    I.log = ok and "DUPLICATE COUNTED (BUG)" or "duplicate refused (fixture already played)"
  end)
  button(x + 428, y, 150, 26, "Save/load roundtrip", false, function()
    local back = WC.deserialize(w:serialize(), nations())
    I.log = ("in-memory roundtrip: goals %d unlocked %s"):format(back and back:userGoals() or -1, tostring(back and back:powersUnlocked()))
  end)
  button(x + 584, y, 100, 26, "Reset", false, function() I.wc = nil; I.log = "sandbox reset" end)
  local real = "no saved World Cup"
  if WC.hasSave() then
    local r = WC.load(nations())   -- read only, never saved back
    if r then real = ("real save (read-only): %d goals, unlocked %s"):format(r:userGoals(), tostring(r:powersUnlocked())) end
  end
  return {
    ("Sandbox nation %s: %d goals  ->  powers unlocked: %s   (needs more than %d)"):format(
      w:userTeam().short, w:userGoals(), tostring(w:powersUnlocked()), WC.POWER_GOALS),
    real,
    "Sandbox World Cup lives in memory only; nothing here touches the save file.",
  }
end

function P.SKILLS(button, x, y, match)
  for i, id in ipairs(Skills.ORDER) do
    button(x + (i - 1) * 112, y, 106, 26, Skills.MOVES[id].label, false, function()
      if not match then return end
      local p = match.ctrl or match:get(1, 10)
      match.phase, match.ball.owner, p.skillCool, p.state = "play", p, 0, "run"
      local why = Skills.blocked(match, p)
      local ok = not why and Skills.start(match, p, id, 1, "dev", nil, "forced")
      I.log = ok and ("started " .. id) or ("rejected: " .. tostring(why))
    end)
  end
  button(x + #Skills.ORDER * 112, y, 120, 26, "Random x50", false, function()
    if not match then return end
    local p = match.ctrl or match:get(1, 10)
    local counts, save = {}, p.lastSkill
    for _ = 1, 50 do
      local r = Skills.choose(match, p, p.dirx or 1, p.diry or 0)
      if r then counts[r.id] = (counts[r.id] or 0) + 1; p.lastSkill = r.id end
    end
    p.lastSkill = save
    local out = {}
    for k, v in pairs(counts) do out[#out + 1] = k .. "=" .. v end
    table.sort(out)
    I.log = "forward input x50: " .. table.concat(out, " ")
  end)
  local lines = match and SkillInspector.lines(match, require("src.input.skill_input")) or { "no dev match" }
  local rej = {}
  for _, e in ipairs(match and match.skillLog or {}) do
    if e.kind == "rejected" then rej[#rej + 1] = (e.reason or "?") end
  end
  lines[#lines + 1] = "recent rejections: " .. (#rej > 0 and table.concat(rej, " | ", math.max(1, #rej - 3)) or "-")
  return lines
end

---------------------------------------------------------------- draw
function I.draw(match, x, y, w, button)
  local lg = love.graphics
  for i, name in ipairs(I.PAGES) do
    button(x + (i - 1) * 124, y, 118, 24, name, I.page == i, function() I.page = i; I.log = "" end)
  end
  local lines = P[I.PAGES[I.page]](button, x, y + 34, match) or {}
  lg.setColor(0.9, 0.95, 1, 1)
  for i, l in ipairs(lines) do lg.print(l, x, y + 72 + (i - 1) * 18) end
  lg.setColor(1, 0.85, 0.4, 1)
  lg.print(I.log, x, y + 76 + #lines * 18)
end

return I
