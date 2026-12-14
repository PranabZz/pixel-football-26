-- Training Ground UI (mobile-first touch cards + clean in-session HUD overlay).
local Pix = require("src.ui.pixfont")
local Training = require("src.gameplay.training.training")

local UI = {}

-- Top-bar button rects in 640x360 virtual canvas coordinates (updated during drawOverlay)
UI._playBtns = {}

local function addPlayBtn(id, x, y, w, h, fn)
  UI._playBtns[#UI._playBtns + 1] = { id = id, x = x, y = y, w = w, h = h, fn = fn }
end

function UI.drawMenu(progress, UW, UH, MenuUI, onTutorial, onLessons, onFreeRoam, onBack)
  Pix.ditherBg(UW, UH)
  Pix.box(0, 0, UW, 32, { 0.05, 0.09, 0.17, 1 }, nil)
  love.graphics.setColor(0.24, 0.88, 0.56, 1)
  love.graphics.rectangle("fill", 0, 31, UW, 2)
  Pix.arcadeTitle("TRAINING GROUND", 0, 7, 2, "center", UW, { 0.45, 0.98, 0.68, 1 }, { 0.08, 0.46, 0.28, 1 })

  local done = Training.completedCount(progress)
  local total = #Training.LESSONS
  local cardW, cardH = 190, 128
  local leftX, rightX, cardY = 18, UW - 18 - cardW, 46

  -- Card 1: TUTORIAL
  MenuUI.button("tr_tut", leftX, cardY, cardW, cardH, "", onTutorial, { style = "primary" })
  Pix.arcadeTitle("TUTORIAL", leftX, cardY + 12, 2, "center", cardW, { 0.46, 0.90, 1, 1 }, { 0.10, 0.40, 0.85, 1 })
  Pix.print("7 GUIDED LESSONS", leftX, cardY + 38, 1, { 0.92, 0.96, 1, 1 }, "center", cardW, true)
  Pix.print("PASS · SHOOT · CHIP", leftX, cardY + 52, 1, { 0.72, 0.84, 0.96, 1 }, "center", cardW)
  Pix.print("THROUGH · DEFEND · FK", leftX, cardY + 64, 1, { 0.72, 0.84, 0.96, 1 }, "center", cardW)
  local progCol = (done >= total) and { 0.34, 0.96, 0.56, 1 } or { 1.0, 0.88, 0.28, 1 }
  Pix.box(leftX + 26, cardY + 82, cardW - 52, 16, { 0.06, 0.12, 0.22, 1 }, progCol)
  Pix.print(("%d / %d COMPLETED"):format(done, total), leftX + 26, cardY + 87, 1, progCol, "center", cardW - 52, true)
  local cta = (done > 0 and done < total) and "RESUME LESSON >" or (done >= total and "REPLAY TUTORIAL >" or "START TUTORIAL >")
  Pix.print(cta, leftX, cardY + 108, 1, { 1, 0.95, 0.40, 1 }, "center", cardW, true)

  -- Card 2: FREE ROAM
  MenuUI.button("tr_free", rightX, cardY, cardW, cardH, "", onFreeRoam, { style = "accent" })
  Pix.arcadeTitle("FREE ROAM", rightX, cardY + 12, 2, "center", cardW, { 1.0, 0.86, 0.30, 1 }, { 0.76, 0.38, 0.06, 1 })
  Pix.print("OPEN PRACTICE PITCH", rightX, cardY + 38, 1, { 0.96, 0.96, 1, 1 }, "center", cardW, true)
  Pix.print("DRIBBLE · SHOOT · CHIP", rightX, cardY + 52, 1, { 0.86, 0.88, 0.96, 1 }, "center", cardW)
  Pix.print("FREE KICKS & CORNERS", rightX, cardY + 64, 1, { 0.86, 0.88, 0.96, 1 }, "center", cardW)
  Pix.box(rightX + 26, cardY + 82, cardW - 52, 16, { 0.14, 0.10, 0.04, 1 }, { 0.98, 0.76, 0.22, 1 })
  Pix.print("7 DRILL PRESETS", rightX + 26, cardY + 87, 1, { 1, 0.90, 0.42, 1 }, "center", cardW - 52, true)
  Pix.print("ENTER PITCH >", rightX, cardY + 108, 1, { 0.46, 0.98, 0.64, 1 }, "center", cardW, true)

  -- Lesson selector shortcut button below Tutorial card
  MenuUI.button("tr_list", leftX, cardY + cardH + 8, cardW, 24, "SELECT LESSON (1-7)", onLessons, { style = "default" })

  MenuUI.navBar("TAP A MODE TO BEGIN PRACTICE", "< BACK", onBack)
end

function UI.drawLessons(progress, UW, UH, MenuUI, onStartLesson, onBack)
  Pix.ditherBg(UW, UH)
  Pix.box(0, 0, UW, 28, { 0.05, 0.09, 0.17, 1 }, nil)
  love.graphics.setColor(0.32, 0.82, 1, 1)
  love.graphics.rectangle("fill", 0, 27, UW, 2)
  Pix.print("SELECT TUTORIAL LESSON", 0, 10, 1, { 0.55, 0.92, 1, 1 }, "center", UW, true)

  local cols = 2
  local bw, bh, gapX, gapY = 192, 36, 10, 6
  local startX = math.floor((UW - (cols * bw + gapX)) / 2)
  local startY = 36
  for i, lesson in ipairs(Training.LESSONS) do
    local col = (i - 1) % cols
    local row = math.floor((i - 1) / cols)
    local bx = startX + col * (bw + gapX)
    local by = startY + row * (bh + gapY)
    local done = Training.isCompleted(progress, lesson.id)
    MenuUI.button("tr_l_" .. i, bx, by, bw, bh, "", function() onStartLesson(i) end,
      { style = done and "primary" or "default" })
    Pix.print(("%d. %s"):format(i, lesson.title), bx + 8, by + 7, 1, { 1, 1, 1, 1 }, "left", bw - 56, true)
    Pix.print(Pix.fit(lesson.brief, bw - 16, 1, 1), bx + 8, by + 21, 1, { 0.72, 0.86, 0.98, 1 }, "left", bw - 16)
    if done then
      Pix.box(bx + bw - 42, by + 6, 36, 11, { 0.08, 0.42, 0.22, 1 }, { 0.36, 0.98, 0.58, 1 })
      Pix.print("DONE", bx + bw - 42, by + 8, 1, { 0.78, 1, 0.84, 1 }, "center", 36)
    end
  end

  MenuUI.navBar("TAP ANY LESSON TO PLAY OR REPLAY", "< BACK", onBack)
end

function UI.drawDone(progress, UW, UH, MenuUI, onFreeRoam, onReplay, onMenu)
  Pix.ditherBg(UW, UH)
  Pix.arcadeTitle("TUTORIAL", 0, 34, 3, "center", UW, { 0.46, 0.98, 0.68, 1 }, { 0.08, 0.48, 0.26, 1 })
  Pix.arcadeTitle("COMPLETED!", 0, 68, 3, "center", UW, { 1.0, 0.90, 0.30, 1 }, { 0.76, 0.36, 0.06, 1 })
  Pix.print("YOU MASTERED ALL 7 FOOTBALL SKILLS!", 0, 112, 1, { 0.92, 0.96, 1, 1 }, "center", UW, true)
  Pix.print("READY FOR FREE ROAM OR MATCHDAY", 0, 126, 1, { 0.68, 0.86, 1, 1 }, "center", UW)

  MenuUI.button("td_free", UW/2 - 140, 148, 134, 32, "FREE ROAM >", onFreeRoam, { style = "accent" })
  MenuUI.button("td_rep",  UW/2 + 6,   148, 134, 32, "REPLAY LESSONS", onReplay, { style = "primary" })

  MenuUI.navBar("ALL 7 LESSONS SAVED", nil, nil, "MAIN MENU >", onMenu)
end

-- In-session lightweight Training Ground HUD (drawn on 640x360 pixel canvas)
function UI.drawOverlay(session, VW, VH, tick, onExit, onDone)
  UI._playBtns = {}
  if not session then return end

  if session.mode == "tutorial" then
    local lesson = Training.currentLesson(session)
    if not lesson then return end
    -- Compact top instruction bar (never obscures touch controls at bottom!)
    local barW = VW - 16
    Pix.box(8, 6, barW, 38, { 0.05, 0.09, 0.17, 0.90 }, { 0.28, 0.84, 1.0, 0.95 })
    local header = ("LESSON %d OF %d  ·  %s"):format(session.lessonIdx, #Training.LESSONS, lesson.title)
    Pix.print(header, 16, 11, 1, { 1.0, 0.90, 0.30, 1 }, "left", 360, true)
    Pix.print(lesson.brief, 16, 22, 1, { 1, 1, 1, 1 }, "left", 420, true)
    Pix.print(lesson.controlHint, 16, 33, 1, { 0.56, 0.92, 1, 1 }, "left", 420)

    -- Compact top-right touch action buttons: RETRY, SKIP, EXIT
    local btns = {
      { id = "retry", lbl = "RETRY", x = VW - 178, w = 52, col = { 0.14, 0.28, 0.46, 0.95 }, brd = { 0.46, 0.82, 1, 1 },
        fn = function() Training.startLesson(session, session.lessonIdx) end },
      { id = "skip",  lbl = "SKIP",  x = VW - 122, w = 52, col = { 0.24, 0.20, 0.10, 0.95 }, brd = { 1, 0.82, 0.28, 1 },
        fn = function()
          if Training.skipLesson(session) and onDone then onDone() end
        end },
      { id = "exit",  lbl = "EXIT",  x = VW - 66,  w = 52, col = { 0.36, 0.10, 0.14, 0.95 }, brd = { 1, 0.44, 0.48, 1 },
        fn = onExit },
    }
    for _, b in ipairs(btns) do
      Pix.box(b.x, 12, b.w, 24, b.col, b.brd)
      Pix.print(b.lbl, b.x, 20, 1, { 1, 1, 1, 1 }, "center", b.w, true)
      addPlayBtn(b.id, b.x, 12, b.w, 24, b.fn)
    end

    -- Immediate success feedback banner + NEXT button
    if session.lessonSuccess then
      local bw, bh = 310, 62
      local bx, by = math.floor((VW - bw) / 2), 62
      Pix.box(bx, by, bw, bh, { 0.06, 0.22, 0.14, 0.95 }, { 0.34, 0.98, 0.58, 1 })
      Pix.print("SUCCESS!", bx, by + 8, 1, { 0.45, 1.0, 0.64, 1 }, "center", bw, true)
      Pix.print(session.successMsg, bx, by + 21, 1, { 1, 1, 1, 1 }, "center", bw, true)
      local nextLbl = (session.lessonIdx < #Training.LESSONS) and "NEXT LESSON >" or "FINISH TUTORIAL >"
      local nbx, nby, nbw, nbh = bx + 65, by + 35, bw - 130, 21
      Pix.box(nbx, nby, nbw, nbh, { 0.14, 0.54, 0.30, 1 }, { 0.60, 1, 0.72, 1 })
      Pix.print(nextLbl, nbx, nby + 6, 1, { 1, 1, 1, 1 }, "center", nbw, true)
      addPlayBtn("next", nbx, nby, nbw, nbh, function()
        if Training.advanceAfterSuccess(session) and onDone then onDone() end
      end)
    end
  else
    -- FREE ROAM: zero timer, zero scoreboard — clean practice strip at top!
    local sc = Training.SCENARIOS[session.scenarioIdx] or Training.SCENARIOS[1]
    Pix.box(8, 6, VW - 16, 28, { 0.05, 0.09, 0.16, 0.88 }, { 0.98, 0.78, 0.24, 0.92 })
    Pix.print("FREE ROAM", 16, 12, 1, { 1.0, 0.88, 0.30, 1 }, "left", 90, true)
    Pix.print(sc.name, 16, 22, 1, { 0.74, 0.92, 1, 1 }, "left", 140)

    local btns = {
      { id = "sc_prev", lbl = "<",      x = 166, w = 24, col = { 0.12, 0.20, 0.34, 0.95 }, brd = { 0.50, 0.82, 1, 1 },
        fn = function() Training.cycleScenario(session, -1) end },
      { id = "sc_next", lbl = "DRILL >",x = 194, w = 68, col = { 0.12, 0.20, 0.34, 0.95 }, brd = { 0.50, 0.82, 1, 1 },
        fn = function() Training.cycleScenario(session, 1) end },
      { id = "rst_ball",lbl = "RESET BALL", x = 268, w = 92, col = { 0.12, 0.30, 0.22, 0.95 }, brd = { 0.40, 0.94, 0.60, 1 },
        fn = function() Training.resetBall(session.match) end },
      { id = "rst_pos", lbl = "RESET POS",  x = 366, w = 88, col = { 0.16, 0.26, 0.44, 0.95 }, brd = { 0.46, 0.82, 1, 1 },
        fn = function() Training.resetPositions(session.match, session) end },
      { id = "exit",    lbl = "MENU",       x = VW - 68, w = 54, col = { 0.36, 0.10, 0.14, 0.95 }, brd = { 1, 0.44, 0.48, 1 },
        fn = onExit },
    }
    for _, b in ipairs(btns) do
      Pix.box(b.x, 9, b.w, 22, b.col, b.brd)
      Pix.print(b.lbl, b.x, 16, 1, { 1, 1, 1, 1 }, "center", b.w, true)
      addPlayBtn(b.id, b.x, 9, b.w, 22, b.fn)
    end
  end
end

-- Map a screen tap (sx, sy) to 640x360 virtual canvas and invoke any matching top-bar button.
-- Returns true if consumed so touch controls below never trigger accidentally!
function UI.handlePlayTap(sx, sy, sw, sh, isMobile, ox, oy, scale)
  local vx, vy
  if isMobile then
    vx, vy = sx * (640 / math.max(1, sw)), sy * (360 / math.max(1, sh))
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

return UI
