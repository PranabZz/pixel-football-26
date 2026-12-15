-- Training Ground UI.
--  Menus (426x240 UI canvas, Kit components): hub with six sections, section lists.
--  In-session overlay (match canvas, VW x VH): lesson brief, step bar, feedback, demo badge,
--  skill-game HUD + results, drill HUD with opposition level, free-training bar.
-- Every button registers a hit rect (mouse + touch) and keyboard focus works on menus (UI.key).
local Pix      = require("src.ui.pixfont")
local Kit      = require("src.ui.kit")
local Th       = require("src.ui.theme")
local Training = require("src.gameplay.training.training")
local Progress = require("src.gameplay.training.progress")
local MenuUI   = require("src.ui.menu_ui")

local UI = {}
local C = Th.col
local UW, UH = Th.UW, Th.UH
local ACCENT = Th.mode.tr

UI.sel = 1            -- keyboard focus on the current menu
UI.items = {}         -- { fn } in focus order, rebuilt every draw
UI._playBtns = {}     -- in-session buttons (match-canvas coords)

UI.SECTIONS = {
  { id = "academy",   title = "TUTORIAL ACADEMY",   sub = { "LEARN EVERY CONTROL", "STEP BY STEP" } },
  { id = "skills",    title = "SKILL GAMES",        sub = { "SCORED CHALLENGES", "BRONZE SILVER GOLD" } },
  { id = "attacking", title = "ATTACKING PRACTICE", sub = { "COMBOS  RUNS", "FINISHING  CROSSES" } },
  { id = "defending", title = "DEFENDING PRACTICE", sub = { "JOCKEY  TACKLE", "MARK  KEEPER 1V1" } },
  { id = "setpiece",  title = "SET-PIECE PRACTICE", sub = { "FREE KICKS  CORNERS", "PENALTIES" } },
  { id = "free",      title = "FREE TRAINING",      sub = { "OPEN PITCH", "PICK A PRESET" } },
}
UI.level = "active"   -- opposition chosen on practice lists

local MEDAL_COL = { gold = Th.hex("#F2C230"), silver = Th.hex("#C9D3E0"), bronze = Th.hex("#C98A4B") }

local function item(fn) UI.items[#UI.items + 1] = fn; return #UI.items end
local function focused(i) return UI.sel == i end

-- Keyboard on menus: up/down/left/right move focus, enter activates. Returns true if handled.
function UI.key(k, cols)
  local n = #UI.items
  if n == 0 then return false end
  cols = cols or UI.cols or 1
  if k == "down" then UI.sel = math.min(n, UI.sel + cols)
  elseif k == "up" then UI.sel = math.max(1, UI.sel - cols)
  elseif k == "right" then UI.sel = math.min(n, UI.sel + 1)
  elseif k == "left" then UI.sel = math.max(1, UI.sel - 1)
  elseif k == "return" or k == "kpenter" or k == "space" then
    local fn = UI.items[UI.sel]; if fn then fn() end
  else return false end
  return true
end

local function medalChip(x, y, medal)
  local c = MEDAL_COL[medal] or C.muted
  Kit.set(c); Kit.rect(x, y, 9, 9)
  Kit.set(C.base); Kit.rect(x + 3, y + 3, 3, 3)
end

---------------------------------------------------------------- hub
function UI.drawHub(prog, onSection, onBack)
  UI.items, UI.cols = {}, 3
  Kit.background()
  local pct = math.floor(Training.overallProgress(prog) * 100 + 0.5)
  Kit.header("TRAINING GROUND", "TRAINING GROUND", ("PROGRESS %d%%"):format(pct))
  local m, gap = Th.margin, 8
  local cw = math.floor((UW - 2 * m - 2 * gap) / 3)
  local top = Th.headerH + 8
  local ch = math.floor((Kit.contentBottom() - top - gap - 30) / 2)
  local s = prog.stats
  local stat = {
    academy = ("%d / %d LESSONS"):format(Training.completedCount(prog), #Training.LESSONS),
    skills = ("%d / %d MEDALS"):format(Progress.medalCount(prog), #Training.GAMES),
    attacking = ("%d DRILLS"):format(#Training.DRILLS.attacking),
    defending = ("%d DRILLS"):format(#Training.DRILLS.defending),
    setpiece = ("%d DRILLS"):format(#Training.DRILLS.setpiece),
    free = ("%d PRESETS"):format(#Training.SCENARIOS),
  }
  for i, sec in ipairs(UI.SECTIONS) do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    local x, y = m + col * (cw + gap), top + row * (ch + gap)
    local idx = item(function() onSection(sec.id) end)
    local f = focused(idx)
    Kit.panel(x, y, cw, ch, { focus = f, fill = f and C.hover or C.surface })
    Kit.set(ACCENT); Kit.rect(x, y, 2, ch)
    Kit.text(Kit.fit(sec.title, cw - 12), x + 8, y + 8, f and C.gold or C.text)
    Kit.text(Kit.fit(sec.sub[1], cw - 12), x + 8, y + 22, C.text2)
    Kit.text(Kit.fit(sec.sub[2], cw - 12), x + 8, y + 32, C.text2)
    Kit.text(Kit.fit(stat[sec.id], cw - 12), x + 8, y + ch - 14, ACCENT)
    if sec.id == "academy" then
      local bw = cw - 16
      Kit.set(C.base); Kit.rect(x + 8, y + ch - 24, bw, 4)
      Kit.set(ACCENT); Kit.rect(x + 8, y + ch - 24, math.floor(bw * Training.completedCount(prog) / #Training.LESSONS), 4)
    end
    MenuUI.register("tr_sec_" .. i, x, y, cw, ch, function() UI.sel = idx; onSection(sec.id) end)
  end
  -- accuracy strip (real totals from training sessions)
  local y = top + 2 * ch + gap + 6
  local passPct = s.passAtt > 0 and math.floor(100 * s.passComp / s.passAtt + 0.5) or 0
  local shotPct = s.shots > 0 and math.floor(100 * s.onTarget / s.shots + 0.5) or 0
  Kit.text(("PASSING ACCURACY %d%%  (%d/%d)     SHOTS ON TARGET %d%%  (%d/%d)     GOALS %d"):format(
    passPct, s.passComp, s.passAtt, shotPct, s.onTarget, s.shots, s.goals), m, y, C.text2)
  Kit.footer({ { "ARROWS", "MOVE" }, { "ENTER", "OPEN" }, { "ESC", "BACK" } }, { "< BACK", onBack })
end

---------------------------------------------------------------- section lists
local function levelRow(y, onChange)
  local w = 200
  local x = UW - Th.margin - w
  local idx = item(function() onChange(1) end)
  Kit.stepper("tr_lvl", x, y, w, 14, "OPPOSITION", Training.levelName(UI.level), focused(idx),
    function() onChange(-1) end, function() onChange(1) end, nil, 70)
end

-- section: id from UI.SECTIONS. actions: { lesson(i), game(id), drill(id, level), free(scenarioId), back() }
function UI.drawList(section, prog, actions)
  UI.items = {}
  Kit.background()
  local title = "TRAINING"
  for _, s in ipairs(UI.SECTIONS) do if s.id == section then title = s.title end end
  Kit.header("TRAINING GROUND", title)
  local m = Th.margin
  local top = Th.headerH + 6
  local bottom = Kit.contentBottom()

  if section == "academy" then
    UI.cols = 2
    local cw = math.floor((UW - 2 * m - 8) / 2)
    local rows = math.ceil(#Training.LESSONS / 2)
    local rh = math.floor((bottom - top) / rows)
    for i, l in ipairs(Training.LESSONS) do
      local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
      local x, y = m + col * (cw + 8), top + row * rh
      local done = Training.isCompleted(prog, l.id)
      local idx = item(function() actions.lesson(i) end)
      Kit.button("tr_l_" .. i, x, y, cw, rh - 3, "", function() UI.sel = idx; actions.lesson(i) end, { focused = focused(idx) })
      Kit.text(("%2d  %s"):format(i, l.title), x + 6, y + 4, focused(idx) and C.gold or C.text)
      Kit.text(#l.steps .. " STEPS", x + 6, y + rh - 13, C.muted)
      if done then Kit.text("DONE", x + cw - 30, y + 4, C.greenHi) end
    end
  elseif section == "skills" then
    UI.cols = 1
    local rh = math.floor((bottom - top) / #Training.GAMES)
    for i, G in ipairs(Training.GAMES) do
      local y = top + (i - 1) * rh
      local rec = prog.games[G.id]
      local idx = item(function() actions.game(G.id) end)
      Kit.button("tr_g_" .. i, m, y, UW - 2 * m, rh - 3, "", function() UI.sel = idx; actions.game(G.id) end, { focused = focused(idx) })
      Kit.text(G.title, m + 8, y + 5, focused(idx) and C.gold or C.text)
      Kit.text(Kit.fit(G.desc:upper(), UW - 2 * m - 150), m + 8, y + 16, C.text2)
      local rx = UW - m - 132
      medalChip(rx, y + 5, rec and rec.medal)
      Kit.text(rec and ("BEST " .. rec.best) or "NOT PLAYED", rx + 14, y + 6, rec and C.text or C.muted)
      if rec and rec.bestTime then Kit.text(("BEST TIME %.1fs"):format(rec.bestTime), rx + 14, y + 16, C.text2) end
      Kit.text(("B%d S%d G%d"):format(G.medals[1], G.medals[2], G.medals[3]), rx + 14, y + (rec and rec.bestTime and 26 or 16), C.muted)
    end
  elseif section == "free" then
    UI.cols = 1
    local rh = math.min(22, math.floor((bottom - top) / #Training.SCENARIOS))
    for i, sc in ipairs(Training.SCENARIOS) do
      local y = top + (i - 1) * rh
      local idx = item(function() actions.free(sc.id) end)
      Kit.button("tr_f_" .. i, m, y, UW - 2 * m, rh - 3, sc.name, function() UI.sel = idx; actions.free(sc.id) end, { focused = focused(idx) })
    end
  else
    UI.cols = 1
    local list = Training.DRILLS.SECTIONS[section].list
    local hasLevels = list[1] and list[1].levels
    if hasLevels then
      levelRow(top, function(dir)
        local ids = {}
        for _, l in ipairs(Training.LEVELS) do ids[#ids + 1] = l.id end
        local i = 1
        for k, id in ipairs(ids) do if id == UI.level then i = k end end
        UI.level = ids[(i - 1 + dir) % #ids + 1]
      end)
      Kit.text("AI OPPONENTS", m, top + 4, C.muted)
      top = top + 18
    end
    local rh = math.min(26, math.floor((bottom - top) / #list))
    for i, d in ipairs(list) do
      local y = top + (i - 1) * rh
      local rec = prog.drills[d.id]
      local idx = item(function() actions.drill(d.id, UI.level) end)
      Kit.button("tr_d_" .. i, m, y, UW - 2 * m, rh - 3, "", function() UI.sel = idx; actions.drill(d.id, UI.level) end, { focused = focused(idx) })
      Kit.text(d.title, m + 8, y + 4, focused(idx) and C.gold or C.text)
      if rh >= 25 then Kit.text(Kit.fit(d.desc:upper(), 270), m + 8, y + 13, C.muted) end
      Kit.text(rec and ("%d / %d"):format(rec.succ, rec.att) or "-", UW - m - 70, y + 4, rec and C.text2 or C.muted, "right", 60)
      if hasLevels and not Training.levelAllowed(d, UI.level) then
        Kit.text(Training.levelName(d.levels[1]), UW - m - 70, y + 13, C.muted, "right", 60)
      end
    end
  end
  UI.sel = math.max(1, math.min(UI.sel, #UI.items))
  Kit.footer({ { "ARROWS", "MOVE" }, { "ENTER", "START" }, { "ESC", "BACK" } }, { "< BACK", actions.back })
end

---------------------------------------------------------------- in-session overlay (match canvas)
local function addBtn(id, x, y, w, h, fn) UI._playBtns[#UI._playBtns + 1] = { id = id, x = x, y = y, w = w, h = h, fn = fn } end
local BLUE = { 0.05, 0.09, 0.17, 0.92 }
local function btn(id, x, y, w, h, label, fn, primary)
  Pix.box(x, y, w, h, primary and { 0.12, 0.50, 0.30, 0.96 } or { 0.12, 0.18, 0.30, 0.95 }, primary and { 0.55, 1, 0.70, 1 } or { 0.42, 0.62, 0.90, 1 })
  Pix.print(label, x, y + math.floor((h - 7) / 2), 1, { 1, 1, 1, 1 }, "center", w, true)
  addBtn(id, x, y, w, h, fn)
end

-- top-right row of small buttons; list = { {label, fn, primary} }, returns left edge used
local function topButtons(VW, list)
  local x = VW - 8
  for i = #list, 1, -1 do
    local b = list[i]
    local w = Pix.width(b[1], 1) + 14
    x = x - w
    btn("top_" .. i, x, 10, w, 18, b[1], b[2], b[3])
    x = x - 4
  end
  return x
end

local function feedback(sess, VW)
  local t = sess.toast
  if not t then return end
  local w = math.min(VW - 40, Pix.width(t.text, 1) + 40)
  local x, y = math.floor((VW - w) / 2), 58
  local good = t.good
  Pix.box(x, y, w, 22, good and { 0.06, 0.30, 0.16, 0.95 } or { 0.36, 0.08, 0.10, 0.95 }, good and { 0.45, 1, 0.62, 1 } or { 1, 0.45, 0.48, 1 })
  Pix.print(t.text, x, y + 8, 1, { 1, 1, 1, 1 }, "center", w, true)
end

local function centerCard(VW, VH, w, h)
  local x, y = math.floor((VW - w) / 2), math.floor((VH - h) / 2) - 10
  Pix.box(x, y, w, h, { 0.04, 0.07, 0.13, 0.95 }, { 0.25, 0.82, 0.75, 1 })
  return x, y
end

-- cb = { exit(), done() } ; isMobile lays the brief card a little taller.
function UI.drawOverlay(sess, VW, VH, tick, cb)
  UI._playBtns = {}
  if not sess then return end
  local m = sess.match
  local exit = cb.exit

  if sess.mode == "tutorial" then
    local lesson = Training.currentLesson(sess)
    local step = Training.currentStep(sess)
    if sess.phase == "brief" then
      local w, h = math.min(VW - 40, 420), 236
      local x, y = centerCard(VW, VH, w, h)
      Pix.print(("LESSON %d OF %d"):format(lesson.num, #Training.LESSONS), x + 14, y + 12, 1, { 0.45, 0.95, 0.85, 1 })
      Pix.arcadeTitle(lesson.title, x + 14, y + 24, 2, "left", w - 28)
      Pix.printWrapped(lesson.objective:upper(), x + 14, y + 50, 1, { 1, 1, 1, 1 }, "left", w - 28, 2)
      local yy = y + 72
      Pix.print("HOW TO", x + 14, yy, 1, { 1, 0.85, 0.3, 1 }); yy = yy + 11
      for _, ln in ipairs(lesson.howto) do Pix.print(Pix.fit("- " .. ln, w - 28, 1, 1), x + 14, yy, 1, { 0.80, 0.88, 1, 1 }); yy = yy + 10 end
      yy = yy + 4
      Pix.print("STEPS", x + 14, yy, 1, { 1, 0.85, 0.3, 1 }); yy = yy + 11
      for i, s in ipairs(lesson.steps) do Pix.print(Pix.fit(i .. ". " .. s.text, w - 28, 1, 1), x + 14, yy, 1, { 0.80, 0.88, 1, 1 }); yy = yy + 10 end
      local by = y + h - 28
      btn("start", x + w - 104, by, 92, 20, "START >", function() Training.begin(sess) end, true)
      if step and step.demo then btn("demo", x + w - 214, by, 104, 20, "WATCH DEMO", function() Training.demo(sess) end) end
      btn("skipl", x + 12, by, 60, 20, "SKIP", function() if Training.skipLesson(sess) and cb.done then cb.done() end end)
      btn("exit", x + 76, by, 56, 20, "MENU", exit)
      return
    end
    if sess.phase == "complete" then
      local w, h = 300, 96
      local x, y = centerCard(VW, VH, w, h)
      Pix.arcadeTitle(sess.lessonSuccess and "LESSON COMPLETE" or "LESSON FINISHED", x, y + 12, 2, "center", w)
      Pix.printWrapped(sess.lessonSuccess and (lesson.title .. " SAVED TO YOUR PROGRESS") or sess.successMsg, x + 12, y + 38, 1, { 1, 1, 1, 1 }, "center", w - 24, 2)
      local last = sess.lessonIdx >= #Training.LESSONS
      btn("next", x + w - 132, y + h - 30, 120, 20, last and "FINISH >" or "NEXT LESSON >", function()
        if Training.advanceAfterSuccess(sess) and cb.done then cb.done() end end, true)
      btn("replay", x + 12, y + h - 30, 70, 20, "REPLAY", function() Training.startLesson(sess, sess.lessonIdx) end)
      btn("exit", x + 88, y + h - 30, 56, 20, "MENU", exit)
      return
    end
    -- step bar
    local left = topButtons(VW, {
      { "DEMO", function() Training.demo(sess) end },
      { "RETRY", function() Training.retry(sess) end },
      { "SKIP", function() Training.skipStep(sess) end },
      { "MENU", exit },
    })
    Pix.box(8, 6, left - 12, 40, BLUE, { 0.28, 0.84, 1.0, 0.95 })
    local head = ("%d  %s  ·  STEP %d/%d"):format(lesson.num, lesson.title, sess.stepIdx, #lesson.steps)
    Pix.print(Pix.fit(head, left - 30, 1, 1), 16, 11, 1, { 1.0, 0.90, 0.30, 1 }, "left", left - 30, true)
    Pix.print(Pix.fit(step.text, left - 70, 1, 1), 16, 22, 1, { 1, 1, 1, 1 }, "left", left - 30, true)
    Pix.print(Pix.fit(step.hint or "", left - 30, 1, 1), 16, 33, 1, { 0.56, 0.92, 1, 1 }, "left", left - 30)
    if step.need then
      Pix.print(("%d/%d"):format(math.min(step.need, sess.st.n or 0), step.need), left - 50, 22, 1, { 0.45, 1, 0.64, 1 }, "right", 40, true)
    end
    if sess.phase == "demo" then
      local pulse = (math.floor(tick * 3) % 2 == 0)
      Pix.box(VW / 2 - 40, 52, 80, 16, { 0.40, 0.08, 0.10, 0.95 }, pulse and { 1, 0.5, 0.5, 1 } or { 0.7, 0.3, 0.3, 1 })
      Pix.print("DEMO", VW / 2 - 40, 57, 1, { 1, 1, 1, 1 }, "center", 80, true)
      return
    end
    feedback(sess, VW)
    return
  end

  if sess.mode == "game" then
    local G, g = sess.game, sess.g
    if sess.phase == "brief" or sess.phase == "result" then
      local w, h = math.min(VW - 40, 380), 176
      local x, y = centerCard(VW, VH, w, h)
      Pix.arcadeTitle(G.title, x, y + 12, 2, "center", w)
      local rec = sess.progress.games[G.id]
      if sess.phase == "brief" then
        Pix.printWrapped(G.desc:upper(), x + 14, y + 38, 1, { 1, 1, 1, 1 }, "center", w - 28, 2)
        local yy = y + 62
        for _, r in ipairs(G.rules) do Pix.print("- " .. r, x + 30, yy, 1, { 0.80, 0.88, 1, 1 }); yy = yy + 11 end
        Pix.print(("BRONZE %d   SILVER %d   GOLD %d"):format(G.medals[1], G.medals[2], G.medals[3]), x, y + h - 52, 1, { 1, 0.85, 0.3, 1 }, "center", w)
        Pix.print(rec and ("YOUR BEST " .. rec.best) or "FIRST ATTEMPT", x, y + h - 40, 1, { 0.6, 0.7, 0.85, 1 }, "center", w)
        btn("start", x + w - 104, y + h - 28, 92, 20, "START >", function() Training.begin(sess) end, true)
      else
        local md = g.medal
        Pix.arcadeTitle(tostring(g.score), x, y + 42, 3, "center", w)
        Pix.print(md and (md:upper() .. " MEDAL") or "NO MEDAL", x, y + 80, 1, MEDAL_COL[md] or { 0.7, 0.7, 0.8, 1 }, "center", w, true)
        Pix.print(g.newBest and "NEW PERSONAL BEST!" or ("BEST " .. (rec and rec.best or g.score)), x, y + 94, 1, { 1, 1, 1, 1 }, "center", w)
        local acc = g.att > 0 and math.floor(100 * g.hit / g.att + 0.5) or 0
        Pix.print(("SUCCESS %d/%d  (%d%%)   TIME %.1fs"):format(g.hit, g.att, acc, g.time), x, y + 108, 1, { 0.6, 0.8, 1, 1 }, "center", w)
        local nextMd = (not md and "BRONZE " .. G.medals[1]) or (md == "bronze" and "SILVER " .. G.medals[2]) or (md == "silver" and "GOLD " .. G.medals[3]) or nil
        if nextMd then Pix.print("NEXT: " .. nextMd, x, y + 122, 1, { 0.6, 0.7, 0.85, 1 }, "center", w) end
        btn("retry", x + w - 104, y + h - 28, 92, 20, "RETRY", function() Training.begin(sess) end, true)
      end
      btn("exit", x + 12, y + h - 28, 56, 20, "MENU", exit)
      return
    end
    local left = topButtons(VW, { { "RESTART", function() Training.begin(sess) end }, { "MENU", exit } })
    Pix.box(8, 6, left - 12, 30, BLUE, { 0.25, 0.82, 0.75, 0.95 })
    Pix.print(G.title, 16, 11, 1, { 1.0, 0.90, 0.30, 1 }, "left", 200, true)
    local clock = G.time and ("TIME %d"):format(math.max(0, math.ceil(G.time - g.time))) or ("%d / %d"):format(g.round, G.rounds)
    Pix.print(clock, 16, 22, 1, { 0.56, 0.92, 1, 1 })
    Pix.print("SCORE " .. g.score, left - 120, 11, 1, { 1, 1, 1, 1 }, "right", 110, true)
    local md = Training.GAMES.medal(G, g.score)
    Pix.print(md and md:upper() or "-", left - 120, 22, 1, MEDAL_COL[md] or { 0.5, 0.55, 0.65, 1 }, "right", 110)
    feedback(sess, VW)
    return
  end

  if sess.mode == "drill" then
    local d = sess.drill
    local list = {}
    if d.levels then list[#list + 1] = { "OPP: " .. Training.levelName(sess.level), function() Training.cycleLevel(sess, 1) end } end
    list[#list + 1] = { "RESET", function() Training.resetUnit(sess) end }
    list[#list + 1] = { "MENU", exit }
    local left = topButtons(VW, list)
    Pix.box(8, 6, left - 12, 30, BLUE, { 0.25, 0.82, 0.75, 0.95 })
    Pix.print(Pix.fit(d.title, left - 90, 1, 1), 16, 11, 1, { 1.0, 0.90, 0.30, 1 }, "left", left - 30, true)
    Pix.print(Pix.fit(d.desc:upper(), left - 30, 1, 1), 16, 22, 1, { 0.80, 0.88, 1, 1 })
    Pix.print(("%d / %d"):format(sess.succ, sess.att), left - 60, 11, 1, { 0.45, 1, 0.64, 1 }, "right", 50, true)
    feedback(sess, VW)
    return
  end

  -- free training
  local sc = Training.SCENARIOS[sess.scenarioIdx] or Training.SCENARIOS[1]
  local left = topButtons(VW, {
    { "<", function() Training.cycleScenario(sess, -1) end },
    { "NEXT >", function() Training.cycleScenario(sess, 1) end },
    { "RESET BALL", function() Training.resetBall(m) end },
    { "RESET", function() Training.resetUnit(sess) end },
    { "MENU", exit },
  })
  Pix.box(8, 6, left - 12, 30, BLUE, { 0.98, 0.78, 0.24, 0.92 })
  Pix.print("FREE TRAINING", 16, 11, 1, { 1.0, 0.88, 0.30, 1 }, "left", 140, true)
  Pix.print(sc.name, 16, 22, 1, { 0.74, 0.92, 1, 1 }, "left", 140)
end

-- Map a tap to the match canvas and run the matching overlay button. Returns true if consumed
-- (so the touch controls underneath never fire by accident).
function UI.handlePlayTap(sx, sy, sw, sh, isMobile, ox, oy, scale, VW, VH)
  VW, VH = VW or 640, VH or 360
  local vx, vy
  if isMobile then
    vx, vy = sx * (VW / math.max(1, sw)), sy * (VH / math.max(1, sh))
  else
    vx, vy = (sx - (ox or 0)) / math.max(0.01, scale or 1), (sy - (oy or 0)) / math.max(0.01, scale or 1)
  end
  for _, b in ipairs(UI._playBtns) do
    if vx >= b.x - 4 and vx <= b.x + b.w + 4 and vy >= b.y - 4 and vy <= b.y + b.h + 4 then
      if b.fn then b.fn() end
      return true
    end
  end
  return false
end

-- Keyboard shortcuts in a session: ENTER = the card's main button, R retry, N skip, V demo, L level.
function UI.playKey(sess, k, cb)
  if not sess then return false end
  local go = (k == "return" or k == "kpenter")
  if sess.mode == "tutorial" then
    if sess.phase == "brief" and go then Training.begin(sess); return true end
    if sess.phase == "complete" and go then if Training.advanceAfterSuccess(sess) and cb.done then cb.done() end return true end
    if k == "v" then Training.demo(sess); return true end
    if k == "n" then if sess.phase == "brief" then if Training.skipLesson(sess) and cb.done then cb.done() end else Training.skipStep(sess) end return true end
    if k == "r" then Training.retry(sess); return true end
  elseif sess.mode == "game" then
    if (sess.phase == "brief" or sess.phase == "result") and go then Training.begin(sess); return true end
    if k == "r" then Training.begin(sess); return true end
  elseif sess.mode == "drill" then
    if k == "l" then Training.cycleLevel(sess, 1); return true end
    if k == "r" then Training.resetUnit(sess); return true end
  else
    if k == "tab" then Training.cycleScenario(sess, 1); return true end
    if k == "b" then Training.resetBall(sess.match); return true end
    if k == "r" then Training.resetUnit(sess); return true end
  end
  return false
end

return UI
