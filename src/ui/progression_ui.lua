-- progression_ui.lua — Account Progression, Unlock Milestones & Achievements (1280x720 HD UI).
-- Reads real data from PowerProfile, PowerCatalog, PowerProgression, and Training Progress.
local T        = require("src.ui.theme")
local Typo     = require("src.ui.typography")
local Anim     = require("src.ui.anim")
local Icons    = require("src.ui.icons")
local UI       = require("src.ui.components")
local Catalog  = require("src.gameplay.abilities.powers.catalog")
local Prog     = require("src.gameplay.abilities.powers.progression")
local Profile  = require("src.data.power_profile")
local Training = require("src.gameplay.training.training")
local TrProg   = require("src.gameplay.training.progress")

local PUI = {}
local C = T.col
local lg = love and love.graphics

local function rankTitle(lv)
  if lv >= 40 then return "WORLD LEGEND"
  elseif lv >= 30 then return "INTERNATIONAL ICON"
  elseif lv >= 20 then return "CAPTAIN ELITE"
  elseif lv >= 12 then return "FIRST-TEAM STAR"
  elseif lv >= 6  then return "RISING PRO"
  else return "ACADEMY PROSPECT" end
end

local function milestoneProgress(def, prof)
  local rec = prof.powers and prof.powers[def.id]
  if rec and rec.unlocked then return 1, "UNLOCKED", true end
  local u = def.unlock
  if not u or u.kind == "starter" then return 1, "STARTER", true end
  if u.kind == "stat" then
    local cur = (prof.stats and prof.stats[u.stat]) or 0
    return math.min(1, cur / math.max(1, u.count)), ("%d / %d"):format(cur, u.count), false
  elseif u.kind == "powerLevel" then
    local cur = (prof.powers and prof.powers[u.power] and prof.powers[u.power].level) or 0
    return math.min(1, cur / math.max(1, u.level)), ("LV %d / %d"):format(cur, u.level), false
  elseif u.kind == "accountLevel" then
    local lv = (prof.account and prof.account.level) or 1
    return math.min(1, lv / math.max(1, u.level)), ("LV %d / %d"):format(lv, u.level), false
  end
  return 0, "LOCKED", false
end

function PUI.key(k)
  if k == "escape" or k == "backspace" then return "back" end
  return nil
end

function PUI.draw(onBack, onOpenPowers)
  Anim.enterScreen("progression")
  local prof = Profile.get()
  local acc = prof.account or { level = 1, xp = 0 }
  local need = Prog.accountXpToNext(acc.level) or 0
  local tr = Training.loadProgress()
  local trPct = math.floor(Training.overallProgress(tr) * 100 + 0.5)
  local medals = TrProg.medalCount(tr)

  UI.background("progression", T.mode.progression, { dark = 0.84, atmosphere = 0.95 })
  local top = UI.header("PLAYER JOURNEY  ·  XP & MILESTONES", "PROGRESSION", {
    icon = "progression",
    accent = T.mode.progression,
    rightPill = ("ACCOUNT LV %d / %d"):format(acc.level, Catalog.ACCOUNT.MAX_LEVEL),
  })

  local pad = T.padX
  local bottom = UI.contentBottom()

  -- Top Hero Account Level & XP Banner
  local bannerH = 124
  UI.panel(pad, top, UI.W - pad * 2, bannerH, {
    fill = C.card, border = T.mode.progression, accent = T.mode.progression, radius = 16,
  })
  Icons.badge("progression", pad + 24, top + 28, 68, T.mode.progression, { radius = 16, iconSize = 48 })
  Typo.draw(rankTitle(acc.level), pad + 112, top + 22, "label", T.mode.progression, { bold = true })
  Typo.draw("LEVEL " .. acc.level, pad + 112, top + 44, "h1", C.text)

  local barX = pad + 320
  local barW = UI.W - pad * 2 - 350
  local pct = need > 0 and (acc.xp / need) or 1
  Typo.draw("EXPERIENCE TO NEXT LEVEL", barX, top + 34, "label", C.text2)
  Typo.draw(need > 0 and ("%d / %d XP"):format(acc.xp, need) or "MAX LEVEL", barX, top + 34, "numSm", C.goldHi, { align = "right", w = barW, bold = true })
  UI.xpBar("prog_acc_xp", barX, top + 58, barW, 18, pct, { color = T.mode.progression })
  Typo.draw("+40 PLAYED  ·  +30 WIN  ·  +10 GOAL  ·  +15 CLEAN SHEET",
    barX, top + 86, "micro", C.muted, { fit = true, w = barW })

  -- Lower 2-Column Layout: Left = Power Unlock Milestones, Right = Achievements & Training Mastery
  local bodyY = top + bannerH + 20
  local bodyH = bottom - bodyY
  local leftW = 690
  local rightX = pad + leftW + 24
  local rightW = UI.W - pad - rightX

  -- Left Panel: Unlock Milestones
  UI.panel(pad, bodyY, leftW, bodyH, {
    fill = C.card, border = C.lineHi, title = "POWER UNLOCK MILESTONES", icon = "powerlab", accent = T.mode.powers, radius = 14,
  })
  local rowY = bodyY + 52
  local rowH = 52
  local shown = math.min(6, #Catalog.POWERS)
  for i = 1, shown do
    local def = Catalog.POWERS[i]
    local frac, label, done = milestoneProgress(def, prof)
    local ry = rowY + (i - 1) * (rowH + 6)
    if ry + rowH > bodyY + bodyH - 12 then break end
    if lg then
      UI.set(C.base, 0.65); lg.rectangle("fill", pad + 16, ry, leftW - 32, rowH, 10, 10)
    end
    local catCol = T.category[def.category] or C.cyan
    Icons.draw(done and "check" or def.category, pad + 28, ry + 14, 24, { tint = done and C.greenHi or catCol })
    Typo.draw(def.name, pad + 64, ry + 8, "h3", done and C.greenHi or C.text, { bold = true })
    Typo.draw(label, pad + 64, ry + 8, "numSm", done and C.greenHi or C.goldHi, { align = "right", w = leftW - 100, bold = true })
    UI.xpBar("prog_ms_" .. def.id, pad + 64, ry + 32, leftW - 100, 8, frac, { color = done and C.greenHi or catCol })
  end

  -- Right Panel: Achievements & Training Medals
  UI.panel(rightX, bodyY, rightW, bodyH, {
    fill = C.card, border = C.lineHi, title = "ACHIEVEMENTS & MASTERY", icon = "achievements", accent = C.gold, radius = 14,
  })

  local stats = prof.stats or {}
  local achs = {
    { title = "FIRST VICTORY",      desc = "Win a World Cup match",             cur = stats.wins or 0,            goal = 1,  icon = "worldcup" },
    { title = "CLINICAL FINISHER",  desc = "Score 10 goals in tournaments",     cur = stats.goals or 0,           goal = 10, icon = "attack" },
    { title = "CLEAN SHEET WALL",   desc = "Keep 3 clean sheets",               cur = stats.cleanSheets or 0,     goal = 3,  icon = "defence" },
    { title = "PASS MASTER",        desc = "Complete 50 passes",                cur = stats.passesCompleted or 0, goal = 50, icon = "tactics" },
    { title = "TRAINING GRADUATE",  desc = "Complete Training Ground lessons",  cur = trPct,                        goal = 100, icon = "training" },
    { title = "SKILL MEDALIST",     desc = "Earn 3 Skill Game medals",          cur = medals,                       goal = 3,  icon = "achievements" },
  }

  local ay = bodyY + 52
  for i, a in ipairs(achs) do
    local done = a.cur >= a.goal
    local ry = ay + (i - 1) * 56
    if ry + 50 > bodyY + bodyH - 10 then break end
    if lg then
      UI.set(done and T.alpha(C.green, 0.14) or T.alpha(C.base, 0.65))
      lg.rectangle("fill", rightX + 16, ry, rightW - 32, 48, 10, 10)
      if done then
        UI.set(C.greenHi, 0.55)
        lg.rectangle("line", rightX + 16.5, ry + 0.5, rightW - 33, 47, 10, 10)
      end
    end
    Icons.draw(done and "achievements" or a.icon, rightX + 28, ry + 12, 24, { tint = done and C.goldHi or C.text2 })
    Typo.draw(a.title, rightX + 62, ry + 7, "label", done and C.goldHi or C.text, { bold = true })
    Typo.draw(a.desc, rightX + 62, ry + 25, "bodySm", C.text2, { fit = true, w = rightW - 190 })
    Typo.draw(done and "DONE" or ("%d/%d"):format(math.min(a.cur, a.goal), a.goal),
      rightX + rightW - 120, ry + 15, "numSm", done and C.greenHi or C.cyan, { align = "right", w = 92, bold = true })
  end

  UI.footer({ { "ESC", "BACK TO MENU" } },
    { "BACK", onBack },
    onOpenPowers and { "OPEN POWER LAB", onOpenPowers } or nil)
end

return PUI
