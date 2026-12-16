-- world_ui.lua — World Cup Setup & Tournament Hub (1280x720 HD UI).
-- Tournament gold visual identity with group-stage tables, knockout cards,
-- Golden Boot & Assists leaderboards, country flags, and Champion presentation.
local T       = require("src.ui.theme")
local Typo    = require("src.ui.typography")
local Anim    = require("src.ui.anim")
local Icons   = require("src.ui.icons")
local UI      = require("src.ui.components")
local MenuUI  = require("src.ui.menu_ui")
local Match   = require("src.gameplay.match.match")
local Nations = require("src.data.nations")
local WC      = require("src.competitions.worldcup")
local PowerP  = require("src.gameplay.abilities.powers.progression")

local WUI = {}
local C = T.col
local lg = love and love.graphics

WUI.CONT_TABS = {
  { id = "All",           lbl = "ALL" },
  { id = "Europe",        lbl = "EUR" },
  { id = "South America", lbl = "SAM" },
  { id = "Asia",          lbl = "ASI" },
  { id = "Africa",        lbl = "AFR" },
  { id = "North America", lbl = "NAM" },
  { id = "Oceania",       lbl = "OCE" },
}

WUI.WC_TABS = {
  { label = "HUB",       icon = "worldcup" },
  { label = "GROUPS",    icon = "standings" },
  { label = "KNOCKOUT",  icon = "fixtures" },
  { label = "SCORERS",   icon = "attack" },
  { label = "ASSISTS",   icon = "tactics" },
  { label = "CHAMPIONS", icon = "achievements" },
}

function WUI.wcTabCount(wc)
  return (wc and wc.stage == "over") and 6 or 5
end

local function halfLabel(idx)
  local opt = Match.HALF_OPTIONS[idx] or Match.HALF_OPTIONS[1]
  return (opt.lbl or "2 MIN") .. " / HALF"
end

---------------------------------------------------------------- World Cup Setup
function WUI.drawWorldCupSetup(cfg, sel, hasSave, allNations)
  Anim.enterScreen("worldcup_setup")
  UI.background("worldcup", T.mode.wc, { dark = 0.80, atmosphere = 1.0 })
  local top = UI.header("INTERNATIONAL TOURNAMENT  ·  GROUPS & KNOCKOUTS", "WORLD CUP", {
    icon = "worldcup",
    accent = T.mode.wc,
    rightPill = cfg.size == 48 and "48 NATIONS" or "32 NATIONS",
  })

  local pad = T.padX
  local bottom = UI.contentBottom()
  local bodyH = bottom - top
  local nat = allNations[cfg.nationIdx] or allNations[1]
  local diffName = (Match.DIFFICULTIES[Match.DIFF_KEYS[cfg.diffIdx]] or Match.DIFFICULTIES.normal).name:upper()

  -- Left: Setup options
  local leftW = 680
  UI.panel(pad, top, leftW, bodyH, {
    fill = C.card, border = C.lineHi, title = "TOURNAMENT SETTINGS", icon = "settings", accent = T.mode.wc, radius = 16,
  })

  local stepY = top + 56
  local rows = {
    { label = "FORMAT",      val = cfg.size == 48 and "48 NATIONS (12 GROUPS)" or "32 NATIONS (8 GROUPS)", icon = "worldcup" },
    { label = "YOUR NATION", val = nat.name:upper() .. " (" .. nat.short .. ")", icon = "profile" },
    { label = "MATCH TIME",  val = halfLabel(cfg.halfIdx), icon = "fixtures" },
    { label = "DIFFICULTY",  val = diffName, icon = "tactics" },
  }
  for i, r in ipairs(rows) do
    local ry = stepY + (i - 1) * 58
    UI.stepper("wc_s" .. i, pad + 20, ry, leftW - 40, 48, r.label, r.val, sel == i,
      function() love.keypressed("up"); end, nil, nil, { icon = r.icon, labelW = 190, accent = T.mode.wc })
    -- Override left/right clicks cleanly for this row
    MenuUI.register("wc_row_l" .. i, pad + 210, ry, 210, 48, function()
      cfg._clickRow = i
      if i == 1 then cfg.size = (cfg.size == 32) and 48 or 32
      elseif i == 2 then cfg.nationIdx = (cfg.nationIdx - 2) % #allNations + 1
      elseif i == 3 then cfg.halfIdx = (cfg.halfIdx - 2) % #Match.HALF_OPTIONS + 1
      elseif i == 4 then cfg.diffIdx = (cfg.diffIdx - 2) % #Match.DIFF_KEYS + 1 end
    end)
    MenuUI.register("wc_row_r" .. i, pad + 420, ry, 240, 48, function()
      cfg._clickRow = i
      if i == 1 then cfg.size = (cfg.size == 32) and 48 or 32
      elseif i == 2 then cfg.nationIdx = cfg.nationIdx % #allNations + 1
      elseif i == 3 then cfg.halfIdx = cfg.halfIdx % #Match.HALF_OPTIONS + 1
      elseif i == 4 then cfg.diffIdx = cfg.diffIdx % #Match.DIFF_KEYS + 1 end
    end)
  end

  local actY = stepY + #rows * 58 + 18
  UI.button("wc_start", pad + 20, actY, leftW - 40, 48, "START NEW WORLD CUP", function()
    love.keypressed("return")
  end, { style = "primary", focused = sel == 5, icon = "play" })

  if hasSave then
    UI.button("wc_resume", pad + 20, actY + 60, leftW - 40, 46, "RESUME SAVED WORLD CUP", function()
      love.keypressed("return")
    end, { style = "secondary", focused = sel == 6, icon = "worldcup" })
  end

  -- Right: Selected Nation Showcase Card
  local rx = pad + leftW + 24
  local rw = UI.W - pad - rx
  UI.panel(rx, top, rw, bodyH, {
    fill = C.card, border = T.mode.wc, accent = T.mode.wc, radius = 16,
  })
  if lg then Nations.drawFlag(nat, rx + 24, top + 28, 84, 56) end
  Typo.draw(nat.short or "", rx + 124, top + 28, "label", T.mode.wc, { bold = true })
  Typo.draw(nat.name, rx + 124, top + 48, "h2", C.text, { fit = true, w = rw - 196, bold = true })
  if nat.ratings then
    UI.ratingBadge(rx + rw - 66, top + 28, nat.ratings.ovr, 48)
    local sy = top + 116
    for _, k in ipairs({ { "ATTACK", "att" }, { "MIDFIELD", "mid" }, { "DEFENCE", "def" }, { "KEEPER", "gk" } }) do
      UI.statBar("wc_nat_" .. k[2], rx + 24, sy, rw - 48, k[1], nat.ratings[k[2]] or 70, { labelW = 100 })
      sy = sy + 30
    end
  end

  local infoY = top + 266
  if lg then UI.set(C.line, 0.65); lg.rectangle("fill", rx + 24, infoY, rw - 48, 1) end
  Typo.draw("ROAD TO THE TROPHY", rx + 24, infoY + 18, "label", T.mode.wc, { bold = true })
  Typo.wrap("Top two nations from every group advance to the single-elimination knockout bracket. Score 10+ tournament goals to unlock arcade Powers!",
    rx + 24, infoY + 42, rw - 48, "body", C.text2, { maxLines = 4 })

  UI.button("wc_rand", rx + 24, top + bodyH - 60, rw - 48, 42, "RANDOM NATION", function() love.keypressed("x") end, { style = "back", icon = "star" })

  UI.footer(
    { { "UP/DN", "ROW" }, { "L/R", "CHANGE" }, { "X", "RANDOM" }, { "ENTER", "CONFIRM" }, { "ESC", "BACK" } },
    { "BACK", function() love.keypressed("escape") end },
    { hasSave and sel == 6 and "RESUME CUP" or "START CUP", function() love.keypressed("return") end }
  )
end

---------------------------------------------------------------- World Cup Hub
local function drawHubTab(wc, profile, top, bottom)
  local pad = T.padX
  local bodyH = bottom - top
  local leftW = 620
  local rightX = pad + leftW + 24
  local rightW = UI.W - pad - rightX
  local uTeam = wc:userTeam()
  local um = wc:userMatch()

  -- Left: Next Fixture / Tournament Status
  UI.panel(pad, top, leftW, 250, {
    fill = C.card, border = T.mode.wc, accent = T.mode.wc, title = um and "NEXT FIXTURE" or "TOURNAMENT STATUS", icon = "fixtures", radius = 16,
  })
  if um then
    local hT, aT = wc.byId[um.homeId], wc.byId[um.awayId]
    local mid = pad + math.floor(leftW / 2)
    Typo.draw(wc:currentRoundName(), pad, top + 56, "label", T.mode.wc, { align = "center", w = leftW, bold = true })
    if lg then
      Nations.drawFlag(hT, pad + 38, top + 96, 68, 44)
      Nations.drawFlag(aT, pad + leftW - 106, top + 96, 68, 44)
    end
    Typo.draw(hT.name, pad + 32, top + 150, "h3", hT.id == wc.userId and C.goldHi or C.text, { fit = true, w = 220, bold = true })
    Typo.draw("VS", mid - 30, top + 106, "h1", C.muted, { align = "center", w = 60, bold = true })
    Typo.draw(aT.name, pad + leftW - 252, top + 150, "h3", aT.id == wc.userId and C.goldHi or C.text, { align = "right", w = 220, fit = true, bold = true })
    UI.button("wc_play_now", pad + 28, top + 190, leftW - 56, 44, "PLAY MATCH", function() love.keypressed("return") end, { style = "primary", icon = "play" })
  else
    Typo.draw(wc.stage == "over" and "TOURNAMENT COMPLETE" or "SIMULATE REMAINING MATCHES", pad, top + 108, "h2", C.goldHi, { align = "center", w = leftW, bold = true })
    UI.button("wc_sim_now", pad + 140, top + 168, leftW - 280, 44, wc.stage == "over" and "NEW WORLD CUP" or "SIM NEXT ROUND",
      function() love.keypressed("return") end, { style = "primary", icon = "play" })
  end

  -- Bottom-left: Power-up unlock & progression status
  local py = top + 266
  local ph = bottom - py
  UI.panel(pad, py, leftW, ph, {
    fill = C.card, border = C.lineHi, title = "WORLD CUP POWERS", icon = "powerlab", accent = T.mode.powers, radius = 16,
  })
  local goals = wc:userGoals()
  local unlocked = wc:powersUnlocked()
  Typo.draw(unlocked and "ARCADE POWERS UNLOCKED!" or ("SCORE MORE GOALS TO UNLOCK POWERS (" .. goals .. " / 11)"),
    pad + 22, py + 54, "h3", unlocked and C.greenHi or C.goldHi, { bold = true })
  UI.xpBar("wc_pwr_unlock", pad + 22, py + 84, leftW - 44, 14, math.min(1, goals / 11), { color = unlocked and C.greenHi or T.mode.powers })
  if profile then
    local acc = profile.account or { level = 1 }
    Typo.draw(("Account level %d  ·  loadout from Power Lab"):format(acc.level),
      pad + 22, py + 112, "bodySm", C.text2, { fit = true, w = leftW - 44 })
  end

  -- Right: Your Nation Card + Group Standing Snapshot
  UI.panel(rightX, top, rightW, bodyH, {
    fill = C.card, border = C.lineHi, title = "YOUR CAMPAIGN", icon = "worldcup", accent = C.gold, radius = 16,
  })
  if uTeam then
    if lg then Nations.drawFlag(uTeam, rightX + 24, top + 56, 60, 40) end
    Typo.draw(uTeam.name, rightX + 98, top + 56, "h2", C.text, { fit = true, w = rightW - 120, bold = true })
    local rec = wc:userRecord()
    Typo.draw(("RECORD  %dW - %dD - %dL   ·   GOALS  %d : %d"):format(rec.w, rec.d, rec.l, rec.gf, rec.ga), rightX + 98, top + 84, "label", C.cyan)
  end

  local gIdx = wc:userGroupIdx()
  local g = wc.groups and wc.groups[gIdx]
  if g then
    Typo.draw(g.name .. " STANDINGS", rightX + 24, top + 124, "label", T.mode.wc, { bold = true })
    local rows = wc:groupStandings(gIdx)
    for i, r in ipairs(rows) do
      local ry = top + 150 + (i - 1) * 44
      local isU = (r.id == wc.userId)
      if lg then
        UI.set(isU and C.cardHover or C.base, 0.8); lg.rectangle("fill", rightX + 20, ry, rightW - 40, 38, 8, 8)
        UI.set(i <= 2 and C.greenHi or C.line, 0.7); lg.rectangle("fill", rightX + 20, ry + 6, 4, 26, 2, 2)
        Nations.drawFlag(r.team, rightX + 54, ry + 10, 26, 17)
      end
      Typo.draw(tostring(i), rightX + 32, ry + 10, "numSm", i <= 2 and C.greenHi or C.text2, { bold = true })
      Typo.draw(r.team.name, rightX + 90, ry + 10, "body", isU and C.goldHi or C.text, { fit = true, w = 220, bold = isU })
      Typo.draw(("GD %+d"):format(r.gd), rightX + rightW - 190, ry + 11, "numSm", C.text2, { align = "right", w = 64 })
      Typo.draw(r.pts .. " PTS", rightX + rightW - 112, ry + 10, "numSm", C.goldHi, { align = "right", w = 82 })
    end
  end
end

local function drawGroupsTab(wc, groupView, top, bottom)
  local pad = T.padX
  local gIdx = math.max(1, math.min(#wc.groups, groupView or wc:userGroupIdx()))
  local g = wc.groups[gIdx]

  -- Group switcher bar
  UI.panel(pad, top, UI.W - pad * 2, 46, { fill = C.surfaceGlass, border = C.lineHi, radius = 12, spine = false })
  UI.button("wc_grp_prev", pad + 8, top + 6, 120, 34, "< PREV", function() love.keypressed("left") end, { style = "back" })
  Typo.draw(g.name .. "   (" .. gIdx .. " OF " .. #wc.groups .. ")", pad, top + 12, "h3", C.goldHi, { align = "center", w = UI.W - pad * 2, bold = true })
  UI.button("wc_grp_next", UI.W - pad - 128, top + 6, 120, 34, "NEXT >", function() love.keypressed("right") end, { style = "back" })

  -- Standings rows
  local rows = wc:groupStandings(gIdx)
  local sy = top + 62
  for i, r in ipairs(rows) do
    local ry = sy + (i - 1) * 52
    local isU = (r.id == wc.userId)
    local qual = (i <= 2)
    UI.panel(pad, ry, UI.W - pad * 2, 46, {
      fill = isU and C.cardHover or C.card,
      border = qual and C.greenHi or C.line,
      accent = qual and C.greenHi or C.muted,
      radius = 10, spine = "left",
    })
    Typo.draw(tostring(i), pad + 20, ry + 13, "numMd", qual and C.greenHi or C.text2, { bold = true })
    if lg then Nations.drawFlag(r.team, pad + 56, ry + 12, 34, 22) end
    Typo.draw(r.team.name, pad + 104, ry + 13, "h3", isU and C.goldHi or C.text, { fit = true, w = 360, bold = isU })
    Typo.draw(("MP %d   W %d   D %d   L %d   GD %+d"):format(r.mp, r.w, r.d, r.l, r.gd),
      pad + 500, ry + 14, "numSm", C.text2, { align = "right", w = 440 })
    Typo.draw(r.pts .. " PTS", UI.W - pad - 110, ry + 13, "numMd", C.goldHi, { align = "right", w = 90, bold = true })
  end

  -- Current matchday fixtures
  local fy = sy + 4 * 52 + 16
  Typo.draw("GROUP MATCHDAY " .. math.min(3, wc.groupDay), pad, fy, "label", C.cyan, { bold = true })
  fy = fy + 24
  local col = 0
  local fw = math.floor((UI.W - pad * 2 - 16) / 2)
  for _, f in ipairs(g.matches) do
    if f.day == math.min(3, wc.groupDay) then
      local hT, aT = wc.byId[f.homeId], wc.byId[f.awayId]
      local sc = f.played and (f.hg .. " - " .. f.ag) or "VS"
      local fx = pad + col * (fw + 16)
      UI.panel(fx, fy, fw, 52, { fill = C.card, border = C.lineHi, radius = 12, spine = false })
      if lg then
        Nations.drawFlag(hT, fx + 16, fy + 15, 28, 18)
        Nations.drawFlag(aT, fx + fw - 44, fy + 15, 28, 18)
      end
      Typo.draw(hT.name, fx + 52, fy + 16, "body", C.text, { fit = true, w = fw / 2 - 90 })
      Typo.draw(sc, fx + fw / 2 - 44, fy + 15, "numMd", C.goldHi, { align = "center", w = 88, bold = true })
      Typo.draw(aT.name, fx + fw / 2 + 44, fy + 16, "body", C.text, { align = "right", w = fw / 2 - 96, fit = true })
      col = col + 1
    end
  end
end

local function drawKnockoutTab(wc, top, bottom)
  local pad = T.padX
  if wc.stage == "groups" then
    UI.panel(pad + 180, top + 110, UI.W - pad * 2 - 360, 140, { fill = C.card, border = T.mode.wc, accent = T.mode.wc, radius = 16 })
    Icons.draw("lock", UI.W / 2 - 20, top + 132, 40, { tint = T.mode.wc })
    Typo.draw("KNOCKOUT BRACKET LOCKED", pad, top + 182, "h2", C.goldHi, { align = "center", w = UI.W - pad * 2, bold = true })
    Typo.draw("Complete the Group Stage to reveal the knockout bracket.", pad, top + 212, "body", C.text2, { align = "center", w = UI.W - pad * 2 })
    return
  end
  local rd = wc.koRounds[wc.koRound]
  Typo.draw(rd and rd.name or "KNOCKOUT STAGE", pad, top, "h2", T.mode.wc, { bold = true })
  local ms = rd and rd.matches or {}
  local cols = #ms > 4 and 2 or 1
  local cw = cols == 2 and math.floor((UI.W - pad * 2 - 20) / 2) or (UI.W - pad * 2)
  local rh = cols == 2 and 66 or 78
  for i, f in ipairs(ms) do
    local c = (i - 1) % cols
    local r = math.floor((i - 1) / cols)
    local x = pad + c * (cw + 20)
    local y = top + 36 + r * (rh + 12)
    if y + rh > bottom then break end
    local hT, aT = wc.byId[f.homeId], wc.byId[f.awayId]
    local isU = (f.homeId == wc.userId or f.awayId == wc.userId)
    UI.panel(x, y, cw, rh, {
      fill = isU and C.cardHover or C.card, border = isU and C.gold or C.lineHi, accent = isU and C.gold or C.cyan, radius = 12, spine = "left",
    })
    local mid = x + math.floor(cw / 2)
    if lg then
      Nations.drawFlag(hT, x + 18, y + math.floor((rh - 22) / 2), 34, 22)
      Nations.drawFlag(aT, x + cw - 52, y + math.floor((rh - 22) / 2), 34, 22)
    end
    Typo.draw(hT.name, x + 62, y + math.floor((rh - 20) / 2), "h3", C.text, { fit = true, w = cw / 2 - 110, bold = isU })
    local sc = f.played and (f.hg .. " - " .. f.ag .. (f.pens and " (P)" or "")) or "VS"
    Typo.draw(sc, mid - 54, y + math.floor((rh - 22) / 2), "numMd", C.goldHi, { align = "center", w = 108, bold = true })
    Typo.draw(aT.name, mid + 54, y + math.floor((rh - 20) / 2), "h3", C.text, { align = "right", w = cw / 2 - 114, fit = true, bold = isU })
  end
end

local function drawLeaderboardTab(wc, isGoals, top, bottom)
  local pad = T.padX
  local rows = isGoals and wc:topScorers(8) or wc:topAssists(8)
  UI.panel(pad, top, UI.W - pad * 2, bottom - top, {
    fill = C.card, border = C.lineHi, title = isGoals and "GOLDEN BOOT STANDINGS" or "TOP ASSISTS STANDINGS",
    icon = isGoals and "attack" or "tactics", accent = T.mode.wc, radius = 16,
  })
  if #rows == 0 then
    Typo.draw("NO STATS RECORDED YET — PLAY MATCHES TO FILL THE LEADERBOARD", pad, top + 160, "h3", C.muted, { align = "center", w = UI.W - pad * 2 })
    return
  end
  for i, r in ipairs(rows) do
    local y = top + 54 + (i - 1) * 44
    if y + 38 > bottom - 10 then break end
    if lg then
      UI.set(i == 1 and T.alpha(C.gold, 0.14) or T.alpha(C.base, 0.65))
      lg.rectangle("fill", pad + 18, y, UI.W - pad * 2 - 36, 38, 8, 8)
    end
    Typo.draw(tostring(i), pad + 32, y + 10, "numSm", i == 1 and C.goldHi or C.text2, { bold = true })
    Typo.draw(r.name, pad + 72, y + 10, "h3", C.text, { bold = i == 1 })
    Typo.draw(r.teamShort, pad + 560, y + 11, "label", C.cyan)
    Typo.draw(tostring(isGoals and r.goals or r.assists), UI.W - pad - 110, y + 9, "numMd", C.goldHi, { align = "right", w = 70, bold = true })
  end
end

local function drawChampionTab(wc, top, bottom)
  local pad = T.padX
  local champ = wc.byId[wc.championId]
  local runUp = wc.byId[wc.runnerUpId]
  local third = wc.byId[wc.thirdId]
  local gb = wc:topScorers(1)[1]
  local ta = wc:topAssists(1)[1]

  UI.panel(pad, top, UI.W - pad * 2, 180, { fill = C.card, border = C.gold, accent = C.gold, radius = 18 })
  Icons.draw("worldcup", UI.W / 2 - 24, top + 18, 48, { tint = C.gold })
  Typo.draw("WORLD CHAMPIONS", pad, top + 74, "label", C.goldHi, { align = "center", w = UI.W - pad * 2, bold = true })
  if champ then
    if lg then Nations.drawFlag(champ, UI.W / 2 - 180, top + 104, 60, 40) end
    Typo.draw(champ.name, UI.W / 2 - 104, top + 104, "display", C.text, { bold = true })
  end

  local cw = math.floor((UI.W - pad * 2 - 24) / 2)
  local py = top + 200
  UI.panel(pad, py, cw, 140, { fill = C.card, border = C.lineHi, title = "PODIUM", icon = "standings", accent = C.cyan, radius = 14 })
  Typo.draw("2ND PLACE:  " .. (runUp and runUp.name:upper() or "-"), pad + 24, py + 60, "h3", C.text)
  Typo.draw("3RD PLACE:  " .. (third and third.name:upper() or "-"), pad + 24, py + 94, "h3", C.text2)

  UI.panel(pad + cw + 24, py, cw, 140, { fill = C.card, border = C.lineHi, title = "TOURNAMENT AWARDS", icon = "achievements", accent = C.gold, radius = 14 })
  Typo.draw("GOLDEN BOOT:  " .. (gb and (gb.name:upper() .. " (" .. gb.goals .. ")") or "-"), pad + cw + 48, py + 60, "h3", C.goldHi)
  Typo.draw("TOP ASSISTS:  " .. (ta and (ta.name:upper() .. " (" .. ta.assists .. ")") or "-"), pad + cw + 48, py + 94, "h3", C.cyan)
end

function WUI.drawWorldCupHub(wc, tab, groupView, profile)
  Anim.enterScreen("worldcup_hub")
  local isFinal = wc.stage ~= "groups"
  UI.background(isFinal and "worldcup_final" or "worldcup", T.mode.wc, { dark = 0.84, atmosphere = 0.95 })
  local top = UI.header("WORLD CUP  ·  " .. wc:currentRoundName(), wc:userTeam() and wc:userTeam().name or "WORLD CUP", {
    icon = "worldcup",
    accent = T.mode.wc,
    rightPill = wc:currentRoundName(),
  })

  local pad = T.padX
  local nTabs = WUI.wcTabCount(wc)
  local tabs = {}
  for i = 1, nTabs do tabs[i] = WUI.WC_TABS[i] end
  UI.tabs("wc_tab_", tabs, tab, pad, top, UI.W - pad * 2, 42, function(i)
    -- main.lua reads comp.wcTab; cycle via tab key or callback if provided
    if wc._onTab then wc._onTab(i) end
  end, { accent = T.mode.wc })

  local bodyTop = top + 58
  local bottom = UI.contentBottom()
  if tab == 1 then drawHubTab(wc, profile, bodyTop, bottom)
  elseif tab == 2 then drawGroupsTab(wc, groupView, bodyTop, bottom)
  elseif tab == 3 then drawKnockoutTab(wc, bodyTop, bottom)
  elseif tab == 4 or tab == 5 then drawLeaderboardTab(wc, tab == 4, bodyTop, bottom)
  else drawChampionTab(wc, bodyTop, bottom) end

  local confirmLbl = (wc.stage == "over") and "NEW WORLD CUP" or (wc:userMatch() and "PLAY MATCH" or "SIM NEXT ROUND")
  UI.footer(
    { { "TAB", "SWITCH VIEW" }, { "L/R", "GROUP" }, { "ENTER", confirmLbl }, { "ESC", "MENU" } },
    { "MENU", function() love.keypressed("escape") end },
    { confirmLbl, function() love.keypressed("return") end }
  )
end

return WUI
