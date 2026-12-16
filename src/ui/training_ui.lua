-- Training Ground UI.
--  Menus (1280x720 HD UI via components.lua): hub with six sections, section lists.
--  In-session overlay (match canvas, VW x VH): lesson brief, step bar, feedback, demo badge,
--  skill-game HUD + results, drill HUD with opposition level, free-training bar.
local Pix      = require("src.ui.pixfont")
local Th       = require("src.ui.theme")
local Typo     = require("src.ui.typography")
local Anim     = require("src.ui.anim")
local Icons    = require("src.ui.icons")
local HD       = require("src.ui.components")
local Training = require("src.gameplay.training.training")
local Progress = require("src.gameplay.training.progress")
local MenuUI   = require("src.ui.menu_ui")

local UI = {}
local C = Th.col
local ACCENT = Th.mode.tr
local lg = love and love.graphics

UI.sel = 1            -- keyboard focus on the current menu
UI.items = {}         -- { fn } in focus order, rebuilt every draw
UI._playBtns = {}     -- in-session buttons (match-canvas coords)

UI.SECTIONS = {
  { id = "academy",   title = "TUTORIAL ACADEMY",   icon = "training",     sub = "Learn every control step by step with live guidance." },
  { id = "skills",    title = "SKILL GAMES",        icon = "achievements", sub = "Scored arcade challenges with Bronze, Silver & Gold medals." },
  { id = "attacking", title = "ATTACKING PRACTICE", icon = "attack",       sub = "Passing combos, overlapping runs, finishing & crosses." },
  { id = "defending", title = "DEFENDING PRACTICE", icon = "defence",      sub = "Jockeying, standing tackles, marking & 1v1 keeper." },
  { id = "setpiece",  title = "SET-PIECE PRACTICE", icon = "fixtures",     sub = "Direct free kicks, corners and penalty shootouts." },
  { id = "free",      title = "FREE TRAINING",      icon = "kickoff",      sub = "Open pitch sandbox with instant tactical presets." },
}
UI.level = "active"

local MEDAL_COL = { gold = Th.hex("#F5C533"), silver = Th.hex("#CBD5E1"), bronze = Th.hex("#D98A4E") }

local function item(fn) UI.items[#UI.items + 1] = fn; return #UI.items end
local function focused(i) return UI.sel == i end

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

---------------------------------------------------------------- hub (HD 1280x720)
function UI.drawHub(prog, onSection, onBack)
  Anim.enterScreen("training_hub")
  UI.items, UI.cols = {}, 3
  HD.background("training", ACCENT, { dark = 0.84, atmosphere = 0.9 })
  local pct = math.floor(Training.overallProgress(prog) * 100 + 0.5)
  local top = HD.header("PRACTICE ARENA  ·  ACADEMY & DRILLS", "TRAINING GROUND", {
    icon = "training", accent = ACCENT, rightPill = ("PROGRESS %d%%"):format(pct),
  })

  local pad = Th.padX
  local bottom = HD.contentBottom()
  local gap = 18
  local statsBarH = 56
  local cw = math.floor((HD.W - pad * 2 - 2 * gap) / 3)
  local ch = math.floor((bottom - top - statsBarH - gap - 16) / 2)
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
    local x, y = pad + col * (cw + gap), top + row * (ch + gap)
    local idx = item(function() onSection(sec.id) end)
    local id = "tr_sec_" .. i
    local f = focused(idx) or MenuUI.hoverId == id

    HD.panel(x, y, cw, ch, {
      fill = f and C.cardHover or C.card,
      border = f and C.gold or C.lineHi,
      accent = ACCENT,
      focus = focused(idx),
      radius = 14,
      spine = "left",
    })

    Icons.badge(sec.icon, x + 20, y + 20, 48, ACCENT, { radius = 12, iconSize = 32 })
    Typo.draw(sec.title, x + 82, y + 24, "h3", f and C.goldHi or C.text, { fit = true, w = cw - 98, bold = true })
    Typo.wrap(sec.sub, x + 20, y + 80, cw - 40, "bodySm", C.text2, { maxLines = 2 })

    if sec.id == "academy" then
      HD.xpBar("tr_acad", x + 20, y + ch - 46, cw - 40, 8, Training.completedCount(prog) / math.max(1, #Training.LESSONS), { color = ACCENT })
    end
    Typo.draw(stat[sec.id], x + 20, y + ch - 28, "label", ACCENT, { bold = true })
    MenuUI.register(id, x, y, cw, ch, function() UI.sel = idx; onSection(sec.id) end)
  end

  -- Accuracy telemetry strip
  local sy = bottom - statsBarH
  HD.panel(pad, sy, HD.W - pad * 2, statsBarH, { fill = C.surfaceGlass, border = C.lineHi, radius = 12, spine = false })
  local passPct = s.passAtt > 0 and math.floor(100 * s.passComp / s.passAtt + 0.5) or 0
  local shotPct = s.shots > 0 and math.floor(100 * s.onTarget / s.shots + 0.5) or 0
  Icons.draw("statistics", pad + 18, sy + 16, 24, { tint = ACCENT })
  Typo.draw(("PASS ACCURACY  %d%% (%d/%d)     ·     SHOTS ON TARGET  %d%% (%d/%d)     ·     TRAINING GOALS  %d"):format(
    passPct, s.passComp, s.passAtt, shotPct, s.onTarget, s.shots, s.goals),
    pad + 54, sy + 19, "label", C.text)

  HD.footer({ { "ARROWS", "MOVE" }, { "ENTER", "OPEN" }, { "ESC", "BACK" } }, { "BACK", onBack })
end

---------------------------------------------------------------- section lists (HD 1280x720)
function UI.drawList(section, prog, actions)
  Anim.enterScreen("training_list_" .. tostring(section))
  UI.items = {}
  HD.background("training", ACCENT, { dark = 0.84, atmosphere = 0.85 })
  local title, icon = "TRAINING", "training"
  for _, s in ipairs(UI.SECTIONS) do if s.id == section then title, icon = s.title, s.icon end end
  local top = HD.header("TRAINING GROUND", title, { icon = icon, accent = ACCENT })

  local pad = Th.padX
  local bottom = HD.contentBottom()
  local bodyW = HD.W - pad * 2

  if section == "academy" then
    UI.cols = 2
    local cw = math.floor((bodyW - 18) / 2)
    local rows = math.ceil(#Training.LESSONS / 2)
    local rh = math.min(68, math.floor((bottom - top) / math.max(1, rows)))
    for i, l in ipairs(Training.LESSONS) do
      local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
      local x, y = pad + col * (cw + 18), top + row * rh
      local done = Training.isCompleted(prog, l.id)
      local idx = item(function() actions.lesson(i) end)
      local id = "tr_l_" .. i
      local f = focused(idx) or MenuUI.hoverId == id
      HD.panel(x, y, cw, rh - 10, {
        fill = f and C.cardHover or C.card, border = f and C.gold or (done and C.greenHi or C.line),
        accent = done and C.greenHi or ACCENT, focus = focused(idx), radius = 10, spine = "left",
      })
      Typo.draw(("%02d  %s"):format(i, l.title), x + 18, y + 10, "h3", f and C.goldHi or C.text, { fit = true, w = cw - 110, bold = true })
      Typo.draw(#l.steps .. " STEPS", x + 18, y + 34, "micro", C.text2)
      if done then
        Icons.draw("check", x + cw - 38, y + 16, 22, { tint = C.greenHi })
      end
      MenuUI.register(id, x, y, cw, rh - 10, function() UI.sel = idx; actions.lesson(i) end)
    end
  elseif section == "skills" then
    UI.cols = 1
    local rh = math.min(82, math.floor((bottom - top) / math.max(1, #Training.GAMES)))
    for i, G in ipairs(Training.GAMES) do
      local y = top + (i - 1) * rh
      local rec = prog.games[G.id]
      local idx = item(function() actions.game(G.id) end)
      local id = "tr_g_" .. i
      local f = focused(idx) or MenuUI.hoverId == id
      HD.panel(pad, y, bodyW, rh - 12, {
        fill = f and C.cardHover or C.card, border = f and C.gold or C.lineHi, accent = ACCENT, focus = focused(idx), radius = 12, spine = "left",
      })
      Icons.draw("achievements", pad + 20, y + math.floor((rh - 12 - 28) / 2), 28, { tint = (rec and MEDAL_COL[rec.medal]) or C.muted })
      Typo.draw(G.title, pad + 62, y + 12, "h3", f and C.goldHi or C.text, { bold = true })
      Typo.draw(G.desc, pad + 62, y + 36, "bodySm", C.text2, { fit = true, w = bodyW - 360 })
      local bestTxt = rec and ("BEST " .. rec.best) or "NOT PLAYED"
      Typo.draw(bestTxt, pad + bodyW - 260, y + 14, "numSm", rec and C.goldHi or C.muted, { align = "right", w = 236, bold = true })
      Typo.draw(("BRONZE %d · SILVER %d · GOLD %d"):format(G.medals[1], G.medals[2], G.medals[3]),
        pad + bodyW - 320, y + 38, "micro", C.text2, { align = "right", w = 296 })
      MenuUI.register(id, pad, y, bodyW, rh - 12, function() UI.sel = idx; actions.game(G.id) end)
    end
  elseif section == "free" then
    UI.cols = 1
    local rh = math.min(64, math.floor((bottom - top) / math.max(1, #Training.SCENARIOS)))
    for i, sc in ipairs(Training.SCENARIOS) do
      local y = top + (i - 1) * rh
      local idx = item(function() actions.free(sc.id) end)
      HD.button("tr_f_" .. i, pad, y, bodyW, rh - 10, sc.name, function() UI.sel = idx; actions.free(sc.id) end, {
        focused = focused(idx), icon = "kickoff", accent = ACCENT,
      })
    end
  else
    UI.cols = 1
    local list = Training.DRILLS.SECTIONS[section].list
    local hasLevels = list[1] and list[1].levels
    if hasLevels then
      local idx = item(function()
        local ids = {}
        for _, l in ipairs(Training.LEVELS) do ids[#ids + 1] = l.id end
        local cur = 1
        for k, id in ipairs(ids) do if id == UI.level then cur = k end end
        UI.level = ids[(cur % #ids) + 1]
      end)
      HD.stepper("tr_lvl", pad, top, bodyW, 44, "OPPOSITION LEVEL", Training.levelName(UI.level), focused(idx),
        function()
          local ids = {}
          for _, l in ipairs(Training.LEVELS) do ids[#ids + 1] = l.id end
          local cur = 1
          for k, id in ipairs(ids) do if id == UI.level then cur = k end end
          UI.level = ids[(cur - 2) % #ids + 1]
        end,
        function()
          local ids = {}
          for _, l in ipairs(Training.LEVELS) do ids[#ids + 1] = l.id end
          local cur = 1
          for k, id in ipairs(ids) do if id == UI.level then cur = k end end
          UI.level = ids[(cur % #ids) + 1]
        end, nil, { icon = "tactics", labelW = 240, accent = ACCENT })
      top = top + 56
    end
    local rh = math.min(72, math.floor((bottom - top) / math.max(1, #list)))
    for i, d in ipairs(list) do
      local y = top + (i - 1) * rh
      local rec = prog.drills[d.id]
      local idx = item(function() actions.drill(d.id, UI.level) end)
      local id = "tr_d_" .. i
      local f = focused(idx) or MenuUI.hoverId == id
      HD.panel(pad, y, bodyW, rh - 10, {
        fill = f and C.cardHover or C.card, border = f and C.gold or C.lineHi, accent = ACCENT, focus = focused(idx), radius = 12, spine = "left",
      })
      Typo.draw(d.title, pad + 20, y + 10, "h3", f and C.goldHi or C.text, { bold = true })
      Typo.draw(d.desc, pad + 20, y + 34, "bodySm", C.text2, { fit = true, w = bodyW - 220 })
      Typo.draw(rec and ("%d / %d"):format(rec.succ, rec.att) or "NEW", pad + bodyW - 160, y + 18, "numSm", rec and C.greenHi or C.muted, { align = "right", w = 136, bold = true })
      MenuUI.register(id, pad, y, bodyW, rh - 10, function() UI.sel = idx; actions.drill(d.id, UI.level) end)
    end
  end
  UI.sel = math.max(1, math.min(UI.sel, #UI.items))
  HD.footer({ { "ARROWS", "MOVE" }, { "ENTER", "START" }, { "ESC", "BACK" } }, { "BACK", actions.back })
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
