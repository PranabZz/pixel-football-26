-- game/world_ui.lua — 16-bit pixel UI for Global Nation Picker, World Cup Setup & World Cup Hub (426x240).
local Pix     = require("src.ui.pixfont")
local Match   = require("src.gameplay.match.match")
local Nations = require("src.data.nations")
local MenuUI  = require("src.ui.menu_ui")
local SquadUI = require("src.ui.squad_ui")

local UI = {}
local UW, UH = 426, 240

UI.CONT_TABS = {
  { id = "All",           lbl = "ALL" },
  { id = "Europe",        lbl = "EUR" },
  { id = "South America", lbl = "SAM" },
  { id = "Asia",          lbl = "ASI" },
  { id = "Africa",        lbl = "AFR" },
  { id = "North America", lbl = "NAM" },
  { id = "Oceania",       lbl = "OCE" },
}

local function halfLabel(idx)
  local opt = Match.HALF_OPTIONS[idx] or Match.HALF_OPTIONS[1]
  return (opt.lbl or "2 MIN") .. " / HALF"
end

---------------------------------------------------------------- Global Nation / Club Picker
-- compareWith: when picking an opponent, the user's team (strip shows a head-to-head).
function UI.drawNationPicker(title, contIdx, list, selIdx, footer, compareWith)
  Pix.ditherBg(UW, UH)
  Pix.arcadeTitle(title or "SELECT NATION", 0, 5, 2, "center", UW)

  -- Continent filter tabs
  local nTabs = #UI.CONT_TABS
  local tw = math.floor((UW - 16 - (nTabs - 1) * 3) / nTabs)
  for i, tab in ipairs(UI.CONT_TABS) do
    local tx = 8 + (i - 1) * (tw + 3)
    local act = (i == contIdx)
    Pix.box(tx, 25, tw, 13, act and { 0.14, 0.44, 0.68, 1 } or { 0.06, 0.10, 0.18, 1 },
      act and { 1, 0.92, 0.24, 1 } or { 0.24, 0.36, 0.54, 1 })
    Pix.print(tab.lbl, tx, 28, 1, act and { 1, 0.94, 0.30, 1 } or { 0.78, 0.88, 0.96, 1 }, "center", tw)
  end

  -- 4x3 paginated grid (12 nations per page)
  local perPage = 12
  local page = math.floor((selIdx - 1) / perPage)
  local startI = page * perPage + 1
  local cw, ch, gx, gy = 98, 42, 6, 5
  local x0, y0 = 10, 43
  for slot = 0, perPage - 1 do
    local idx = startI + slot
    local t = list[idx]
    if t then
      local r, c = math.floor(slot / 4), slot % 4
      local x, y = x0 + c * (cw + gx), y0 + r * (ch + gy)
      local act = (idx == selIdx)
      Pix.box(x, y, cw, ch, act and { 0.14, 0.30, 0.48, 1 } or { 0.06, 0.10, 0.17, 0.96 },
        act and { 1, 0.92, 0.22, 1 } or { 0.22, 0.34, 0.52, 1 })
      Nations.drawFlag(t, x + 5, y + 6, 22, 14)
      Pix.print(t.short, x + 31, y + 9, 1, act and { 1, 0.94, 0.30, 1 } or { 0.94, 0.96, 1, 1 }, "left", 40, true)
      Pix.print(Pix.fit(t.name:upper(), cw - 10, 1, 1), x + 5, y + 24, 1, { 0.86, 0.94, 1, 1 }, "left", cw - 10)
      if t.ratings then SquadUI.badge(x + cw - 27, y + 6, t.ratings.ovr) end -- computed from the squad
    end
  end

  -- Selected team details strip
  local st = list[selIdx] or list[1]
  if st then
    local tac = (Match.TACTICS[st.tactic] and Match.TACTICS[st.tactic].name or "Counter"):upper()
    Pix.box(10, 188, UW - 20, 28, { 0.05, 0.09, 0.16, 0.98 }, { 0.28, 0.78, 0.96, 1 })
    Nations.drawFlag(st, 16, 194, 24, 16)
    Pix.print(Pix.fit(st.name:upper(), 170, 1, 1), 46, 193, 1, { 1, 0.94, 0.28, 1 }, "left", 170, true)
    local totalPages = math.max(1, math.ceil(#list / perPage))
    Pix.print(Pix.fit(("%s %s  PAGE %d/%d"):format(tac, st.formation or "4-3-3", page + 1, totalPages), 170, 1, 1),
      46, 204, 1, { 0.45, 0.90, 1, 1 }, "left", 170)
    if compareWith and compareWith.ratings and st.ratings then
      SquadUI.compareRows(compareWith, st, UW - 196, 189, 186) -- your team vs this opponent
    elseif st.ratings then
      SquadUI.teamStrip(st, UW - 196, 189, 186)
    end
  end

  MenuUI.navBar(footer or "TAB:CONTINENT  ARROWS:PICK  ENTER:OK  ESC:BACK",
    "< BACK", function() love.keypressed("escape") end,
    "CONFIRM >", function() love.keypressed("return") end,
    "NEXT PAGE >", function() love.keypressed("down"); love.keypressed("down"); love.keypressed("down") end)
end

---------------------------------------------------------------- World Cup Setup
function UI.drawWorldCupSetup(cfg, sel, hasSave, allNations)
  Pix.ditherBg(UW, UH)
  Pix.arcadeTitle("WORLD CHAMPIONSHIP", 0, 8, 2, "center", UW)
  Pix.print("INTERNATIONAL GROUP STAGE + KNOCKOUT CUP", 0, 30, 1, { 0.45, 0.92, 1, 1 }, "center", UW, true)

  local nat = allNations[cfg.nationIdx] or allNations[1]
  local diffName = (Match.DIFFICULTIES[Match.DIFF_KEYS[cfg.diffIdx]] or Match.DIFFICULTIES.normal).name:upper()
  local rows = {
    { label = "FORMAT",      val = cfg.size == 48 and "< 48 NATIONS (12 GROUPS + R32) >" or "< 32 NATIONS (8 GROUPS + R16) >" },
    { label = "YOUR NATION", val = "< " .. nat.name:upper() .. " (" .. nat.short .. ") >", nation = nat },
    { label = "MATCH TIME",  val = "< " .. halfLabel(cfg.halfIdx) .. " >" },
    { label = "DIFFICULTY",  val = "< " .. diffName .. " >" },
    { label = "START WORLD CUP", action = "start" },
  }
  if hasSave then rows[#rows + 1] = { label = "RESUME SAVED WORLD CUP", action = "resume" } end

  local rowH = hasSave and 22 or 24
  local y0 = 46
  for i, r in ipairs(rows) do
    local y = y0 + (i - 1) * (rowH + 4)
    local act = (i == sel)
    local fill = act and (r.action == "start" and { 0.10, 0.44, 0.24, 1 } or (r.action == "resume" and { 0.10, 0.34, 0.56, 1 } or { 0.14, 0.32, 0.50, 1 }))
      or { 0.06, 0.10, 0.17, 0.96 }
    local bdr = act and { 1, 0.92, 0.22, 1 } or { 0.26, 0.42, 0.62, 1 }
    Pix.box(16, y, UW - 32, rowH, fill, bdr)
    if r.action then
      Pix.print(r.label, 16, y + math.floor((rowH - 7) / 2), 1, act and { 1, 0.95, 0.32, 1 } or { 0.88, 0.96, 1, 1 }, "center", UW - 32, true)
    else
      Pix.print(r.label, 24, y + math.floor((rowH - 7) / 2), 1, { 0.72, 0.86, 1, 1 }, "left", 104, true)
      if r.nation then Nations.drawFlag(r.nation, 128, y + 4, 20, rowH - 8) end
      Pix.print(Pix.fit(r.val, 240, 1, 1), 152, y + math.floor((rowH - 7) / 2), 1,
        act and { 1, 0.94, 0.28, 1 } or { 0.96, 0.98, 1, 1 }, "right", UW - 176, true)
    end
  end

  MenuUI.navBar("UP/DN:ROW  L/R:EDIT  ENTER:START  ESC:BACK",
    "< BACK", function() love.keypressed("escape") end,
    "START CUP >", function() love.keypressed("return") end)
end

---------------------------------------------------------------- World Cup Hub
function UI.drawWorldCupHub(wc, tab, groupView)
  Pix.ditherBg(UW, UH)
  Pix.box(0, 0, UW, 20, { 0.05, 0.09, 0.16, 1 }, nil)
  Pix.print("WORLD CUP " .. wc.size, 10, 6, 1, { 1, 0.92, 0.26, 1 }, "left", 130, true)
  Pix.print(wc:currentRoundName(), 136, 6, 1, { 0.45, 0.92, 1, 1 }, "center", 180, true)
  local userT = wc:userTeam()
  if userT then
    Nations.drawFlag(userT, UW - 56, 4, 18, 12)
    Pix.print(userT.short, UW - 34, 6, 1, { 1, 0.94, 0.30, 1 }, "left", 28, true)
  end

  local tabs = (wc.stage == "over") and { "GROUPS", "KNOCKOUT", "SCORERS", "ASSISTS", "TROPHY" }
    or { "GROUPS", "KNOCKOUT", "SCORERS", "ASSISTS" }
  local tw = math.floor((UW - 16 - (#tabs - 1) * 4) / #tabs)
  for i, nm in ipairs(tabs) do
    local tx = 8 + (i - 1) * (tw + 4)
    local act = (i == tab)
    Pix.box(tx, 23, tw, 14, act and { 0.12, 0.42, 0.66, 1 } or { 0.06, 0.10, 0.18, 1 },
      act and { 1, 0.92, 0.24, 1 } or { 0.24, 0.36, 0.54, 1 })
    Pix.print(nm, tx, 27, 1, act and { 1, 0.94, 0.30, 1 } or { 0.76, 0.86, 0.96, 1 }, "center", tw, true)
  end

  if tab == 1 then
    local gIdx = math.max(1, math.min(#wc.groups, groupView or wc:userGroupIdx()))
    local g = wc.groups[gIdx]
    Pix.box(8, 42, UW - 16, 15, { 0.08, 0.16, 0.28, 1 }, { 0.30, 0.52, 0.76, 1 })
    Pix.print("<  " .. g.name .. " (" .. gIdx .. "/" .. #wc.groups .. ")  >", 8, 46, 1, { 1, 0.94, 0.30, 1 }, "center", UW - 16, true)
    local rows = wc:groupStandings(gIdx)
    for i, r in ipairs(rows) do
      local y = 62 + (i - 1) * 24
      local isUser = (r.id == wc.userId)
      local qual = (i <= 2)
      Pix.box(10, y, UW - 20, 21, isUser and { 0.12, 0.28, 0.46, 1 } or { 0.06, 0.10, 0.17, 0.96 },
        qual and { 0.26, 0.86, 0.48, 1 } or { 0.20, 0.30, 0.46, 1 })
      Pix.print(tostring(i), 16, y + 7, 1, qual and { 0.45, 1, 0.62, 1 } or { 0.78, 0.86, 0.94, 1 }, "left", 14, true)
      Nations.drawFlag(r.team, 30, y + 4, 20, 13)
      Pix.print(Pix.fit(r.team.name:upper(), 150, 1, 1), 56, y + 7, 1, isUser and { 1, 0.94, 0.30, 1 } or { 0.94, 0.96, 1, 1 }, "left", 150, true)
      Pix.print(("MP:%d  W:%d D:%d L:%d  GD:%+d  PTS:%d"):format(r.mp, r.w, r.d, r.l, r.gd, r.pts),
        208, y + 7, 1, { 0.90, 0.95, 1, 1 }, "right", 198, true)
    end
    -- Show current day's group fixtures below table
    local fy = 164
    for _, f in ipairs(g.matches) do
      if f.day == math.min(3, wc.groupDay) then
        local hT, aT = wc.byId[f.homeId], wc.byId[f.awayId]
        local sc = f.played and (f.hg .. " - " .. f.ag) or "VS"
        Pix.box(10, fy, UW - 20, 21, { 0.05, 0.09, 0.16, 0.96 }, { 0.24, 0.38, 0.58, 1 })
        Pix.print(hT.name:upper(), 18, fy + 7, 1, { 0.94, 0.96, 1, 1 }, "left", 150, true)
        Pix.print(sc, UW / 2 - 24, fy + 7, 1, { 1, 0.92, 0.28, 1 }, "center", 48, true)
        Pix.print(aT.name:upper(), UW - 168, fy + 7, 1, { 0.94, 0.96, 1, 1 }, "right", 150, true)
        fy = fy + 24
      end
    end
  elseif tab == 2 then
    if wc.stage == "groups" then
      Pix.box(24, 92, UW - 48, 42, { 0.06, 0.10, 0.18, 0.96 }, { 0.28, 0.48, 0.72, 1 })
      Pix.print("KNOCKOUT BRACKET UNLOCKS AFTER GROUP STAGE", 24, 109, 1, { 0.86, 0.94, 1, 1 }, "center", UW - 48, true)
    else
      local rd = wc.koRounds[wc.koRound]
      Pix.box(8, 42, UW - 16, 15, { 0.08, 0.16, 0.28, 1 }, { 0.30, 0.52, 0.76, 1 })
      Pix.print(rd and rd.name or "KNOCKOUT", 8, 46, 1, { 1, 0.94, 0.30, 1 }, "center", UW - 16, true)
      local ms = rd and rd.matches or {}
      local shown = math.min(8, #ms)
      local rowH = (shown <= 4) and 32 or 18
      for i = 1, shown do
        local f = ms[i]
        local y = 62 + (i - 1) * (rowH + 2)
        local hT, aT = wc.byId[f.homeId], wc.byId[f.awayId]
        local isU = (f.homeId == wc.userId or f.awayId == wc.userId)
        Pix.box(10, y, UW - 20, rowH, isU and { 0.12, 0.28, 0.46, 1 } or { 0.06, 0.10, 0.17, 0.96 },
          isU and { 1, 0.90, 0.24, 1 } or { 0.22, 0.34, 0.52, 1 })
        local ty = y + math.floor((rowH - 7) / 2)
        Nations.drawFlag(hT, 16, ty - 2, 16, 10)
        Pix.print(Pix.fit(hT.name:upper(), 134, 1, 1), 36, ty, 1, { 0.94, 0.96, 1, 1 }, "left", 134, true)
        local mid = f.played and (f.hg .. "-" .. f.ag .. (f.pens and "P" or "")) or "VS"
        Pix.print(mid, UW / 2 - 26, ty, 1, { 1, 0.92, 0.28, 1 }, "center", 52, true)
        Pix.print(Pix.fit(aT.name:upper(), 134, 1, 1), UW - 170, ty, 1, { 0.94, 0.96, 1, 1 }, "right", 134, true)
        Nations.drawFlag(aT, UW - 32, ty - 2, 16, 10)
      end
    end
  elseif tab == 3 or tab == 4 then
    local isGoals = (tab == 3)
    local rows = isGoals and wc:topScorers(8) or wc:topAssists(8)
    Pix.box(8, 42, UW - 16, 14, { 0.08, 0.16, 0.28, 1 }, { 0.30, 0.52, 0.76, 1 })
    Pix.print(isGoals and "GOLDEN BOOT (GOALS)" or "TOP ASSISTS", 14, 46, 1, { 1, 0.92, 0.28, 1 }, "left", 240, true)
    if #rows == 0 then
      Pix.print("NO STATS RECORDED YET", 0, 110, 1, { 0.84, 0.92, 1, 1 }, "center", UW, true)
    else
      for i, r in ipairs(rows) do
        local y = 60 + (i - 1) * 19
        Pix.box(8, y, UW - 16, 17, { 0.06, 0.10, 0.17, 0.95 }, i == 1 and { 1, 0.84, 0.20, 1 } or { 0.18, 0.28, 0.42, 1 })
        Pix.print(i .. ". " .. r.name:upper(), 14, y + 5, 1, { 0.96, 0.98, 1, 1 }, "left", 210, true)
        Pix.print(r.teamShort, 230, y + 5, 1, { 0.45, 0.90, 1, 1 }, "left", 60)
        Pix.print(tostring(isGoals and r.goals or r.assists), UW - 56, y + 5, 1, { 1, 0.92, 0.28, 1 }, "right", 40, true)
      end
    end
  else
    -- Trophy / Champion Presentation
    local champ = wc.byId[wc.championId]
    local runUp = wc.byId[wc.runnerUpId]
    local third = wc.byId[wc.thirdId]
    local gb = wc:topScorers(1)[1]
    local ta = wc:topAssists(1)[1]
    Pix.box(12, 46, UW - 24, 52, { 0.14, 0.26, 0.44, 1 }, { 1, 0.86, 0.22, 1 })
    Pix.print("WORLD CHAMPIONS", 12, 53, 1, { 1, 0.92, 0.28, 1 }, "center", UW - 24, true)
    if champ then
      Nations.drawFlag(champ, UW / 2 - 74, 68, 28, 18)
      Pix.print(champ.name:upper(), UW / 2 - 40, 72, 2, { 1, 1, 1, 1 }, "left", 200, true)
    end
    Pix.box(12, 106, 196, 44, { 0.06, 0.10, 0.18, 0.96 }, { 0.30, 0.50, 0.72, 1 })
    Pix.print("2ND: " .. (runUp and runUp.name:upper() or "-"), 20, 114, 1, { 0.90, 0.94, 1, 1 }, "left", 180, true)
    Pix.print("3RD: " .. (third and third.name:upper() or "-"), 20, 130, 1, { 0.76, 0.88, 1, 1 }, "left", 180, true)
    Pix.box(218, 106, 196, 44, { 0.06, 0.10, 0.18, 0.96 }, { 0.30, 0.50, 0.72, 1 })
    Pix.print("GOLDEN BOOT: " .. (gb and (gb.name:upper() .. " " .. gb.goals) or "-"), 226, 114, 1, { 1, 0.92, 0.30, 1 }, "left", 180, true)
    Pix.print("TOP ASSISTS: " .. (ta and (ta.name:upper() .. " " .. ta.assists) or "-"), 226, 130, 1, { 0.45, 0.92, 1, 1 }, "left", 180, true)
  end

  local foot = (wc.stage == "over") and "TAB:VIEWS  ENTER:NEW WORLD CUP  ESC:MENU"
    or (wc:userMatch() and "TAB:VIEWS  L/R:GROUP  ENTER:PLAY MATCH  ESC:MENU" or "TAB:VIEWS  ENTER:SIM NEXT ROUND  ESC:MENU")
  local confirmLbl = (wc.stage == "over") and "NEW CUP >" or (wc:userMatch() and "PLAY MATCH >" or "SIM ROUND >")
  MenuUI.navBar(foot,
    "< MENU", function() love.keypressed("escape") end,
    confirmLbl, function() love.keypressed("return") end)
end

return UI
