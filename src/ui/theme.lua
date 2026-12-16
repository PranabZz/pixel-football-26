-- theme.lua — Official PIXEL FOOTBALL 26 Design System Tokens (BOLD. PIXELATED. ARCADE.)
-- Source of truth for all colours, spacing, radii/chamfers, and dimensions.
-- Never invent per-screen accent colours; reference T.pal / T.col / T.space.
local function hex(h, a)
  h = h:gsub("#", "")
  return {
    tonumber(h:sub(1, 2), 16) / 255,
    tonumber(h:sub(3, 4), 16) / 255,
    tonumber(h:sub(5, 6), 16) / 255,
    a or 1,
  }
end

local T = {}

-- Palette. Calm base, ONE accent (lime) reserved for focus + the primary action; everything else is
-- neutral navy. Mode colours appear only as small markers (strips, chips), never as big fills.
T.pal = {
  arcadeNavy   = hex("#0B1122"), -- screen background
  deepNavy     = hex("#060A16"), -- sunken wells, footer, tracks
  panelNavy    = hex("#131C33"), -- cards / panels
  electricBlue = hex("#3D7BFF"), -- info / secondary accent (text, thin markers)
  brightBlue   = hex("#6A9BFF"),
  arcadeLime   = hex("#C6F432"), -- THE accent: focus, selection, primary button
  darkLime     = hex("#8FB51E"),
  arcadeOrange = hex("#FF7A45"), -- warnings, Club Career marker
  cream        = hex("#E6EAF4"), -- soft light text
  white        = hex("#FFFFFF"),
  charcoal     = hex("#0B1122"), -- ink on lime / light fills
  mutedBlue    = hex("#8995B8"), -- secondary text
  borderBlue   = hex("#24324F"), -- hairlines, idle borders
  success      = hex("#4ADE80"),
  danger       = hex("#FF4D5E"),
  gold         = hex("#FFC94A"), -- trophies, top ratings
}

local P = T.pal

-- Semantic aliases (used across all UI components & legacy screens)
T.col = {
  base         = P.deepNavy,
  bg           = P.arcadeNavy,
  surface      = P.panelNavy,
  surfaceGlass = hex("#071020", 0.90),
  raised       = hex("#1A2542"),
  card         = P.panelNavy,
  cardHover    = hex("#1C2947"),
  hover        = P.brightBlue,
  lightPanel   = P.cream,
  -- Borders
  line         = P.borderBlue,
  lineHi       = P.electricBlue,
  lineGlow     = P.arcadeLime,
  -- Typography
  text         = P.white,
  text2        = P.mutedBlue,
  muted        = hex("#56628A"),
  ink          = P.charcoal,
  -- Semantic actions
  lime         = P.arcadeLime,
  limeDark     = P.darkLime,
  gold         = P.gold,
  goldHi       = P.arcadeLime,
  goldDim      = hex("#8A721E"),
  green        = P.arcadeLime,   -- Primary CTA = Arcade Lime
  greenHi      = P.success,
  greenDim     = P.darkLime,
  cyan         = P.electricBlue, -- Navigation & active info = Electric Blue
  cyanDim      = P.brightBlue,
  red          = P.danger,       -- Genuine danger / destructive / red cards
  redHi        = P.danger,
  orange       = P.arcadeOrange, -- Secondary action / emphasis
  amber        = P.arcadeOrange,
  purple       = P.electricBlue,
  -- Overlays
  scrim        = hex("#071020", 0.80),
  scrimLight   = hex("#071020", 0.58),
  scrimDeep    = hex("#071020", 0.86),
}

-- Mode identity accents (strictly from the official palette — never competing rainbow colours)
T.mode = {
  ko          = P.arcadeLime,
  wc          = P.gold,
  lg          = P.electricBlue,
  cc          = P.arcadeOrange,
  pvp         = hex("#38D9F5"),
  powers      = P.electricBlue,
  progression = P.arcadeLime,
  profile     = P.arcadeOrange,
  tr          = P.cream,
  set         = P.arcadeLime,
  dev         = P.cream,
}

-- Power category markers (Section 18: Blue / Orange / Lime / Gold)
T.category = {
  attack   = P.arcadeOrange,
  movement = P.arcadeLime,
  defence  = P.electricBlue,
  special  = P.gold,
}

-- Official spacing scale (Section 4) + legacy aliases
T.space = {
  XS = 4, S = 8, M = 12, L = 16, XL = 24, XXL = 32, XXXL = 48, XXXXL = 64,
  xs = 2, s = 4, m = 8, l = 12, xl = 16,
  s4 = 4, s8 = 8, s12 = 12, s16 = 16, s20 = 20, s24 = 24, s32 = 32, s40 = 40, s48 = 48,
}
T.chamfer = { sm = 6, md = 10, lg = 14 }
T.radius  = { sm = 4, md = 6, lg = 8, xl = 10, pill = 999 }

-- Responsive HD viewport (1280x720 base; outer margin 32-48px desktop, 16-20px mobile)
T.W, T.H = 1280, 720
T.padX, T.padY = 40, 28
T.hdHeaderH = 88
T.hdFooterH = 62

-- Legacy 426x240 tokens
T.margin = 12
T.UW, T.UH = 426, 240
T.headerH = 34
T.footerH = 20

function T.rating(v)
  v = v or 0
  if v >= 88 then return P.arcadeLime
  elseif v >= 80 then return P.success
  elseif v >= 70 then return P.gold
  elseif v >= 60 then return P.arcadeOrange end
  return P.danger
end

function T.alpha(c, a)
  return { c[1], c[2], c[3], (c[4] or 1) * a }
end

function T.mix(a, b, t)
  t = math.max(0, math.min(1, t or 0))
  return {
    a[1] + (b[1] - a[1]) * t,
    a[2] + (b[2] - a[2]) * t,
    a[3] + (b[3] - a[3]) * t,
    (a[4] or 1) + ((b[4] or 1) - (a[4] or 1)) * t,
  }
end

T.hex = hex
return T
