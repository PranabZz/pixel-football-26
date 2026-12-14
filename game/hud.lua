-- Broadcast HUD (Nepali TV classic sports theme) + Team Management UI.
-- Shared between main.lua (live game) and dev.lua (Dev Lab inspector).
local Color = require("engine.color")
local Match = require("game.match")
local Pix        = require("game.pixfont")
local BC         = require("game.broadcast")

local Hud = { UW = 426, UH = 240 }

local TACTIC_DESC = {
  counter    = "Sit compact & spring fast vertical through-balls on turnover.",
  park_bus   = "Deep two-bank defensive block. Absorb pressure & clear long.",
  tiki_taka  = "High-tempo short triangle passing, patience & incisive runs.",
  gegenpress = "High line with 3-man swarm pressing immediately on turnover.",
  long_ball  = "Direct lofted balls over the top to physical forwards.",
}

local FORM_POS = {
  { 0.10, 0.50 }, -- GK
  { 0.28, 0.16 }, { 0.25, 0.38 }, { 0.25, 0.62 }, { 0.28, 0.84 }, -- DEF
  { 0.54, 0.15 }, { 0.50, 0.38 }, { 0.50, 0.62 }, { 0.54, 0.85 }, -- MID
  { 0.78, 0.36 }, { 0.78, 0.64 }, -- FWD
}

local function col(hex) return Color.hex(hex) end

-- Slanted/angled broadcast polygon helper
local function slantRect(x, y, w, h, slant)
  slant = slant or 8
  return { x + slant, y, x + w, y, x + w - slant, y + h, x, y + h }
end

-- Center-bottom tactical radar minimap (11v11 live dots + ball)
local function drawMinimap(match, sw, sh)
  local mw, mh = 184, 102
  local mx, my = math.floor(sw / 2 - mw / 2), sh - mh - 14
  -- Translucent pitch plate
  love.graphics.setColor(0.08, 0.16, 0.10, 0.62)
  love.graphics.rectangle("fill", mx, my, mw, mh, 3, 3)
  -- Crisp white pitch markings
  love.graphics.setColor(1, 1, 1, 0.55)
  love.graphics.setLineWidth(1)
  love.graphics.rectangle("line", mx + 2, my + 2, mw - 4, mh - 4)
  love.graphics.line(mx + mw / 2, my + 2, mx + mw / 2, my + mh - 2)
  love.graphics.circle("line", mx + mw / 2, my + mh / 2, 14)
  love.graphics.rectangle("line", mx + 2, my + mh/2 - 22, 22, 44)
  love.graphics.rectangle("line", mx + mw - 24, my + mh/2 - 22, 22, 44)
  -- Players
  local cA, cB = col(match.teams[1].home.jersey), col(match.teams[2].home.jersey)
  local W, H = Match.W, Match.H
  for _, p in ipairs(match.players) do
    local px = mx + 4 + (p.x / W) * (mw - 8)
    local py = my + 4 + (p.y / H) * (mh - 8)
    love.graphics.setColor(0, 0, 0, 0.7)
    love.graphics.circle("fill", px, py, 3.6)
    love.graphics.setColor((p.team == 1) and cA or cB)
    love.graphics.circle("fill", px, py, 2.7)
  end
  -- Ball dot
  local b = match.ball
  local bx = mx + 4 + math.max(0, math.min(1, b.x / W)) * (mw - 8)
  local by = my + 4 + math.max(0, math.min(1, b.y / H)) * (mh - 8)
  love.graphics.setColor(0, 0, 0, 0.8)
  love.graphics.circle("fill", bx, by, 3.5)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.circle("fill", bx, by, 2.5)
end

-- Classic TV sports broadcast HUD (matching Pixel League / retro broadcast style):
-- Top-left: Angled scoreboard + mm:ss clock + 1ST/2ND | Top-right: NEPALI TV + LIVE
-- Bottom-center: 11v11 Radar Minimap | Bottom-left/right: Angled player cards
function Hud.drawBroadcast(match, fonts, topPad)
  local sw, sh = love.graphics.getDimensions()
  local a, b = match.teams[1], match.teams[2]
  local cA, cB = col(a.home.jersey), col(b.home.jersey)
  local ty = 14 + (topPad or 0)

  -- 1. TOP-LEFT: Angled broadcast scoreboard ("NEPAL LEAGUE" header + score + mm:ss + half)
  local sx, sy = 22, ty + 14
  -- Top mini league tab
  love.graphics.setColor(0.08, 0.11, 0.19, 0.92)
  love.graphics.polygon("fill", slantRect(sx + 26, ty - 2, 134, 17, 6))
  love.graphics.setFont(fonts.xs or fonts.s)
  love.graphics.setColor(0.84, 0.88, 0.96, 0.95)
  love.graphics.printf("NEPAL LEAGUE", sx + 26, ty, 134, "center")

  -- Main slanted scoreboard bar
  love.graphics.setColor(0.09, 0.13, 0.22, 0.94)
  love.graphics.polygon("fill", slantRect(sx, sy, 344, 34, 8))
  -- Home color bar + short
  love.graphics.setColor(cA)
  love.graphics.polygon("fill", slantRect(sx + 2, sy + 2, 74, 30, 7))
  love.graphics.setFont(fonts.m)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.printf(a.short, sx + 10, sy + 5, 58, "center")
  -- Score center
  love.graphics.setColor(0.05, 0.08, 0.14, 0.96)
  love.graphics.polygon("fill", slantRect(sx + 74, sy + 2, 66, 30, 7))
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.printf(("%d - %d"):format(match.score[1], match.score[2]), sx + 74, sy + 5, 66, "center")
  -- Away color bar + short
  love.graphics.setColor(cB)
  love.graphics.polygon("fill", slantRect(sx + 138, sy + 2, 74, 30, 7))
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.printf(b.short, sx + 144, sy + 5, 58, "center")
  -- Clock (mm:ss compressed to 90')
  local displayLimit = ((match.scheduledDuration or (2 * match.half)) / (2 * match.half)) * 90
  local totalSec = math.min(displayLimit * 60, math.floor((match.clock / (2 * match.half)) * 90 * 60))
  local mm, ss = math.floor(totalSec / 60), totalSec % 60
  love.graphics.setColor(0.11, 0.15, 0.25, 0.96)
  love.graphics.polygon("fill", slantRect(sx + 214, sy + 2, 74, 30, 7))
  love.graphics.setFont(fonts.s)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.printf(("%02d:%02d"):format(mm, ss), sx + 214, sy + 9, 74, "center")
  -- Half badge (1ST / 2ND / GG)
  local halfLbl = (match.period == 1 and "1ST") or (match.period == 2 and "2ND") or "GG"
  love.graphics.setColor(0.92, 0.95, 0.98, 0.96)
  love.graphics.polygon("fill", slantRect(sx + 286, sy + 2, 54, 30, 7))
  love.graphics.setColor(0.08, 0.11, 0.18, 1)
  love.graphics.printf(halfLbl, sx + 286, sy + 9, 54, "center")
  -- Subtle border highlight
  love.graphics.setColor(1, 1, 1, 0.25)
  love.graphics.polygon("line", slantRect(sx, sy, 344, 34, 8))

  -- 2. TOP-RIGHT: Crisp "NEPALI TV" + red "LIVE" broadcast bug
  local bw = 152
  local bx, by = sw - bw - 18, ty
  love.graphics.setColor(0.90, 0.93, 0.97, 0.94)
  love.graphics.rectangle("fill", bx, by, bw, 28, 3, 3)
  love.graphics.setFont(fonts.m)
  love.graphics.setColor(0.08, 0.11, 0.18, 1)
  love.graphics.printf("NEPALI TV", bx, by + 2, bw, "center")
  -- Crimson LIVE pill right underneath
  love.graphics.setColor(0.84, 0.12, 0.18, 0.96)
  love.graphics.rectangle("fill", bx + bw - 62, by + 28, 62, 18, 2, 2)
  love.graphics.setFont(fonts.xs or fonts.s)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.printf("LIVE", bx + bw - 62, by + 30, 62, "center")

  -- 3. BOTTOM-CENTER: 11v11 Tactical Radar Minimap
  drawMinimap(match, sw, sh)

  -- 4. BOTTOM-LEFT: Slanted active player card
  local p1 = match.ctrl or match:get(1, 10)
  if p1 then
    local cw, ch = 264, 42
    local cx, cy = 20, sh - ch - 16
    love.graphics.setColor(0.09, 0.13, 0.22, 0.92)
    love.graphics.polygon("fill", { cx, cy, cx + cw, cy, cx + cw - 12, cy + ch, cx, cy + ch })
    love.graphics.setColor(cA)
    love.graphics.rectangle("fill", cx, cy, 42, ch)
    love.graphics.setFont(fonts.m)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.printf(tostring(p1.num or p1.slot), cx, cy + 9, 42, "center")
    love.graphics.setFont(fonts.s)
    love.graphics.print(("#%d %s"):format(p1.num or p1.slot, (p1.name or "PLAYER"):upper()), cx + 52, cy + 7)
    -- Stamina bar
    local st = p1.stamina or 1
    love.graphics.setColor(1, 1, 1, 0.15)
    love.graphics.rectangle("fill", cx + 52, cy + 29, cw - 72, 5, 2, 2)
    love.graphics.setColor(st > 0.45 and { 0.24, 0.90, 0.44, 1 } or (st > 0.22 and { 1, 0.80, 0.15, 1 } or { 0.95, 0.24, 0.22, 1 }))
    love.graphics.rectangle("fill", cx + 52, cy + 29, (cw - 72) * st, 5, 2, 2)
    love.graphics.setColor(1, 1, 1, 0.22)
    love.graphics.polygon("line", { cx, cy, cx + cw, cy, cx + cw - 12, cy + ch, cx, cy + ch })
  end

  -- 5. BOTTOM-RIGHT: Slanted opponent active player card
  local p2 = match:opponentActive()
  if p2 then
    local cw, ch = 264, 42
    local cx, cy = sw - cw - 20, sh - ch - 16
    love.graphics.setColor(0.09, 0.13, 0.22, 0.92)
    love.graphics.polygon("fill", { cx, cy, cx + cw, cy, cx + cw, cy + ch, cx + 12, cy + ch })
    love.graphics.setColor(cB)
    love.graphics.rectangle("fill", cx + cw - 42, cy, 42, ch)
    love.graphics.setFont(fonts.m)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.printf(tostring(p2.num or p2.slot), cx + cw - 42, cy + 9, 42, "center")
    love.graphics.setFont(fonts.s)
    love.graphics.printf(("#%d %s"):format(p2.num or p2.slot, (p2.name or "OPPONENT"):upper()), cx + 16, cy + 7, cw - 68, "right")
    local st = p2.stamina or 1
    love.graphics.setColor(1, 1, 1, 0.15)
    love.graphics.rectangle("fill", cx + 20, cy + 29, cw - 72, 5, 2, 2)
    love.graphics.setColor(st > 0.45 and { 0.30, 0.74, 0.98, 1 } or (st > 0.22 and { 1, 0.80, 0.15, 1 } or { 0.95, 0.24, 0.22, 1 }))
    love.graphics.rectangle("fill", cx + 20 + (cw - 72) * (1 - st), cy + 29, (cw - 72) * st, 5, 2, 2)
    love.graphics.setColor(1, 1, 1, 0.22)
    love.graphics.polygon("line", { cx, cy, cx + cw, cy, cx + cw, cy + ch, cx + 12, cy + ch })
  end

  love.graphics.setColor(1, 1, 1, 1)
end

function Hud.teamOvr(team)
  local r = team.rating
  return math.floor(66 + (r.spd + r.sht + r.def) * 1.65)
end

local function playerOvr(pl, sq, role)
  if role == "GK" then
    return math.floor((((pl and pl.div) or (sq and sq.div) or 75) * 0.7 + ((pl and pl.pas) or (sq and sq.pas) or 70) * 0.3))
  end
  local pas = (pl and pl.pas) or (sq and sq.pas) or 74
  local def = (pl and pl.defStat) or (sq and sq.def) or 70
  local sht = (pl and pl.shtStat) or (sq and sq.sht) or 72
  if role == "DEF" then return math.floor(def * 0.6 + pas * 0.3 + sht * 0.1)
  elseif role == "FWD" then return math.floor(sht * 0.6 + pas * 0.3 + def * 0.1)
  else return math.floor(pas * 0.5 + sht * 0.25 + def * 0.25) end
end

-- Crisp flat 16-bit pixel jersey icon (zero blur, sharp edges)
local function drawJerseyIcon(x, y, cMain, cTrim, num, fonts)
  x, y = math.floor(x), math.floor(y)
  -- sleeves
  love.graphics.setColor(cMain)
  love.graphics.rectangle("fill", x - 14, y - 9, 5, 8)
  love.graphics.rectangle("fill", x + 9, y - 9, 5, 8)
  -- torso
  love.graphics.rectangle("fill", x - 9, y - 10, 18, 19)
  -- collar & hem trim
  love.graphics.setColor(cTrim)
  love.graphics.rectangle("fill", x - 4, y - 10, 8, 3)
  love.graphics.rectangle("fill", x - 9, y + 7, 18, 2)
  -- crisp dark 1px border around jersey
  love.graphics.setColor(0.06, 0.08, 0.12, 1)
  love.graphics.setLineWidth(1)
  love.graphics.rectangle("line", x - 9, y - 10, 18, 19)
  -- jersey number
  love.graphics.setFont(fonts.xs or fonts.s)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.printf(tostring(num), x - 10, y - 5, 20, "center")
end

-- Clean 16-bit vertical pixel football pitch tactical diagram
local function drawFormationBoard(px, py, pw, ph, team, match, fonts, cursor, picked)
  px, py, pw, ph = math.floor(px), math.floor(py), math.floor(pw), math.floor(ph)
  local fKey = team.formation or "4-4-2"
  local form = Match.FORMATIONS[fKey] or Match.FORMATIONS["4-4-2"]
  local cKit, cTrim = col(team.home.jersey), col(team.home.jersey2)

  -- Sharp 2px pixel board frame & mowed pitch turf (zero rounded corners)
  love.graphics.setColor(0.18, 0.46, 0.22, 1)
  love.graphics.rectangle("fill", px, py, pw, ph)
  for i = 0, 7, 2 do
    love.graphics.setColor(0.21, 0.52, 0.25, 1)
    love.graphics.rectangle("fill", px, py + math.floor(i * ph / 8), pw, math.floor(ph / 8))
  end
  love.graphics.setLineStyle("rough")
  love.graphics.setColor(0.92, 0.96, 0.92, 0.75)
  love.graphics.setLineWidth(2)
  love.graphics.rectangle("line", px + 10, py + 10, pw - 20, ph - 20)
  love.graphics.line(px + 10, py + math.floor(ph/2), px + pw - 10, py + math.floor(ph/2))
  love.graphics.circle("line", px + math.floor(pw/2), py + math.floor(ph/2), 34)
  love.graphics.rectangle("line", px + math.floor(pw/2) - 64, py + 10, 128, 46)
  love.graphics.rectangle("line", px + math.floor(pw/2) - 64, py + ph - 56, 128, 46)
  love.graphics.setColor(0.20, 0.28, 0.38, 1)
  love.graphics.rectangle("line", px, py, pw, ph)
  love.graphics.setLineWidth(1)

  -- Compute screen positions for all 11 players
  local pts = {}
  for i = 1, 11 do
    local fp = form.pos[i]
    local nx = math.floor(px + 30 + fp[2] * (pw - 60))
    local normY = 1 - math.min(1, fp[1] / 0.52)
    local ny = math.floor(py + 34 + normY * (ph - 72))
    pts[i] = { x = nx, y = ny }
  end

  -- Clean pixel chemistry link lines between adjacent nodes
  love.graphics.setColor(0.75, 0.98, 0.75, 0.45)
  love.graphics.setLineWidth(1)
  for i = 2, 11 do
    for j = i + 1, 11 do
      local dx, dy = pts[i].x - pts[j].x, pts[i].y - pts[j].y
      if math.sqrt(dx*dx + dy*dy) < pw * 0.34 then
        love.graphics.line(pts[i].x, pts[i].y, pts[j].x, pts[j].y)
      end
    end
  end

  -- Draw all 11 jersey nodes with unique number, surname, and OVR badge
  for i = 1, 11 do
    local pt = pts[i]
    local pl = match and match:get(1, i) or (team.squad and team.squad[i])
    local sq = team.squad and team.squad[i]
    local num = (pl and pl.num) or (sq and sq.num) or i
    local role = form.roles[i]
    local ovr = playerOvr(pl, sq, role)
    local isCur = (cursor == i)
    local isPick = (picked == i)

    if isCur or isPick then
      love.graphics.setColor(isPick and { 0.22, 0.96, 0.45, 1 } or { 0.13, 0.83, 0.93, 1 })
      love.graphics.setLineWidth(2)
      love.graphics.rectangle("line", pt.x - 18, pt.y - 13, 36, 25)
      love.graphics.setLineWidth(1)
    end
    local jCol = (i == 1) and { 0.96, 0.78, 0.14, 1 } or cKit
    local jTrim = (i == 1) and { 0.10, 0.12, 0.18, 1 } or cTrim
    drawJerseyIcon(pt.x, pt.y, jCol, jTrim, num, fonts)

    -- Crisp flat OVR badge
    love.graphics.setFont(fonts.xs or fonts.s)
    love.graphics.setColor(0.06, 0.09, 0.16, 1)
    love.graphics.rectangle("fill", pt.x + 11, pt.y - 7, 20, 13)
    love.graphics.setColor(0.98, 0.84, 0.16, 1)
    love.graphics.printf(tostring(ovr), pt.x + 11, pt.y - 6, 20, "center")

    -- High-contrast name plate underneath jersey
    local surname = ((pl and pl.name) or ("P" .. i)):match("%S+$") or "PLAYER"
    love.graphics.setColor(0.06, 0.09, 0.16, 1)
    love.graphics.rectangle("fill", pt.x - 32, pt.y + 11, 64, 14)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.printf(surname:upper(), pt.x - 32, pt.y + 12, 64, "center")
  end
end

-- Low-res 16-bit pixel broadcast HUD (drawn directly onto the 640x360 game canvas!)
-- Uses the exact same Pix bitmap font as every menu so the whole game shares one crisp pixel font.
function Hud.drawBroadcastPix(match, vw, vh, replay, tick)
  local W, H = vw or 640, vh or 360
  local a, b = match.teams[1], match.teams[2]
  local cA, cB = col(a.home.jersey), col(b.home.jersey)

  -- If Instant Replay (Goal / Foul / Close Chance) is playing, show competition-styled broadcast REPLAY overlay
  local th, bcMeta = BC.themeOf(match)
  if replay and replay.active then
    -- Subtle retro CRT scanlines & competition-colored corner broadcast brackets
    love.graphics.setColor(0, 0, 0, 0.14)
    for y = 0, H, 3 do love.graphics.rectangle("fill", 0, y, W, 1) end
    love.graphics.setColor(th.primary[1], th.primary[2], th.primary[3], 0.78)
    love.graphics.rectangle("fill", 8, 8, 18, 2); love.graphics.rectangle("fill", 8, 8, 2, 18)
    love.graphics.rectangle("fill", W - 26, 8, 18, 2); love.graphics.rectangle("fill", W - 10, 8, 2, 18)
    love.graphics.rectangle("fill", 8, H - 10, 18, 2); love.graphics.rectangle("fill", 8, H - 26, 2, 18)
    love.graphics.rectangle("fill", W - 26, H - 10, 18, 2); love.graphics.rectangle("fill", W - 10, H - 26, 2, 18)

    -- Top-left blinking competition-styled REPLAY / FOUL REPLAY / SO CLOSE! badge
    local isFoul = (replay.kind == "foul")
    local isClose = (replay.kind == "close_chance")
    local badgeTitle = isFoul and "FOUL REPLAY" or (isClose and "SO CLOSE!" or th.replayTag)
    local badgeW = isFoul and 204 or (isClose and 188 or 212)
    Pix.box(14, 14, badgeW, 24, th.panel, isClose and { 1, 0.76, 0.16, 1 } or th.border)
    if math.floor((tick or 0) * 4) % 2 == 0 then
      love.graphics.setColor(isClose and { 1, 0.65, 0.12, 1 } or th.accent)
      love.graphics.rectangle("fill", 22, 22, 8, 8)
    end
    Pix.arcadeTitle(badgeTitle, 36, 18, 2, "left", nil,
      isClose and { 1, 0.94, 0.30, 1 } or th.primary,
      isFoul and { 0.92, 0.22, 0.18, 1 } or th.accent)

    -- Top-right competition broadcast TV bug
    Pix.box(W - 96, 14, 82, 14, { 0.94, 0.96, 0.98, 1 }, { 0.04, 0.05, 0.09, 1 })
    Pix.print(th.bug, W - 96, 18, 1, { 0.06, 0.08, 0.14, 1 }, "center", 82)
    Pix.box(W - 96, 29, 82, 11, th.panel, th.border)
    Pix.print(isClose and "CLOSE CHANCE" or th.shortTitle, W - 96, 32, 1, th.primary, "center", 82)

    -- Bottom label bar + progress + skip prompt
    Pix.box(14, H - 34, 256, 20, th.panel, th.border)
    Pix.print(Pix.fit(replay.label ~= "" and replay.label or "INSTANT REPLAY", 242, 1, 1), 22, H - 28, 1, th.primary, "left", nil, true)
    local prog = replay:progress()
    love.graphics.setColor(0.18, 0.24, 0.36, 1); love.graphics.rectangle("fill", 16, H - 17, 252, 2)
    love.graphics.setColor(th.primary); love.graphics.rectangle("fill", 16, H - 17, math.floor(252 * prog), 2)

    Pix.box(W - 146, H - 30, 132, 16, th.panel, { 0.25, 0.38, 0.54, 1 })
    Pix.print("ENTER / TAP: SKIP", W - 146, H - 25, 1, { 0.92, 0.96, 1, 1 }, "center", 132)
    love.graphics.setColor(1, 1, 1, 1)
    return
  end

  -- 1. TOP-LEFT: Competition-Styled 16-bit Pixel Scoreboard with Team Flags
  local sx, sy = 10, 16
  Pix.box(sx + 4, 6, 108, 11, th.panel, th.border)
  Pix.print(Pix.fit(th.shortTitle, 102, 1, 1), sx + 4, 8, 1, th.primary, "center", 108)

  Pix.box(sx, sy, 204, 18, th.panel, th.border)
  -- Home flag + color + short
  BC.drawTeamBadge(a, sx + 2, sy + 3, 12, 12)
  love.graphics.setColor(cA); love.graphics.rectangle("fill", sx + 15, sy + 2, 32, 14)
  Pix.print(a.short, sx + 15, sy + 6, 1, { 1, 1, 1, 1 }, "center", 32, true)
  -- Score
  love.graphics.setColor(0.04, 0.06, 0.11, 1); love.graphics.rectangle("fill", sx + 47, sy + 2, 32, 14)
  Pix.print(("%d-%d"):format(match.score[1], match.score[2]), sx + 47, sy + 6, 1, { 1, 0.94, 0.30, 1 }, "center", 32, true)
  -- Away color + short + flag
  love.graphics.setColor(cB); love.graphics.rectangle("fill", sx + 79, sy + 2, 32, 14)
  Pix.print(b.short, sx + 79, sy + 6, 1, { 1, 1, 1, 1 }, "center", 32, true)
  BC.drawTeamBadge(b, sx + 112, sy + 3, 12, 12)
  -- Clock with realistic stoppage time & Extra Time support (45+2, 90+3, ET1, ET2, PEN)
  local baseMin, addedMin = match:clockInfo()
  local clkStr = (addedMin > 0) and ("%d+%d"):format(baseMin, addedMin) or ("%02d:00"):format(baseMin)
  if addedMin == 0 and match.phase ~= "shootout" then
    local totalSec = math.floor(match.clock * (45 / match.half) * 60)
    local mm, ss = math.floor(totalSec / 60), totalSec % 60
    clkStr = ("%02d:%02d"):format(math.min(baseMin, mm), ss)
  end
  love.graphics.setColor(0.09, 0.13, 0.22, 1); love.graphics.rectangle("fill", sx + 126, sy + 2, 44, 14)
  Pix.print(clkStr, sx + 126, sy + 6, 1, (addedMin > 0) and { 1, 0.92, 0.25, 1 } or { 1, 1, 1, 1 }, "center", 44)
  -- Half pill
  local halfLbl = (match.phase == "shootout" and "PEN") or (match.period == 1 and "1ST") or (match.period == 2 and "2ND") or (match.period == 3 and "ET1") or "ET2"
  love.graphics.setColor(0.92, 0.95, 0.98, 1); love.graphics.rectangle("fill", sx + 172, sy + 2, 30, 14)
  Pix.print(halfLbl, sx + 172, sy + 6, 1, { 0.06, 0.09, 0.15, 1 }, "center", 30)

  -- Penalty Shootout live scoreboard & controls overlay
  if match.phase == "shootout" and match.shootout then
    local so = match.shootout
    local pw, ph = 248, 52
    local px, py = math.floor((W - pw) / 2), 14
    Pix.box(px, py, pw, ph, { 0.05, 0.08, 0.15, 0.94 }, { 1, 0.92, 0.25, 1 })
    local hdr = (so.round > 5) and "PENALTIES - SUDDEN DEATH" or ("PENALTY SHOOTOUT  RD " .. so.round)
    Pix.print(hdr, px, py + 5, 1, { 1, 0.94, 0.30, 1 }, "center", pw, true)
    Pix.print(("%s %d  -  %d %s"):format(a.short, so.scores[1], so.scores[2], b.short), px, py + 17, 1, { 1, 1, 1, 1 }, "center", pw, true)
    -- Kick history pips for both teams
    local function drawPips(hist, ox, oy)
      local n = math.max(5, #hist)
      for i = 1, n do
        local ch = hist[i]
        local colP = (ch == "O") and { 0.24, 0.94, 0.44, 1 } or ((ch == "X") and { 0.95, 0.22, 0.25, 1 } or { 0.25, 0.32, 0.45, 1 })
        love.graphics.setColor(colP)
        love.graphics.rectangle("fill", ox + (i - 1) * 12, oy, 8, 6)
      end
    end
    drawPips(so.history[1], px + 14, py + 31)
    drawPips(so.history[2], px + pw - 74, py + 31)
    local takerNm = so.taker and so.taker.name:upper():sub(1, 14) or ""
    local gkNm = so.gk and so.gk.name:upper():sub(1, 14) or ""
    Pix.print(takerNm .. " VS " .. gkNm, px, py + 41, 1, { 0.55, 0.92, 1, 1 }, "center", pw)

    -- Bottom shootout prompt & power bar
    local hint = (so.turn == 1) and "AIM:ARROWS/STICK   HOLD+RELEASE A/SHOOT" or "DIVE:UP/DOWN + A/SHOOT TO SAVE!"
    Pix.box(W/2 - 140, H - 30, 280, 18, { 0.05, 0.08, 0.15, 0.90 }, { 0.32, 0.56, 0.82, 1 })
    Pix.print(hint, W/2 - 140, H - 24, 1, { 1, 0.94, 0.30, 1 }, "center", 280, true)
    if so.turn == 1 and so.power > 0 then
      Pix.box(W/2 - 70, H - 46, 140, 12, { 0.05, 0.08, 0.15, 0.94 }, { 0.96, 0.42, 0.18, 1 })
      love.graphics.setColor(so.power > 0.85 and { 0.96, 0.18, 0.22, 1 } or { 0.98, 0.82, 0.18, 1 })
      love.graphics.rectangle("fill", W/2 - 68, H - 44, math.floor(136 * so.power), 8)
    end
  end

  -- 2. TOP-RIGHT: NEPALI TV + LIVE pixel bug
  Pix.box(W - 82, 8, 72, 14, { 0.94, 0.96, 0.98, 0.96 }, { 0.04, 0.05, 0.09, 1 })
  Pix.print("NEPALI TV", W - 82, 12, 1, { 0.06, 0.09, 0.15, 1 }, "center", 72)
  Pix.box(W - 42, 23, 32, 11, { 0.863, 0.078, 0.235, 1 }, { 0.04, 0.05, 0.09, 1 })
  Pix.print("LIVE", W - 42, 25, 1, { 1, 1, 1, 1 }, "center", 32)

  -- 3. BOTTOM-CENTER: Crisp 16-bit Pixel 11v11 Radar Minimap
  local mw, mh = 104, 58
  local mx, my = math.floor(W / 2 - mw / 2), H - mh - 8
  Pix.box(mx, my, mw, mh, { 0.08, 0.20, 0.11, 0.78 }, { 0.85, 0.95, 0.85, 0.65 })
  love.graphics.setColor(1, 1, 1, 0.45)
  love.graphics.line(mx + mw / 2, my + 2, mx + mw / 2, my + mh - 2)
  love.graphics.rectangle("line", mx + 2.5, my + mh/2 - 12.5, 12, 25)
  love.graphics.rectangle("line", mx + mw - 14.5, my + mh/2 - 12.5, 12, 25)
  for _, p in ipairs(match.players) do
    local px = math.floor(mx + 3 + (p.x / Match.W) * (mw - 6))
    local py = math.floor(my + 3 + (p.y / Match.H) * (mh - 6))
    love.graphics.setColor(0, 0, 0, 0.8); love.graphics.rectangle("fill", px - 1, py - 1, 4, 4)
    love.graphics.setColor((p.team == 1) and cA or cB); love.graphics.rectangle("fill", px, py, 2, 2)
  end
  local mb = match.ball
  local bx = math.floor(mx + 3 + math.max(0, math.min(1, mb.x / Match.W)) * (mw - 6))
  local by = math.floor(my + 3 + math.max(0, math.min(1, mb.y / Match.H)) * (mh - 6))
  love.graphics.setColor(1, 1, 1, 1); love.graphics.rectangle("fill", bx, by, 2, 2)

  -- 4. BOTTOM-LEFT: Active User Player Pixel Card
  local p1 = match.ctrl or match:get(1, 10)
  if p1 then
    local cw, ch = 148, 24
    local cx, cy = 10, H - ch - 8
    Pix.box(cx, cy, cw, ch, { 0.06, 0.09, 0.16, 0.92 }, { 0.32, 0.48, 0.70, 1 })
    love.graphics.setColor(cA); love.graphics.rectangle("fill", cx + 2, cy + 2, 22, ch - 4)
    Pix.print(tostring(p1.num or p1.slot), cx + 2, cy + 9, 1, { 1, 1, 1, 1 }, "center", 22, true)
    local nm = ((p1.name or "PLAYER"):upper()):sub(1, 15)
    Pix.print(nm, cx + 28, cy + 4, 1, { 1, 1, 1, 1 }, "left", nil, true)
    local st = p1.stamina or 1
    love.graphics.setColor(0.16, 0.22, 0.34, 1); love.graphics.rectangle("fill", cx + 28, cy + 14, cw - 34, 3)
    love.graphics.setColor(st > 0.45 and { 0.24, 0.92, 0.44, 1 } or (st > 0.22 and { 1, 0.80, 0.15, 1 } or { 0.95, 0.24, 0.22, 1 }))
    love.graphics.rectangle("fill", cx + 28, cy + 14, math.floor((cw - 34) * st), 3)

    -- Sleek ability progress bar on the left player card (Power Shot / Spinner Shot / Freezer)
    local ab = (match.humans > 0) and match.selectedAbility or nil
    if ab then
      local prog, ready = 0, false
      if ab == "power_kick" or ab == "power_shot" then
        prog = match.abilityUsed and 0 or math.min(1, (match.powerKickPasses or 0) / 5)
        ready = (not match.abilityUsed) and ((match.powerKickPasses or 0) >= 5)
      elseif ab == "spinner_shot" then
        prog = match.abilityUsed and 0 or 1
        ready = not match.abilityUsed
      elseif ab == "freezer" then
        if (match.freezeRemaining or 0) > 0 then prog = math.min(1, match.freezeRemaining / 15)
        else prog = match.abilityUsed and 0 or 1; ready = not match.abilityUsed end
      end
      love.graphics.setColor(0.12, 0.14, 0.24, 1)
      love.graphics.rectangle("fill", cx + 28, cy + 19, cw - 34, 3)
      if prog > 0 then
        local pulse = ready and (0.75 + 0.25 * math.sin((tick or 0) * 8)) or 1
        local barCol = (ab == "spinner_shot") and { 0.45 * pulse, 0.88 * pulse, 1.0, 1 }
          or (ready and { 1.0 * pulse, 0.84 * pulse, 0.18, 1 }
          or ((ab == "freezer") and { 0.30, 0.85, 1, 1 } or { 0.96, 0.56, 0.18, 1 }))
        love.graphics.setColor(barCol)
        love.graphics.rectangle("fill", cx + 28, cy + 19, math.floor((cw - 34) * prog), 3)
      end
    end

    -- Dedicated PASS / SHOT Power Gauge right above the player card (hidden when not charging!)
    local shotP = p1.charge or 0
    local passP = p1.passCharge or 0
    local throughP = p1.throughCharge or 0
    if shotP > 0 or passP > 0 or throughP > 0 then
      local isShot = (shotP > 0)
      local isThrough = not isShot and throughP > 0
      local pct = isShot and shotP or (isThrough and throughP or passP)
      local gx, gy, gw, gh = cx, cy - 15, cw, 13
      local edge = isShot and { 0.96, 0.42, 0.18, 1 } or (isThrough and { 0.20, 0.72, 0.96, 1 } or { 0.18, 0.86, 0.68, 1 })
      Pix.box(gx, gy, gw, gh, { 0.05, 0.08, 0.14, 0.94 }, edge)
      Pix.print(isShot and "SHOT" or (isThrough and "THRU" or "PASS"), gx + 4, gy + 3, 1,
        isShot and { 1, 0.86, 0.25, 1 } or (isThrough and { 0.42, 0.84, 1, 1 } or { 0.35, 0.96, 0.72, 1 }))
      local bx, by, bw, bh = gx + 32, gy + 3, gw - 36, 7
      love.graphics.setColor(0.14, 0.18, 0.28, 1); love.graphics.rectangle("fill", bx, by, bw, bh)
      local fc
      if isShot then
        fc = (pct < 0.45) and { 0.98, 0.88, 0.20, 1 } or ((pct < 0.80) and { 0.98, 0.50, 0.14, 1 } or { 0.96, 0.18, 0.22, 1 })
      elseif isThrough then
        fc = (pct < 0.40) and { 0.24, 0.86, 1, 1 } or ((pct < 0.80) and { 0.18, 0.60, 1, 1 } or { 0.98, 0.62, 0.18, 1 })
      else
        fc = (pct < 0.55) and { 0.22, 0.94, 0.52, 1 } or ((pct < 0.85) and { 0.16, 0.88, 0.96, 1 } or { 0.98, 0.94, 0.30, 1 })
      end
      love.graphics.setColor(fc)
      love.graphics.rectangle("fill", bx, by, math.floor(bw * pct + 0.5), bh)
      -- 4-level power tick marks (Low / Med / Strong / Max)
      love.graphics.setColor(0.04, 0.06, 0.10, 0.75)
      for t = 1, 3 do
        local tx = bx + math.floor(bw * t / 4)
        love.graphics.rectangle("fill", tx, by, 1, bh)
      end
    end
    -- Contextual GK Distribution Hint + 6-second countdown when user GK securely holds the ball!
    if p1.role == "GK" and p1.keeperHands and match.ball.owner == p1 then
      local rem = math.max(0, math.ceil(6.5 - (p1.hold or 0)))
      local hy = ((p1.charge or 0) > 0 or (p1.passCharge or 0) > 0) and (cy - 29) or (cy - 15)
      Pix.box(cx, hy, 214, 13, { 0.05, 0.08, 0.15, 0.94 }, { 0.24, 0.92, 0.56, 1 })
      Pix.print(("GK(%ds) S:PASS X:THRW A:PUNT"):format(rem), cx + 4, hy + 3, 1, { 1, 0.94, 0.30, 1 })
    elseif match.phase == "setpiece" and match.setpiece and match.setpiece.kind == "kickoff" and match.setpiece.team == 1 then
      Pix.box(cx, cy - 15, 168, 13, { 0.05, 0.08, 0.15, 0.92 }, { 0.24, 0.92, 0.56, 1 })
      Pix.print("KICKOFF: AIM + PASS", cx + 4, cy - 12, 1, { 1, 0.94, 0.30, 1 })
    end
  end

  -- 5. BOTTOM-RIGHT: Opponent Active Player Pixel Card
  local p2 = match:opponentActive()
  if p2 then
    local cw, ch = 148, 24
    local cx, cy = W - cw - 10, H - ch - 8
    Pix.box(cx, cy, cw, ch, { 0.06, 0.09, 0.16, 0.92 }, { 0.32, 0.48, 0.70, 1 })
    love.graphics.setColor(cB); love.graphics.rectangle("fill", cx + cw - 24, cy + 2, 22, ch - 4)
    Pix.print(tostring(p2.num or p2.slot), cx + cw - 24, cy + 9, 1, { 1, 1, 1, 1 }, "center", 22, true)
    local nm = ((p2.name or "OPPONENT"):upper()):sub(1, 15)
    Pix.print(nm, cx + 6, cy + 4, 1, { 1, 1, 1, 1 }, "right", cw - 34, true)
    local st = p2.stamina or 1
    love.graphics.setColor(0.16, 0.22, 0.34, 1); love.graphics.rectangle("fill", cx + 6, cy + 15, cw - 34, 4)
    love.graphics.setColor(st > 0.45 and { 0.30, 0.76, 0.98, 1 } or (st > 0.22 and { 1, 0.80, 0.15, 1 } or { 0.95, 0.24, 0.22, 1 }))
    local bw = math.floor((cw - 34) * st)
    love.graphics.rectangle("fill", cx + 6 + (cw - 34 - bw), cy + 15, bw, 4)
  end

  -- 6. MATCH EVENT BANNER (GOAL! / SIUUU! / HALF TIME / FULL TIME / THROW-IN / CORNER)
  if match.banner then
    local txt = (match.banner.text or ""):upper()
    local isGoal = (txt:sub(1, 5) == "GOAL!")
    local isBig = isGoal or txt:find("HALF") or txt:find("FULL")
    if isGoal then
      Pix.arcadeTitle("GOAL!", 0, 78, 4, "center", W)
      local sub = txt:sub(6):gsub("^%s+", "")
      if sub ~= "" then
        Pix.arcadeTitle(sub, 0, 118, 2, "center", W, { 0.40, 0.92, 1, 1 }, { 0.10, 0.44, 0.94, 1 })
      end
    elseif isBig then
      Pix.arcadeTitle(txt, 0, 92, 4, "center", W)
    else
      local bw = math.min(W - 36, math.max(176, Pix.width(txt, 1) + 24))
      local bx = math.floor((W - bw) / 2)
      Pix.box(bx, 54, bw, 20, { 0.06, 0.09, 0.16, 0.92 }, { 1, 0.92, 0.25, 1 })
      Pix.print(Pix.fit(txt, bw - 12, 1, 1), bx + 6, 61, 1, { 1, 0.92, 0.25, 1 }, "center", bw - 12, true)
    end
  end

  -- 6b. Anime-inspired close-up slash overlay for POWER SHOT & SPINNER SHOT!
  if (match.powerKickCinematic or 0) > 0.35 and match.powerKicker then
    local k = math.min(1, ((match.powerKickCinematic or 0) - 0.35) / 0.50)
    local isSpin = (match.specialShotKind == "spinner")
    local bandH = 38
    local bandY = math.floor(H * 0.36)
    love.graphics.setColor(0.03, 0.04, 0.09, 0.86 * k)
    love.graphics.rectangle("fill", 0, bandY, W, bandH)
    local accent = isSpin and { 0.26, 0.90, 1.0, 0.95 * k } or { 1.0, 0.72, 0.14, 0.95 * k }
    local accent2 = isSpin and { 0.78, 0.32, 1.0, 0.80 * k } or { 0.96, 0.24, 0.16, 0.80 * k }
    love.graphics.setColor(accent)
    love.graphics.rectangle("fill", 0, bandY, W, 2)
    love.graphics.rectangle("fill", 0, bandY + bandH - 2, W, 2)
    for i = 1, 14 do
      local sy = bandY + 4 + ((i * 11) % (bandH - 8))
      local sx = ((i * 53 + math.floor((tick or 0) * 420)) % (W + 80)) - 40
      love.graphics.setColor(i % 2 == 0 and accent or accent2)
      love.graphics.rectangle("fill", sx, sy, 28 + (i % 4) * 14, 1)
    end
    local label = isSpin and "SPINNER SHOT!" or "POWER SHOT!"
    local kickerName = ((match.powerKicker.name or "STRIKER"):upper()):sub(1, 18)
    Pix.arcadeTitle(label, 0, bandY + 5, 2, "center", W, accent, accent2)
    Pix.print(kickerName, 0, bandY + 26, 1, { 1, 1, 1, k }, "center", W, true)
  end

  love.graphics.setColor(1, 1, 1, 1)
end

-- Low-res 16-bit Full-Time Match Result Panel (drawn on 640x360 pixel canvas)
function Hud.drawMatchResultPix(match, current, matchResult, user, vw, vh)
  local W, H = vw or 640, vh or 360
  local rw, rh = 300, 178
  local rx, ry = math.floor((W - rw) / 2), math.floor((H - rh) / 2)
  Pix.box(rx, ry, rw, rh, { 0.06, 0.09, 0.16, 0.95 }, { 0.20, 0.88, 0.96, 1 }, { 0.863, 0.078, 0.235, 1 })
  Pix.arcadeTitle(("%s %d - %d %s"):format(current.a.short, matchResult.ga, matchResult.gb, current.b.short), rx, ry + 12, 2, "center", rw)
  local msg = matchResult.pens and (matchResult.winner.short .. " WIN ON PENS")
    or (matchResult.winner and (matchResult.winner.name:upper() .. " WIN") or "MATCH DRAWN")
  local resultCol = not matchResult.winner and { 1, 0.92, 0.30, 1 }
    or (matchResult.winner == user and { 0.45, 1, 0.55, 1 } or { 1, 0.48, 0.48, 1 })
  Pix.print(Pix.fit(msg, rw - 12, 1, 1), rx + 6, ry + 38, 1, resultCol, "center", rw - 12, true)

  local s1, s2 = match.stats[1], match.stats[2]
  local rows = {
    { "SHOTS",   s1.shots,   s2.shots },
    { "PASSES",  s1.passesCompleted .. "/" .. s1.passes, s2.passesCompleted .. "/" .. s2.passes },
    { "LOBS",    s1.lobs,    s2.lobs },
    { "TACKLES", s1.tackles, s2.tackles },
    { "SAVES",   s1.saves,   s2.saves },
  }
  for i, r in ipairs(rows) do
    local y = ry + 62 + (i - 1) * 17
    Pix.print(tostring(r[2]), rx + 16, y, 1, { 1, 0.92, 0.25, 1 }, "right", 76, true)
    Pix.print(r[1],           rx + 100, y, 1, { 0.82, 0.88, 0.96, 1 }, "center", 100)
    Pix.print(tostring(r[3]), rx + 208, y, 1, { 0.45, 0.88, 1, 1 }, "left", 76, true)
  end
  Pix.box(rx + 60, ry + rh - 24, rw - 120, 16, { 0.12, 0.36, 0.56, 1 }, { 0.20, 0.92, 1, 1 })
  Pix.print("ENTER TO CONTINUE", rx + 60, ry + rh - 19, 1, { 1, 0.94, 0.30, 1 }, "center", rw - 120, true)
end

-- 15-Second Broadcast Pre-Game Show Overlay (drawn onto 640x360 pixel canvas with Pix font!)
-- 0..4s: Stadium Aerial Preview | 4..8.5s: Tunnel Walkout | 8.5..11.75s: Home XI | 11.75..15s: Away XI
function Hud.drawIntroPix(match, stadiumName, vw, vh, tick)
  local W, H = vw or 640, vh or 360
  local t = match.introT or 0
  local a, b = match.teams[1], match.teams[2]
  local cA, cB = col(a.home.jersey), col(b.home.jersey)
  local th, bcMeta = BC.themeOf(match)

  -- BEAT 1 (0..4.5s): FULL COMPETITION-SPECIFIC BROADCAST INTRO WITH CUSTOM ARTWORK!
  if t < 4.5 then
    local bg = BC.getImage(th.id)
    if bg then
      local iw, ih = bg:getDimensions()
      local sc = math.max(W / iw, H / ih)
      local ox, oy = math.floor((W - iw * sc) / 2), math.floor((H - ih * sc) / 2)
      love.graphics.setColor(1, 1, 1, 1)
      love.graphics.draw(bg, ox, oy, 0, sc, sc)
      love.graphics.setColor(0.02, 0.04, 0.09, 0.42)
      love.graphics.rectangle("fill", 0, 0, W, H)
    else
      love.graphics.setColor(th.panel[1], th.panel[2], th.panel[3], 0.94)
      love.graphics.rectangle("fill", 0, 0, W, H)
    end

    -- Top competition banner + original crest emblem
    BC.drawCompEmblem(th.id, math.floor(W / 2), 34, 2)
    Pix.arcadeTitle(bcMeta.compName or th.title, 0, 56, 2, "center", W, th.primary, th.accent)
    local stageLine = (bcMeta.stage or match.roundName or th.shortTitle):upper()
    if bcMeta.matchNum then stageLine = stageLine .. ("  ·  MATCH #%d"):format(bcMeta.matchNum) end
    Pix.box(math.floor(W / 2) - 140, 82, 280, 18, th.panel, th.border)
    Pix.print(Pix.fit(stageLine, 268, 1, 1), math.floor(W / 2) - 134, 87, 1, th.primary, "center", 268, true)

    -- Center matchup card: Home Flag + Name vs Away Flag + Name
    local cy = 122
    -- Home team panel (left)
    Pix.box(44, cy, 224, 96, th.panel, th.border)
    love.graphics.setColor(cA); love.graphics.rectangle("fill", 46, cy + 2, 8, 92)
    BC.drawTeamBadge(a, 126, cy + 12, 60, 38)
    Pix.arcadeTitle(a.short, 56, cy + 56, 2, "center", 204)
    Pix.print(Pix.fit(a.name:upper(), 202, 1, 1), 56, cy + 78, 1, { 0.92, 0.96, 1, 1 }, "center", 202)
    if th.id == "league" and bcMeta.homeRank then
      Pix.print(("#%d  (%d PTS)"):format(bcMeta.homeRank, bcMeta.homePts or 0), 56, cy + 87, 1, th.primary, "center", 202)
    end

    -- VS badge
    Pix.box(math.floor(W / 2) - 26, cy + 32, 52, 32, th.panel, th.primary)
    Pix.arcadeTitle("VS", math.floor(W / 2) - 26, cy + 39, 2, "center", 52, th.primary, th.accent)

    -- Away team panel (right)
    Pix.box(W - 268, cy, 224, 96, th.panel, th.border)
    love.graphics.setColor(cB); love.graphics.rectangle("fill", W - 54, cy + 2, 8, 92)
    BC.drawTeamBadge(b, W - 186, cy + 12, 60, 38)
    Pix.arcadeTitle(b.short, W - 260, cy + 56, 2, "center", 204)
    Pix.print(Pix.fit(b.name:upper(), 202, 1, 1), W - 260, cy + 78, 1, { 0.92, 0.96, 1, 1 }, "center", 202)
    if th.id == "league" and bcMeta.awayRank then
      Pix.print(("#%d  (%d PTS)"):format(bcMeta.awayRank, bcMeta.awayPts or 0), W - 260, cy + 87, 1, th.primary, "center", 202)
    end

    -- Bottom stadium & venue strip
    local stadTxt = ("LIVE FROM %s"):format((bcMeta.stadiumName or stadiumName or "NATIONAL STADIUM"):upper())
    Pix.box(64, H - 72, W - 128, 24, th.panel, th.border)
    Pix.print(Pix.fit(stadTxt, W - 140, 1, 1), 70, H - 64, 1, { 0.94, 0.97, 1, 1 }, "center", W - 140, true)
  end

  -- Subtle cinematic letterbox bars top & bottom
  love.graphics.setColor(0.02, 0.03, 0.06, 0.88)
  love.graphics.rectangle("fill", 0, 0, W, 24)
  love.graphics.rectangle("fill", 0, H - 24, W, 24)

  -- Top-left broadcast live bug & timer
  local rem = math.max(0, math.ceil((Match.INTRO_DUR or 15) - t))
  Pix.print(th.bug .. "  " .. th.shortTitle, 12, 9, 1, th.primary, "left", nil, true)
  Pix.box(W - 92, 5, 80, 14, { 0.94, 0.96, 0.98, 1 }, { 0.04, 0.05, 0.09, 1 })
  Pix.print(th.bug, W - 92, 9, 1, { 0.06, 0.08, 0.14, 1 }, "center", 80)
  if math.floor((tick or 0) * 3) % 2 == 0 then
    Pix.box(W - 130, 6, 32, 12, th.accent, nil)
    Pix.print("LIVE", W - 130, 9, 1, { 1, 1, 1, 1 }, "center", 32)
  end

  if t < 4.5 then
    -- Beat 1 full broadcast card already rendered above
  elseif t < 8.5 then
    -- BEAT 2: PLAYERS WALKING OUT OF THE TUNNEL
    local bx, by, bw, bh = 80, H - 76, W - 160, 44
    Pix.box(bx, by, bw, bh, th.panel, th.border)
    Pix.arcadeTitle("PLAYERS ENTERING THE PITCH", bx, by + 8, 1, "center", bw)
    Pix.print(Pix.fit(a.name:upper() .. "   VS   " .. b.name:upper(), bw - 12, 1, 1), bx + 6, by + 26, 1, th.primary, "center", bw - 12, true)
  else
    -- BEAT 3 (8.5..11.75s): HOME STARTING XI | BEAT 4 (11.75..15s): AWAY STARTING XI
    local side = (t < 11.75) and 1 or 2
    local team = match.teams[side]
    local cT, cT2 = col(team.home.jersey), col(team.home.jersey2)
    local fKey = team.formation or "4-4-2"
    local form = Match.FORMATIONS[fKey] or Match.FORMATIONS["4-4-2"]
    local tac = Match.TACTICS[team.tactic] or Match.TACTICS.counter

    local lx, ly, lw, lh = 34, 34, 368, 286
    Pix.box(lx, ly, lw, lh, { 0.05, 0.08, 0.15, 0.94 }, { 0.32, 0.56, 0.82, 1 })
    love.graphics.setColor(cT); love.graphics.rectangle("fill", lx + 2, ly + 2, lw - 4, 28)
    love.graphics.setColor(cT2); love.graphics.rectangle("fill", lx + 2, ly + 30, lw - 4, 3)
    Pix.print((side == 1 and "HOME " or "AWAY ") .. "STARTING XI", lx + 10, ly + 6, 1, { 1, 0.94, 0.30, 1 }, "left", nil, true)
    Pix.print(Pix.fit(team.name:upper() .. "  (" .. fKey .. "  -  " .. tac.name:upper() .. ")", lw - 20, 1, 1), lx + 10, ly + 17, 1, { 1, 1, 1, 1 }, "left", nil, true)

    -- Mini pixel pitch formation graphic on left side of lineup card
    local px, py, pw, ph = lx + 10, ly + 42, 146, 234
    Pix.box(px, py, pw, ph, { 0.14, 0.44, 0.20, 1 }, { 0.85, 0.95, 0.85, 1 })
    for i = 0, 7, 2 do
      love.graphics.setColor(0.18, 0.52, 0.24, 1)
      love.graphics.rectangle("fill", px + 1, py + 1 + math.floor(i * (ph - 2) / 8), pw - 2, math.floor((ph - 2) / 8))
    end
    love.graphics.setColor(1, 1, 1, 0.55)
    love.graphics.rectangle("line", px + 5.5, py + 5.5, pw - 11, ph - 11)
    love.graphics.line(px + 5, py + math.floor(ph / 2), px + pw - 5, py + math.floor(ph / 2))
    love.graphics.circle("line", px + math.floor(pw / 2), py + math.floor(ph / 2), 14)

    for i = 1, 11 do
      local fp = form.pos[i]
      local nx = math.floor(px + 16 + fp[2] * (pw - 32))
      local normY = 1 - math.min(1, fp[1] / 0.52)
      local ny = math.floor(py + 16 + normY * (ph - 36))
      local pl = match:get(side, i)
      local num = (pl and pl.num) or i
      love.graphics.setColor(0.04, 0.05, 0.09, 1); love.graphics.rectangle("fill", nx - 7, ny - 5, 14, 10)
      love.graphics.setColor((i == 1) and { 0.96, 0.78, 0.14, 1 } or cT); love.graphics.rectangle("fill", nx - 6, ny - 4, 12, 8)
      Pix.print(tostring(num), nx - 6, ny - 3, 1, { 1, 1, 1, 1 }, "center", 12, true)
    end

    -- Right side of lineup card: full 11-man numbered squad list
    local sx, sy, sw2 = lx + 164, ly + 42, lw - 174
    for i = 1, 11 do
      local ry = sy + (i - 1) * 21
      if i % 2 == 0 then
        love.graphics.setColor(0.09, 0.13, 0.22, 0.75)
        love.graphics.rectangle("fill", sx, ry, sw2, 19)
      end
      local pl = match:get(side, i)
      local sq = team.squad and team.squad[i]
      local num = (pl and pl.num) or (sq and sq.num) or i
      local role = form.roles[i]
      local ovr = playerOvr(pl, sq, role)
      local nm = ((pl and pl.name) or ("PLAYER " .. i)):upper():sub(1, 13)
      Pix.print(string.format("%2d", num), sx + 4, ry + 6, 1, { 1, 0.94, 0.30, 1 })
      Pix.print(role, sx + 24, ry + 6, 1, { 0.40, 0.90, 1, 1 })
      Pix.print(nm, sx + 50, ry + 6, 1, { 1, 1, 1, 1 })
      Pix.print(tostring(ovr), sx + sw2 - 22, ry + 6, 1, { 0.98, 0.84, 0.16, 1 }, "right", 18)
    end
  end

  -- Bottom letterbox bar: kick-off countdown + skip prompt
  Pix.print(("KICK-OFF IN %02ds"):format(rem), 12, H - 15, 1, { 1, 0.94, 0.30, 1 }, "left", nil, true)
  Pix.print("ENTER / SPACE: SKIP INTRO", W - 180, H - 15, 1, { 0.92, 0.96, 1, 1 }, "right", 168)
  love.graphics.setColor(1, 1, 1, 1)
end

-- Low-res 16-bit pixel jersey icon (drawn on 426x240 canvas)
local function drawPixJersey(x, y, cMain, cTrim, num)
  x, y = math.floor(x), math.floor(y)
  love.graphics.setColor(0.04, 0.05, 0.09, 1)
  love.graphics.rectangle("fill", x - 8, y - 6, 16, 13)
  love.graphics.setColor(cMain)
  love.graphics.rectangle("fill", x - 7, y - 5, 14, 5) -- sleeves
  love.graphics.rectangle("fill", x - 5, y - 5, 10, 11) -- torso
  love.graphics.setColor(cTrim)
  love.graphics.rectangle("fill", x - 2, y - 5, 4, 2)  -- collar
  Pix.print(tostring(num), x - 6, y - 2, 1, { 1, 1, 1, 1 }, "center", 12, true)
end

-- Clean, spacious 16-bit vertical formation pitch (drawn on 426x240 canvas, zero overlap)
local function drawPixFormationBoard(px, py, pw, ph, team, match, cursor, picked)
  px, py, pw, ph = math.floor(px), math.floor(py), math.floor(pw), math.floor(ph)
  local fKey = team.formation or "4-4-2"
  local form = Match.FORMATIONS[fKey] or Match.FORMATIONS["4-4-2"]
  local cKit, cTrim = col(team.home.jersey), col(team.home.jersey2)

  Pix.box(px, py, pw, ph, { 0.14, 0.44, 0.20, 1 }, { 0.85, 0.95, 0.85, 1 })
  for i = 0, 7, 2 do
    love.graphics.setColor(0.18, 0.52, 0.24, 1)
    love.graphics.rectangle("fill", px + 1, py + 1 + math.floor(i * (ph - 2) / 8), pw - 2, math.floor((ph - 2) / 8))
  end
  love.graphics.setColor(0.92, 0.96, 0.92, 0.65)
  love.graphics.rectangle("line", px + 5.5, py + 5.5, pw - 11, ph - 11)
  love.graphics.line(px + 5, py + math.floor(ph / 2), px + pw - 5, py + math.floor(ph / 2))
  love.graphics.circle("line", px + math.floor(pw / 2), py + math.floor(ph / 2), 14)
  love.graphics.rectangle("line", px + math.floor(pw/2) - 24, py + 5.5, 48, 16)
  love.graphics.rectangle("line", px + math.floor(pw/2) - 24, py + ph - 21.5, 48, 16)

  local pts = {}
  for i = 1, 11 do
    local fp = form.pos[i]
    local nx = math.floor(px + 18 + fp[2] * (pw - 36))
    local normY = 1 - math.min(1, fp[1] / 0.52)
    local ny = math.floor(py + 14 + normY * (ph - 34))
    pts[i] = { x = nx, y = ny }
  end

  -- Subtle formation links
  love.graphics.setColor(0.80, 1, 0.80, 0.35)
  for i = 2, 11 do
    for j = i + 1, 11 do
      local dx, dy = pts[i].x - pts[j].x, pts[i].y - pts[j].y
      if math.sqrt(dx*dx + dy*dy) < pw * 0.34 then
        love.graphics.line(pts[i].x, pts[i].y, pts[j].x, pts[j].y)
      end
    end
  end

  for i = 1, 11 do
    local pt = pts[i]
    local pl = match and match:get(1, i) or (team.squad and team.squad[i])
    local sq = team.squad and team.squad[i]
    local num = (pl and pl.num) or (sq and sq.num) or i
    if cursor == i or picked == i then
      love.graphics.setColor(picked == i and { 0.25, 1, 0.45, 1 } or { 1, 0.92, 0.20, 1 })
      love.graphics.rectangle("line", pt.x - 10.5, pt.y - 7.5, 21, 15)
    end
    local jCol = (i == 1) and { 0.96, 0.78, 0.14, 1 } or cKit
    local jTrim = (i == 1) and { 0.10, 0.12, 0.18, 1 } or cTrim
    drawPixJersey(pt.x, pt.y, jCol, jTrim, num)
    local surname = ((pl and pl.name) or ("P" .. i)):match("%S+$") or "P"
    if #surname > 5 then surname = surname:sub(1, 5) end
    -- Compact shadowed surname right under jersey (no bulky overlapping black box)
    Pix.print(surname, pt.x - 16, pt.y + 8, 1, { 1, 1, 1, 1 }, "center", 32, true)
  end
end

-- Redesigned 16-bit In-Game PAUSE MENU (clean 2-column layout over dark slate + scanlines)
function Hud.drawPausePix(match, pauseSel, diffIdx, hasReplay)
  local W, H = Hud.UW, Hud.UH
  local team, opp = match.teams[1], match.teams[2]
  local fKey = team.formation or "4-4-2"
  local tac = Match.TACTICS[team.tactic] or Match.TACTICS.counter
  local diffName = Match.DIFFICULTIES[Match.DIFF_KEYS[diffIdx]].name:upper()

  -- Clean dark navy broadcast backdrop with subtle scanlines
  love.graphics.setColor(0.05, 0.08, 0.14, 0.95)
  love.graphics.rectangle("fill", 0, 0, W, H)
  love.graphics.setColor(0.08, 0.12, 0.20, 0.6)
  for y = 0, H, 4 do love.graphics.rectangle("fill", 0, y, W, 2) end

  -- Top bar with Nepal crimson/navy accent + live score
  Pix.box(0, 0, W, 24, { 0.07, 0.11, 0.19, 1 }, nil)
  love.graphics.setColor(0.863, 0.078, 0.235, 1); love.graphics.rectangle("fill", 0, 23, W/2, 2)
  love.graphics.setColor(0.000, 0.220, 0.576, 1); love.graphics.rectangle("fill", W/2, 23, W/2, 2)
  Pix.arcadeTitle("PAUSED", 12, 5, 2, "left")

  local displayLimit = ((match.scheduledDuration or (2 * match.half)) / (2 * match.half)) * 90
  local totalSec = math.min(displayLimit * 60, math.floor((match.clock / (2 * match.half)) * 90 * 60))
  local clockStr = ("%02d:%02d"):format(math.floor(totalSec / 60), totalSec % 60)
  local scoreStr = ("%s %d-%d %s  %s"):format(team.short, match.score[1], match.score[2], opp.short, clockStr)
  Pix.box(W - 154, 4, 144, 16, { 0.04, 0.07, 0.12, 1 }, { 0.30, 0.48, 0.72, 1 })
  Pix.print(scoreStr, W - 154, 9, 1, { 1, 0.94, 0.30, 1 }, "center", 144, true)

  -- Left column: 8 crisp chunky arcade action rows
  local mx, my, mw, mh = 10, 30, 186, 184
  Pix.box(mx, my, mw, mh, { 0.07, 0.11, 0.18, 1 }, { 0.35, 0.54, 0.76, 1 }, { 0.863, 0.078, 0.235, 1 })
  local items = {
    { lbl = "RESUME MATCH",     edit = false },
    { lbl = "GAME PLAN (XI)",   edit = false },
    { lbl = "INSTANT REPLAY",   edit = false, dim = not hasReplay },
    { lbl = "FORM  <" .. fKey .. ">",          edit = true },
    { lbl = "STYLE <" .. tac.name:sub(1, 8):upper() .. ">", edit = true },
    { lbl = "LEVEL <" .. diffName:sub(1, 8) .. ">",         edit = true },
    { lbl = "QUIT MATCH",       edit = false },
    { lbl = ("SUBS %d/3"):format(match.substitutionsUsed and match.substitutionsUsed[1] or 0), edit = false },
  }
  for i, it in ipairs(items) do
    local iy = my + 6 + (i - 1) * 22
    local sel = (i == pauseSel)
    local fill = sel and { 0.12, 0.36, 0.58, 1 } or { 0.10, 0.15, 0.24, 1 }
    local bdr  = sel and { 1, 0.92, 0.22, 1 }    or { 0.20, 0.28, 0.42, 1 }
    Pix.box(mx + 6, iy, mw - 12, 21, fill, bdr)
    if sel then Pix.ballIcon(mx + 9, iy + 6, 1) end
    local tc = it.dim and { 0.45, 0.50, 0.60, 1 } or (sel and { 1, 0.94, 0.30, 1 } or { 0.92, 0.96, 1, 1 })
      local labelX = mx + (sel and 23 or 12)
      Pix.print(Pix.fit(it.lbl, mx + mw - 10 - labelX, 1, 1), labelX, iy + 7, 1, tc, "left", nil, true)
  end

  -- Right column: Spacious Formation Pitch + Compact Club Info Header
  local rx, ry, rw, rh = 204, 30, 212, 184
  Pix.box(rx, ry, rw, 20, { 0.07, 0.11, 0.18, 1 }, { 0.35, 0.54, 0.76, 1 })
  Pix.print(Pix.fit(team.short .. "  OVR:" .. Hud.teamOvr(team) .. "  " .. fKey, rw - 8, 1, 1), rx + 4, ry + 7, 1, { 0.35, 0.92, 1, 1 }, "center", rw - 8, true)
  drawPixFormationBoard(rx, ry + 22, rw, rh - 22, team, match)

  -- Bottom bar
  Pix.box(0, H - 18, W, 18, { 0.04, 0.07, 0.13, 1 }, nil)
  Pix.print("ARROWS:NAV  L/R:EDIT  ENTER:OK  P:RESUME", 0, H - 12, 1, { 1, 0.92, 0.25, 1 }, "center", W)
end

-- Redesigned 16-bit GAME PLAN / TEAM MANAGEMENT (clean spacious pitch + crisp squad table)
function Hud.drawMgmtPix(team, match)
  local W, H = Hud.UW, Hud.UH
  local st = Hud.mgmt
  local fKey = team.formation or "4-4-2"
  local form = Match.FORMATIONS[fKey] or Match.FORMATIONS["4-4-2"]
  local tac = Match.TACTICS[team.tactic] or Match.TACTICS.counter

  love.graphics.setColor(0.05, 0.08, 0.14, 1); love.graphics.rectangle("fill", 0, 0, W, H)
  love.graphics.setColor(0.08, 0.12, 0.20, 0.6)
  for y = 0, H, 4 do love.graphics.rectangle("fill", 0, y, W, 2) end

  Pix.box(0, 0, W, 24, { 0.07, 0.11, 0.19, 1 }, nil)
  love.graphics.setColor(0.863, 0.078, 0.235, 1); love.graphics.rectangle("fill", 0, 23, W/2, 2)
  love.graphics.setColor(0.000, 0.220, 0.576, 1); love.graphics.rectangle("fill", W/2, 23, W/2, 2)
  Pix.arcadeTitle("GAME PLAN", 10, 5, 2, "left")
  Pix.print(Pix.fit(team.short .. "  " .. fKey .. "  " .. tac.name:upper(), 198, 1, 1), W - 216, 9, 1, { 0.35, 0.92, 1, 1 }, "right", 198, true)

  -- Left: Spacious 12-formation pitch board
  drawPixFormationBoard(8, 30, 192, 186, team, match, st.cursor, st.picked)

  -- Right: Clean 11-player squad table
  local rx, ry, rw, rh = 206, 30, 212, 186
  Pix.box(rx, ry, rw, rh, { 0.07, 0.11, 0.18, 1 }, { 0.35, 0.54, 0.76, 1 })
  -- Table header
  love.graphics.setColor(0.11, 0.17, 0.28, 1); love.graphics.rectangle("fill", rx + 2, ry + 2, rw - 4, 13)
  Pix.print("#", rx + 6, ry + 5, 1, { 0.65, 0.80, 1, 1 })
  Pix.print("POS", rx + 22, ry + 5, 1, { 0.65, 0.80, 1, 1 })
  Pix.print("PLAYER", rx + 46, ry + 5, 1, { 0.65, 0.80, 1, 1 })
  Pix.print("OVR", rx + rw - 24, ry + 5, 1, { 0.65, 0.80, 1, 1 }, "right", 18)

  for i = 1, 11 do
    local y = ry + 16 + (i - 1) * 15
    local isCur, isPick = (i == st.cursor), (i == st.picked)
    if isPick or isCur then
      love.graphics.setColor(isPick and { 0.14, 0.52, 0.28, 1 } or { 0.14, 0.36, 0.58, 1 })
      love.graphics.rectangle("fill", rx + 2, y, rw - 4, 14)
    elseif i % 2 == 0 then
      love.graphics.setColor(0.09, 0.13, 0.22, 0.7)
      love.graphics.rectangle("fill", rx + 2, y, rw - 4, 14)
    end
    local pl = match and match:get(1, i) or (team.squad and team.squad[i])
    local sq = team.squad and team.squad[i]
    local num = (pl and pl.num) or (sq and sq.num) or i
    local name = ((pl and pl.name) or ("P" .. i)):sub(1, 13)
    local role = form.roles[i]
    local ovr = playerOvr(pl, sq, role)
    Pix.print(string.format("%2d", num), rx + 4, y + 4, 1, { 1, 0.92, 0.25, 1 })
    Pix.print(role, rx + 22, y + 4, 1, { 0.35, 0.88, 1, 1 })
    Pix.print(name, rx + 46, y + 4, 1, { 1, 1, 1, 1 })
    Pix.print(tostring(ovr), rx + rw - 24, y + 4, 1, { 0.98, 0.84, 0.16, 1 }, "right", 18)
  end

  Pix.box(0, H - 18, W, 18, { 0.04, 0.07, 0.13, 1 }, nil)
  local hint = st.picked and "PICK TARGET + ENTER TO SWAP  ESC:BACK" or "F:FORM  L/R:TACTIC  ENTER:SWAP  ESC:BACK"
  Pix.print(hint, 0, H - 12, 1, { 1, 0.92, 0.25, 1 }, "center", W)
end

-- Crisp 16-bit GAME PLAN / PAUSE MENU (flat pixel art, 2px borders, crimson/navy trim, zero blur)
function Hud.drawPause(match, pauseSel, diffIdx, fonts)
  local sw, sh = love.graphics.getDimensions()
  local team = match.teams[1]
  local fKey = team.formation or "4-4-2"
  local tac = Match.TACTICS[team.tactic] or Match.TACTICS.counter
  local diffName = Match.DIFFICULTIES[Match.DIFF_KEYS[diffIdx]].name:upper()

  love.graphics.setLineStyle("rough")
  -- Solid dark slate-navy backdrop with subtle vertical stripes (zero muddy overlay!)
  love.graphics.setColor(0.06, 0.09, 0.16, 0.96)
  love.graphics.rectangle("fill", 0, 0, sw, sh)
  for i = 0, 15, 2 do
    love.graphics.setColor(0.08, 0.12, 0.20, 0.6)
    love.graphics.rectangle("fill", math.floor(i * sw / 16), 0, math.floor(sw / 16), sh)
  end

  -- Top bar with crimson (#DC143C) & navy (#003893) Nepal accent trim
  love.graphics.setColor(0.08, 0.12, 0.20, 1)
  love.graphics.rectangle("fill", 0, 0, sw, 52)
  love.graphics.setColor(0.863, 0.078, 0.235, 1); love.graphics.rectangle("fill", 0, 50, math.floor(sw * 0.5), 3)
  love.graphics.setColor(0.000, 0.220, 0.576, 1); love.graphics.rectangle("fill", math.floor(sw * 0.5), 50, math.ceil(sw * 0.5), 3)
  love.graphics.setFont(fonts.m)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.print("GAME PLAN / PAUSE MENU", 24, 14)

  -- Clean flat pixel tab buttons along top bar
  local tabs = { "RESUME", "GAME PLAN", "TACTICS", "SETTINGS", "QUIT" }
  for i, tb in ipairs(tabs) do
    local tx = sw - 540 + (i - 1) * 104
    local active = (i == 2)
    love.graphics.setColor(active and { 0.10, 0.30, 0.48, 1 } or { 0.11, 0.16, 0.25, 1 })
    love.graphics.rectangle("fill", tx, 10, 96, 30)
    love.graphics.setColor(active and { 0.13, 0.83, 0.93, 1 } or { 0.22, 0.30, 0.42, 1 })
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", tx, 10, 96, 30)
    love.graphics.setLineWidth(1)
    love.graphics.setFont(fonts.xs or fonts.s)
    love.graphics.setColor(active and { 1, 1, 1, 1 } or { 0.72, 0.78, 0.88, 1 })
    love.graphics.printf(tb, tx, 19, 96, "center")
  end

  -- Left panel: vertical menu actions with sharp 2px borders and crimson/navy trim
  local mx, my, mw, mh = 28, 76, 332, 412
  love.graphics.setColor(0.09, 0.13, 0.20, 1)
  love.graphics.rectangle("fill", mx, my, mw, mh)
  love.graphics.setColor(0.22, 0.30, 0.42, 1)
  love.graphics.setLineWidth(2)
  love.graphics.rectangle("line", mx, my, mw, mh)
  love.graphics.setLineWidth(1)
  -- Top & bottom crimson/navy trim bars
  love.graphics.setColor(0.863, 0.078, 0.235, 1); love.graphics.rectangle("fill", mx, my, math.floor(mw/2), 4)
  love.graphics.setColor(0.000, 0.220, 0.576, 1); love.graphics.rectangle("fill", mx + math.floor(mw/2), my, math.ceil(mw/2), 4)
  love.graphics.setColor(0.863, 0.078, 0.235, 1); love.graphics.rectangle("fill", mx, my + mh - 4, math.floor(mw/2), 4)
  love.graphics.setColor(0.000, 0.220, 0.576, 1); love.graphics.rectangle("fill", mx + math.floor(mw/2), my + mh - 4, math.ceil(mw/2), 4)

  local items = {
    "RESUME MATCH",
    "GAME PLAN (SQUAD)",
    "FORMATION: < " .. fKey .. " >",
    "TACTIC: < " .. tac.name:upper() .. " >",
    "DIFFICULTY: < " .. diffName .. " >",
    "QUIT MATCH",
  }
  for i, label in ipairs(items) do
    local iy = my + 20 + (i - 1) * 62
    local sel = (i == pauseSel)
    love.graphics.setColor(sel and { 0.10, 0.26, 0.42, 1 } or { 0.12, 0.17, 0.26, 1 })
    love.graphics.rectangle("fill", mx + 16, iy, mw - 32, 48)
    love.graphics.setColor(sel and { 0.13, 0.83, 0.93, 1 } or { 0.22, 0.30, 0.42, 1 })
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", mx + 16, iy, mw - 32, 48)
    love.graphics.setLineWidth(1)
    if sel then
      love.graphics.setColor(0.13, 0.83, 0.93, 1)
      love.graphics.polygon("fill", mx + 6, iy + 16, mx + 14, iy + 24, mx + 6, iy + 32)
    end
    love.graphics.setFont(fonts.s)
    love.graphics.setColor(sel and { 0.98, 0.88, 0.22, 1 } or { 0.92, 0.95, 1, 1 })
    love.graphics.print(label, mx + 28, iy + 15)
  end

  -- Center panel: clean green 16-bit tactical formation diagram
  local bx, by, bw, bh = mx + mw + 28, 76, 520, 496
  drawFormationBoard(bx, by, bw, bh, team, match, fonts)

  -- Right panel: structured team summary box with sharp 2px border
  local ix, iy, iw, ih = bx + bw + 24, 76, sw - (bx + bw + 52), 182
  if iw >= 160 then
    love.graphics.setColor(0.09, 0.13, 0.20, 1)
    love.graphics.rectangle("fill", ix, iy, iw, ih)
    love.graphics.setColor(0.22, 0.30, 0.42, 1)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", ix, iy, iw, ih)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(0.863, 0.078, 0.235, 1); love.graphics.rectangle("fill", ix, iy, iw, 4)
    local rows = {
      { "TEAM:",      team.short },
      { "FORMATION:", fKey },
      { "OVR:",       tostring(Hud.teamOvr(team)) },
      { "STYLE:",     tac.name:upper() },
      { "LEVEL:",     diffName },
    }
    love.graphics.setFont(fonts.s)
    for r, row in ipairs(rows) do
      local ry = iy + 18 + (r - 1) * 30
      love.graphics.setColor(0.68, 0.78, 0.92, 1); love.graphics.print(row[1], ix + 14, ry)
      love.graphics.setColor(0.98, 0.84, 0.16, 1); love.graphics.printf(row[2], ix + 14, ry, iw - 28, "right")
    end
  end

  -- Bottom bar: crisp mini-radar pitch + clean key prompts
  local barY = sh - 46
  love.graphics.setColor(0.07, 0.10, 0.17, 1)
  love.graphics.rectangle("fill", 0, barY, sw, 46)
  love.graphics.setColor(0.22, 0.30, 0.42, 1)
  love.graphics.rectangle("fill", 0, barY, sw, 2)
  -- Mini radar tucked cleanly on bottom-right above the bar
  if iw >= 184 then
    local rx, ry, rw, rh = ix, iy + ih + 22, 184, 102
    love.graphics.setColor(0.10, 0.24, 0.14, 1); love.graphics.rectangle("fill", rx, ry, rw, rh)
    love.graphics.setColor(0.9, 0.96, 0.9, 0.75); love.graphics.setLineWidth(2); love.graphics.rectangle("line", rx, ry, rw, rh)
    love.graphics.setLineWidth(1)
    love.graphics.line(rx + rw/2, ry, rx + rw/2, ry + rh)
    love.graphics.circle("line", rx + rw/2, ry + rh/2, 14)
    local cA, cB = col(match.teams[1].home.jersey), col(match.teams[2].home.jersey)
    for _, p in ipairs(match.players) do
      love.graphics.setColor((p.team == 1) and cA or cB)
      love.graphics.rectangle("fill", math.floor(rx + 4 + (p.x / Match.W) * (rw - 8)) - 2, math.floor(ry + 4 + (p.y / Match.H) * (rh - 8)) - 2, 4, 4)
    end
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.rectangle("fill", math.floor(rx + 4 + (match.ball.x / Match.W) * (rw - 8)) - 2, math.floor(ry + 4 + (match.ball.y / Match.H) * (rh - 8)) - 2, 4, 4)
  end
  love.graphics.setFont(fonts.s)
  love.graphics.setColor(0.92, 0.96, 1, 1)
  love.graphics.printf("UP/DOWN NAVIGATE   ·   LEFT/RIGHT ADJUST   ·   ENTER SELECT   ·   P/ESC RESUME", 0, barY + 15, sw, "center")
  love.graphics.setColor(1, 1, 1, 1)
end

---------------------------------------------------------------- Team Management UI
Hud.mgmt = { cursor = 1, picked = nil }

function Hud.mgmtReset()
  Hud.mgmt.cursor = 1
  Hud.mgmt.picked = nil
end

function Hud.mgmtKey(k, team, match)
  local st = Hud.mgmt
  if k == "up" or k == "w" then
    st.cursor = (st.cursor - 2) % 11 + 1
  elseif k == "down" or k == "s" then
    st.cursor = st.cursor % 11 + 1
  elseif k == "f" or k == "]" or k == "[" then
    local fks = Match.FORMATION_KEYS
    local idx = 1
    for i, fk in ipairs(fks) do if fk == (team.formation or "4-4-2") then idx = i; break end end
    idx = (k == "[") and ((idx - 2) % #fks + 1) or (idx % #fks + 1)
    team.formation = fks[idx]
    if match then match:applyFormation(1, fks[idx]) end
  elseif k == "left" or k == "a" or k == "right" or k == "d" then
    local keys = Match.TACTIC_KEYS
    local idx = 1
    for i, tk in ipairs(keys) do if tk == team.tactic then idx = i; break end end
    idx = (k == "left" or k == "a") and ((idx - 2) % #keys + 1) or (idx % #keys + 1)
    team.tactic = keys[idx]
  elseif k == "return" or k == "kpenter" or k == "space" then
    if not st.picked then
      st.picked = st.cursor
    else
      if st.picked ~= st.cursor then
        if match then
          match:swapPlayers(1, st.picked, st.cursor)
        elseif team.squad then
          team.squad[st.picked], team.squad[st.cursor] = team.squad[st.cursor], team.squad[st.picked]
        end
      end
      st.picked = nil
    end
  end
end

function Hud.drawMgmt(team, match, fonts, topOffset)
  local sw, sh = love.graphics.getDimensions()
  local y0 = (topOffset or 0) + 16
  local st = Hud.mgmt
  local cKit = col(team.home.jersey)
  local fKey = team.formation or "4-4-2"
  local form = Match.FORMATIONS[fKey] or Match.FORMATIONS["4-4-2"]

  -- Dim backdrop
  love.graphics.setColor(0.05, 0.08, 0.14, 0.95)
  love.graphics.rectangle("fill", 0, topOffset or 0, sw, sh - (topOffset or 0))

  -- Title bar
  love.graphics.setColor(cKit)
  love.graphics.rectangle("fill", 28, y0, 8, 40, 3, 3)
  love.graphics.setFont(fonts.l)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.print("GAME PLAN  ·  " .. team.name:upper() .. "  (" .. fKey .. ")", 46, y0 - 2)

  -- Left panel: Live 12-formation vertical pitch diagram
  local px, py, pw, ph = 28, y0 + 54, math.floor(sw * 0.44), sh - y0 - 102
  drawFormationBoard(px, py, pw, ph, team, match, fonts, st.cursor, st.picked)

  -- Right top: Tactic + Formation selector card
  local rx = px + pw + 24
  local rw = sw - rx - 28
  local tac = Match.TACTICS[team.tactic] or Match.TACTICS.counter
  love.graphics.setColor(0.11, 0.15, 0.24, 1)
  love.graphics.rectangle("fill", rx, py, rw, 94, 8, 8)
  love.graphics.setFont(fonts.s)
  love.graphics.setColor(0.68, 0.76, 0.88, 1)
  love.graphics.print("FORMATION (F or [/])", rx + 16, py + 8)
  love.graphics.print("TACTIC (Left/Right)", rx + rw * 0.50, py + 8)
  love.graphics.setFont(fonts.m)
  love.graphics.setColor(0.35, 0.95, 1, 1)
  love.graphics.print("< " .. fKey .. " >", rx + 16, py + 28)
  love.graphics.setColor(1, 0.92, 0.25, 1)
  love.graphics.print("< " .. tac.name:upper() .. " >", rx + rw * 0.50, py + 28)
  love.graphics.setFont(fonts.s)
  love.graphics.setColor(0.86, 0.9, 0.98, 0.9)
  love.graphics.print(TACTIC_DESC[team.tactic] or "", rx + 16, py + 62)

  -- Right bottom: Starting XI squad list (11 Nepali players with unique numbers & stats)
  local ly = py + 104
  local lh = ph - 104
  love.graphics.setColor(0.10, 0.13, 0.21, 1)
  love.graphics.rectangle("fill", rx, ly, rw, lh, 8, 8)
  local rowH = math.floor((lh - 16) / 11)
  for i = 1, 11 do
    local ry = ly + 8 + (i - 1) * rowH
    local isCur = (i == st.cursor)
    local isPick = (i == st.picked)
    if isPick then
      love.graphics.setColor(0.18, 0.55, 0.32, 0.65)
      love.graphics.rectangle("fill", rx + 8, ry, rw - 16, rowH - 2, 4, 4)
    elseif isCur then
      love.graphics.setColor(0.22, 0.42, 0.78, 0.55)
      love.graphics.rectangle("fill", rx + 8, ry, rw - 16, rowH - 2, 4, 4)
    end
    local pl = match and match:get(1, i) or (team.squad and team.squad[i])
    local sq = team.squad and team.squad[i]
    local name = (pl and pl.name) or ("Player " .. i)
    local num = (pl and pl.num) or (sq and sq.num) or i
    local role = form.roles[i]
    local stam = (pl and pl.stamina) or 1.0
    local statStr
    if role == "GK" then
      statStr = ("DIV %d  PAS %d"):format((pl and pl.div) or (sq and sq.div) or 75, (pl and pl.pas) or (sq and sq.pas) or 70)
    else
      statStr = ("PAS %d  DEF %d  SHT %d"):format(
        (pl and pl.pas) or (sq and sq.pas) or 75,
        (pl and pl.defStat) or (sq and sq.def) or 70,
        (pl and pl.shtStat) or (sq and sq.sht) or 70)
    end
    love.graphics.setFont(fonts.s)
    love.graphics.setColor(1, 0.92, 0.25, 1)
    love.graphics.print(string.format("%2d", num), rx + 16, ry + 5)
    love.graphics.setColor(0.62, 0.82, 1, 1)
    love.graphics.print(role, rx + 46, ry + 5)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.print(name, rx + 88, ry + 5)
    love.graphics.setFont(fonts.xs or fonts.s)
    love.graphics.setColor(0.76, 0.84, 0.95, 0.92)
    love.graphics.print(statStr, rx + 266, ry + 7)
    -- Stamina mini-bar
    local barX, barW = rx + rw - 76, 62
    love.graphics.setColor(1, 1, 1, 0.15)
    love.graphics.rectangle("fill", barX, ry + 10, barW, 6, 2, 2)
    love.graphics.setColor(stam > 0.45 and { 0.25, 0.9, 0.42, 1 } or { 1, 0.75, 0.15, 1 })
    love.graphics.rectangle("fill", barX, ry + 10, barW * stam, 6, 2, 2)
  end

  -- Bottom hint
  love.graphics.setFont(fonts.s)
  love.graphics.setColor(0.75, 0.82, 0.92, 0.85)
  local msg = st.picked
    and "Select another player and press ENTER to swap positions   ·   ESC back"
    or  "Up/Down: player   ENTER: swap   F or [/]: 12 formations   Left/Right: tactic   ESC: back"
  love.graphics.print(msg, 28, sh - 32)
  love.graphics.setColor(1, 1, 1, 1)
end

return Hud
