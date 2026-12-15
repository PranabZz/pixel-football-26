-- theme.lua — Design tokens for every menu screen (426x240 UI canvas). See docs/UI_DESIGN.md.
-- Gold means focus/selection, green means the primary action, red means back/destructive. Nothing else.
local function hex(h, a)
  h = h:gsub("#", "")
  return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, a or 1 }
end

local T = {}

T.col = {
  base     = hex("#0A0E15"),
  surface  = hex("#121925"),
  raised   = hex("#1A2331"),
  hover    = hex("#223047"),
  line     = hex("#273246"),
  lineHi   = hex("#3A4A64"),
  text     = hex("#EEF2F7"),
  text2    = hex("#97A4B8"),
  muted    = hex("#5C687C"),
  gold     = hex("#F2C230"),
  goldDim  = hex("#8A6E1C"),
  green    = hex("#2FA866"),
  greenHi  = hex("#45C67E"),
  red      = hex("#C9454B"),
  redHi    = hex("#E05A60"),
  scrim    = hex("#05080D", 0.78),
}

-- Accent per game mode (used only for small identity marks: card spine, icon tint).
T.mode = {
  ko = hex("#45C67E"), wc = hex("#F2C230"), lg = hex("#4FA3F0"), tr = hex("#3FD0C0"),
}

T.space = { xs = 2, s = 4, m = 8, l = 12, xl = 16 }
T.margin = 12
T.UW, T.UH = 426, 240
T.headerH = 34
T.footerH = 20

-- Rating colour scale shared by every screen (red < 60 < amber < 70 < lime < 80 < green < 88 < cyan).
function T.rating(v)
  v = v or 0
  if v >= 88 then return hex("#5FE3F2")
  elseif v >= 80 then return hex("#52D273")
  elseif v >= 70 then return hex("#C8DA4F")
  elseif v >= 60 then return hex("#F0A33A") end
  return hex("#E05A60")
end

T.hex = hex
return T
