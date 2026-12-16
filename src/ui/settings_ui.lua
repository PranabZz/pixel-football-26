-- settings_ui.lua — Audio, Commentary & Graphics Settings Screen (1280x720 HD UI).
local T    = require("src.ui.theme")
local Typo = require("src.ui.typography")
local Anim = require("src.ui.anim")
local Icons = require("src.ui.icons")
local UI   = require("src.ui.components")
local Env  = require("src.data.environment")

local SUI = {}
local C = T.col
local lg = love and love.graphics

local function pctStr(v) return ("%d%%"):format(math.floor((v or 0) * 100 + 0.5)) end

function SUI.draw(sel, Audio, Commentary, onBack, onSelectRow)
  Anim.enterScreen("settings")
  UI.background("settings", T.mode.set, { atmosphere = 0.75 })
  local top = UI.header("SYSTEM PREFERENCES  ·  AUDIO & VISUALS", "SETTINGS", {
    icon = "settings", accent = T.mode.set, rightPill = Audio.muted and "AUDIO MUTED" or "AUDIO ACTIVE",
  })

  local pad = T.padX
  local bottom = UI.contentBottom()
  local bodyH = bottom - top
  local opts = Audio.settings()

  local leftW = 640
  local rx = pad + leftW + 24
  local rw = UI.W - pad - rx

  -- Left Panel: Audio Mixer (rows 1..7)
  UI.panel(pad, top, leftW, bodyH, {
    fill = C.card, border = C.lineHi, title = "AUDIO MIXER", icon = "audio", accent = C.cyan, radius = 16,
  })
  local audioRows = {
    { "MASTER VOLUME",     opts.master,     "master" },
    { "MENU & MATCH MUSIC",opts.music,      "music" },
    { "STADIUM CROWD",     opts.crowd,      "crowd" },
    { "BALL IMPACTS",      opts.ball,       "ball" },
    { "REFEREE WHISTLE",   opts.referee,    "referee" },
    { "PLAYER SFX",        opts.players,    "players" },
    { "COMMENTARY LEVEL",  opts.commentary, "commentary" },
  }
  local sy = top + 54
  for i, r in ipairs(audioRows) do
    local y = sy + (i - 1) * 56
    local act = (sel == i)
    UI.stepper("set_a_" .. i, pad + 18, y, leftW - 36, 46, r[1], pctStr(r[2]), act,
      function() if onSelectRow then onSelectRow(i) end; Audio.adjust(r[3], -0.1) end,
      function() if onSelectRow then onSelectRow(i) end; Audio.adjust(r[3], 0.1) end,
      function() if onSelectRow then onSelectRow(i) end end,
      { labelW = 240, accent = C.cyan })
    UI.xpBar("set_bar_" .. r[3], pad + 266, y + 36, 180, 5, r[2] or 0, { color = act and C.goldHi or C.cyan })
  end

  -- Right Panel: Commentary & Graphics (rows 8..10) + Quick Mute & Controls Reference
  UI.panel(rx, top, rw, 276, {
    fill = C.card, border = C.lineHi, title = "BROADCAST & GRAPHICS", icon = "graphics", accent = C.gold, radius = 16,
  })

  local voiceLbl = (opts.commentaryVoice or "classic"):upper() .. " / " .. (opts.commentaryLang or "en"):upper()
  UI.stepper("set_voice", rx + 18, top + 56, rw - 36, 46, "COMMENTATOR", voiceLbl, sel == 8,
    function()
      if onSelectRow then onSelectRow(8) end
      local vk = Commentary.VOICE_KEYS; local cur = 1
      for i, v in ipairs(vk) do if v == Audio.commentaryVoice then cur = i end end
      Audio.set("commentaryVoice", vk[((cur - 2) % #vk) + 1])
    end,
    function()
      if onSelectRow then onSelectRow(8) end
      local vk = Commentary.VOICE_KEYS; local cur = 1
      for i, v in ipairs(vk) do if v == Audio.commentaryVoice then cur = i end end
      Audio.set("commentaryVoice", vk[(cur % #vk) + 1])
    end,
    function() if onSelectRow then onSelectRow(8) end end,
    { icon = "audio", labelW = 190, accent = C.gold })

  UI.stepper("set_comm", rx + 18, top + 112, rw - 36, 46, "COMMENTARY", opts.commentaryEnabled and "ON" or "OFF", sel == 9,
    function() if onSelectRow then onSelectRow(9) end; Audio.set("commentaryEnabled", not Audio.commentaryEnabled) end,
    function() if onSelectRow then onSelectRow(9) end; Audio.set("commentaryEnabled", not Audio.commentaryEnabled) end,
    function() if onSelectRow then onSelectRow(9) end end,
    { icon = "audio", labelW = 190, accent = C.gold })

  UI.stepper("set_crowd", rx + 18, top + 168, rw - 36, 46, "CROWD DETAIL", (Env.crowdDetail or "high"):upper(), sel == 10,
    function()
      if onSelectRow then onSelectRow(10) end
      local qk, cur = Env.CROWD_DETAILS, 1
      for i, v in ipairs(qk) do if v == Env.crowdDetail then cur = i end end
      Env.setCrowdDetail(qk[((cur - 2) % #qk) + 1])
    end,
    function()
      if onSelectRow then onSelectRow(10) end
      local qk, cur = Env.CROWD_DETAILS, 1
      for i, v in ipairs(qk) do if v == Env.crowdDetail then cur = i end end
      Env.setCrowdDetail(qk[(cur % #qk) + 1])
    end,
    function() if onSelectRow then onSelectRow(10) end end,
    { icon = "graphics", labelW = 190, accent = C.gold })

  UI.button("set_mute_btn", rx + 18, top + 224, (rw - 48) / 2, 38, opts.muted and "UNMUTE ALL" or "MUTE ALL",
    function() Audio.set("muted", not Audio.muted) end, { style = opts.muted and "danger" or "back", icon = "audio" })
  UI.button("set_lang_btn", rx + 30 + (rw - 48) / 2, top + 224, (rw - 48) / 2, 38, "LANG: " .. (opts.commentaryLang or "en"):upper(),
    function()
      local lk = Commentary.LANG_KEYS; local cur = 1
      for i, v in ipairs(lk) do if v == Audio.commentaryLang then cur = i end end
      Audio.set("commentaryLang", lk[(cur % #lk) + 1])
    end, { style = "secondary" })

  -- Bottom-right: Quick Controls Card
  local cy = top + 292
  UI.panel(rx, cy, rw, bottom - cy, {
    fill = C.card, border = C.lineHi, title = "MATCH CONTROLS", icon = "controls", accent = C.greenHi, radius = 16,
  })
  local lines = {
    "ARROWS: Move   ·   SHIFT: Sprint   ·   Q / C: Switch Player",
    "S: Pass / Press   ·   X: Through Ball / GK Rush   ·   D: Lob / Slide",
    "A: Shoot / Tackle   ·   E: Curl Shot   ·   F / SPACE: Power-Up",
    "DOUBLE-TAP SHIFT + DIR: Skill Move   ·   P / ESC: Pause Match",
  }
  for i, l in ipairs(lines) do
    Typo.draw(l, rx + 20, cy + 52 + (i - 1) * 28, "bodySm", C.text2, { fit = true, w = rw - 40 })
  end

  UI.footer(
    { { "UP/DN", "ROW" }, { "L/R", "ADJUST" }, { "L", "LANGUAGE" }, { "M", "MUTE" }, { "ESC", "BACK" } },
    { "BACK", onBack }
  )
end

return SUI
