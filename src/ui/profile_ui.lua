-- profile_ui.lua — Player Profile Screen (1280x720 HD UI): player identity, aggregate career
-- statistics, training accuracy, achievements count, and active saved competitions.
-- Reads real persisted data from PowerProfile, Training Progress, WorldCup, League, and Career.
local T        = require("src.ui.theme")
local Typo     = require("src.ui.typography")
local Anim     = require("src.ui.anim")
local Icons    = require("src.ui.icons")
local UI       = require("src.ui.components")
local Prog     = require("src.gameplay.abilities.powers.progression")
local Profile  = require("src.data.power_profile")
local Catalog  = require("src.gameplay.abilities.powers.catalog")
local Training = require("src.gameplay.training.training")
local TrProg   = require("src.gameplay.training.progress")

local PF = {}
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

function PF.key(k)
  if k == "escape" or k == "backspace" then return "back" end
  return nil
end

-- saves = { wcSave, wcLine, lgSave, lgLine, ccSave, ccLine, onOpenWC, onOpenLG, onOpenCC }
function PF.draw(saves, onBack, onOpenProgression)
  Anim.enterScreen("profile")
  saves = saves or {}
  local prof = Profile.get()
  local acc = prof.account or { level = 1, xp = 0 }
  local need = Prog.accountXpToNext(acc.level) or 0
  local st = prof.stats or {}
  local tr = Training.loadProgress()
  local ts = tr.stats or {}
  local medals = TrProg.medalCount(tr)

  local unlockedPowers = 0
  for _, rec in pairs(prof.powers or {}) do if rec.unlocked then unlockedPowers = unlockedPowers + 1 end end

  UI.background("profile", T.mode.profile, { dark = 0.84, atmosphere = 0.9 })
  local top = UI.header("PLAYER IDENTITY  ·  CAREER RECORD", "PROFILE", {
    icon = "profile",
    accent = T.mode.profile,
    rightPill = rankTitle(acc.level),
  })

  local pad = T.padX
  local bottom = UI.contentBottom()
  local bodyH = bottom - top

  -- Left Column: Identity Card + Active Loadout
  local leftW = 390
  UI.panel(pad, top, leftW, bodyH, {
    fill = C.card, border = T.mode.profile, accent = T.mode.profile, radius = 16,
  })

  Icons.badge("profile", pad + math.floor((leftW - 84) / 2), top + 28, 84, T.mode.profile, { radius = 20, iconSize = 64 })
  Typo.draw("MANAGER / PLAYER", pad, top + 126, "h2", C.text, { align = "center", w = leftW, bold = true })
  Typo.draw(rankTitle(acc.level), pad, top + 152, "label", C.goldHi, { align = "center", w = leftW, bold = true })

  -- Level + XP bar
  local pct = need > 0 and (acc.xp / need) or 1
  Typo.draw("LEVEL " .. acc.level, pad + 24, top + 190, "h3", C.text, { bold = true })
  Typo.draw(need > 0 and ("%d / %d XP"):format(acc.xp, need) or "MAX", pad + 24, top + 193, "numSm", C.cyan, { align = "right", w = leftW - 48 })
  UI.xpBar("pf_xp", pad + 24, top + 218, leftW - 48, 12, pct, { color = T.mode.progression })

  -- Summary highlight tiles
  local hi = {
    { "POWERS", ("%d/%d"):format(unlockedPowers, #Catalog.POWERS), "powerlab", T.mode.powers },
    { "MEDALS", tostring(medals), "achievements", C.gold },
  }
  local hw = math.floor((leftW - 56) / 2)
  for i, h in ipairs(hi) do
    local hx = pad + 24 + (i - 1) * (hw + 8)
    local hy = top + 252
    if lg then
      UI.set(C.base, 0.72); lg.rectangle("fill", hx, hy, hw, 84, 12, 12)
      UI.set(C.line, 0.7); lg.rectangle("line", hx + 0.5, hy + 0.5, hw - 1, 83, 12, 12)
    end
    Icons.draw(h[3], hx + math.floor((hw - 24) / 2), hy + 12, 24, { tint = h[4] })
    Typo.draw(h[2], hx, hy + 40, "numMd", C.text, { align = "center", w = hw, bold = true })
    Typo.draw(h[1], hx, hy + 64, "micro", C.text2, { align = "center", w = hw })
  end

  -- Specialist powers (the last team played; defaults when none yet)
  Typo.draw("SPECIALIST POWERS", pad + 24, top + 360, "micro", C.text2, { bold = true })
  local lastTeam
  for _, t in ipairs(require("src.data.nations").all()) do if t.id == prof.lastTeam then lastTeam = t end end
  local spec = Prog.specialists(prof, lastTeam)
  for s = 1, #Catalog.SPECIALISTS do
    local role = Catalog.SPECIALISTS[s]
    local pdef = Catalog.BY_ID[spec[role.role].power]
    local sy = top + 382 + (s - 1) * 44
    if sy + 36 > top + bodyH - 12 then break end
    if lg then
      UI.set(C.base, 0.65); lg.rectangle("fill", pad + 24, sy, leftW - 48, 36, 8, 8)
    end
    if pdef then
      Icons.draw(pdef.category, pad + 34, sy + 8, 20, { tint = T.category[pdef.category] })
      Typo.draw(role.label .. "  " .. pdef.name, pad + 64, sy + 10, "label", C.text, { bold = true })
      Typo.draw("LV " .. prof.powers[pdef.id].level, pad + 24, sy + 10, "label", C.goldHi, { align = "right", w = leftW - 60, bold = true })
    else
      Typo.draw("EMPTY SLOT", pad + 34, sy + 11, "micro", C.muted)
    end
  end

  -- Right Side: Top = Career Statistics Grid, Bottom = Active Campaigns
  local rx = pad + leftW + 24
  local rw = UI.W - pad - rx
  local statsH = 290

  UI.panel(rx, top, rw, statsH, {
    fill = C.card, border = C.lineHi, title = "MATCH & TRAINING STATISTICS", icon = "statistics", accent = C.cyan, radius = 16,
  })

  local passPct = (ts.passAtt or 0) > 0 and math.floor(100 * (ts.passComp or 0) / ts.passAtt + 0.5) or 0
  local shotPct = (ts.shots or 0) > 0 and math.floor(100 * (ts.onTarget or 0) / ts.shots + 0.5) or 0
  local kpis = {
    { "MATCHES PLAYED", tostring(st.matches or 0),       C.text },
    { "VICTORIES",      tostring(st.wins or 0),          C.greenHi },
    { "GOALS SCORED",   tostring((st.goals or 0) + (ts.goals or 0)), C.goldHi },
    { "CLEAN SHEETS",   tostring(st.cleanSheets or 0),   C.cyan },
    { "PASS ACCURACY",  passPct .. "%",                  T.mode.tr },
    { "SHOT ACCURACY",  shotPct .. "%",                  T.mode.powers },
    { "SKILL MOVES",    tostring(st.skillMoves or 0),    T.mode.pvp },
    { "COMEBACK WINS",  tostring(st.comebacks or 0),     C.amber },
  }

  local kw = math.floor((rw - 48 - 3 * 12) / 4)
  local kh = 98
  for i, k in ipairs(kpis) do
    local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
    local kx = rx + 24 + col * (kw + 12)
    local ky = top + 56 + row * (kh + 14)
    if lg then
      UI.set(C.base, 0.72); lg.rectangle("fill", kx, ky, kw, kh, 12, 12)
      UI.set(C.line, 0.7); lg.rectangle("line", kx + 0.5, ky + 0.5, kw - 1, kh - 1, 12, 12)
    end
    Typo.draw(k[2], kx, ky + 22, "numLg", k[3], { align = "center", w = kw, bold = true })
    Typo.draw(k[1], kx + 6, ky + 64, "micro", C.text2, { align = "center", w = kw - 12, fit = true })
  end

  -- Bottom-right: Active Saved Competitions
  local camY = top + statsH + 20
  local camH = bottom - camY
  UI.panel(rx, camY, rw, camH, {
    fill = C.card, border = C.lineHi, title = "ACTIVE COMPETITIONS & SAVES", icon = "fixtures", accent = C.gold, radius = 16,
  })

  local camps = {
    { id = "wc", name = "WORLD CUP",    active = saves.wcSave, line = saves.wcLine or "No active tournament", icon = "worldcup", acc = T.mode.wc, fn = saves.onOpenWC },
    { id = "lg", name = "WORLD LEAGUE", active = saves.lgSave, line = saves.lgLine or "No active season",     icon = "league",   acc = T.mode.lg, fn = saves.onOpenLG },
    { id = "cc", name = "CLUB CAREER",  active = saves.ccSave, line = saves.ccLine or "No active club",       icon = "career",   acc = T.mode.cc, fn = saves.onOpenCC },
  }
  local cw = math.floor((rw - 48 - 24) / 3)
  local ch = camH - 68
  for i, c in ipairs(camps) do
    local cx = rx + 24 + (i - 1) * (cw + 12)
    local cy = camY + 52
    if lg then
      UI.set(C.base, 0.72); lg.rectangle("fill", cx, cy, cw, ch, 12, 12)
      UI.set(c.active and c.acc or C.line, 0.75); lg.rectangle("line", cx + 0.5, cy + 0.5, cw - 1, ch - 1, 12, 12)
    end
    Icons.draw(c.icon, cx + 14, cy + 14, 24, { tint = c.acc })
    Typo.draw(c.name, cx + 46, cy + 16, "label", C.text, { bold = true })
    Typo.wrap(c.line, cx + 14, cy + 48, cw - 28, "bodySm", c.active and C.greenHi or C.muted, { maxLines = 2 })
    if c.fn then
      UI.button("pf_go_" .. c.id, cx + 14, cy + ch - 42, cw - 28, 30, c.active and "CONTINUE" or "START", c.fn, {
        style = c.active and "primary" or "default",
      })
    end
  end

  UI.footer({ { "ESC", "BACK TO MENU" } },
    { "BACK", onBack },
    onOpenProgression and { "PROGRESSION", onOpenProgression } or nil)
end

return PF
