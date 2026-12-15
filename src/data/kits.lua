-- Perceptual kit contrast and deterministic match kit selection (headless-safe).
local K = {}
local function rgb(hex)
  hex = (hex or "#000000"):gsub("#", "")
  return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
end
local function lab(hex)
  local c = rgb(hex)
  for i = 1, 3 do c[i] = c[i] <= 0.04045 and c[i] / 12.92 or ((c[i] + 0.055) / 1.055) ^ 2.4 end
  local x = (c[1] * 0.4124 + c[2] * 0.3576 + c[3] * 0.1805) / 0.95047
  local y = (c[1] * 0.2126 + c[2] * 0.7152 + c[3] * 0.0722)
  local z = (c[1] * 0.0193 + c[2] * 0.1192 + c[3] * 0.9505) / 1.08883
  local function f(t) return t > 0.008856 and t ^ (1 / 3) or (7.787 * t + 16 / 116) end
  local fx, fy, fz = f(x), f(y), f(z)
  return { 116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz) }
end
local function delta(a, b)
  local x, y = lab(a), lab(b)
  local dl, da, db = x[1] - y[1], x[2] - y[2], x[3] - y[3]
  return math.sqrt(dl * dl + da * da + db * db)
end
local function luminance(hex)
  local c = rgb(hex)
  for i = 1, 3 do c[i] = c[i] <= 0.04045 and c[i] / 12.92 or ((c[i] + 0.055) / 1.055) ^ 2.4 end
  return 0.2126 * c[1] + 0.7152 * c[2] + 0.0722 * c[3]
end
local function styleBonus(a, b)
  if a.jerseyStyle == b.jerseyStyle then return 0 end
  return math.min(5, delta(a.jersey2 or a.jersey, b.jersey2 or b.jersey) * 0.07)
end

-- Scores the full shirt/shorts/socks palette, not just the base shirt colour.
function K.compare(a, b)
  if not a or not b then return 0, true end
  local shirt = delta(a.jersey, b.jersey) * 0.67 + delta(a.jersey2 or a.jersey, b.jersey2 or b.jersey) * 0.33
  local score = delta(a.jersey, b.jersey) * 0.49
    + delta(a.jersey2 or a.jersey, b.jersey2 or b.jersey) * 0.16
    + delta(a.shorts or a.jersey, b.shorts or b.jersey) * 0.20
    + delta(a.socks or a.jersey, b.socks or b.jersey) * 0.15
    + styleBonus(a, b)
  local lowShirtContrast = shirt < 26 and math.abs(luminance(a.jersey) - luminance(b.jersey)) < 0.20
  local sameBase = delta(a.jersey, b.jersey) < 16      -- same main shirt colour: a pattern doesn't save it
  return score, score < 29 or lowShirtContrast or sameBase
end

K.keeperOptions = {
  { jersey = "#a8ff24", jersey2 = "#111827", shorts = "#111827", socks = "#a8ff24", jerseyStyle = "plain", label = "LIME" },
  { jersey = "#ff62b4", jersey2 = "#ffffff", shorts = "#171923", socks = "#ff62b4", jerseyStyle = "stripe", label = "PINK" },
  { jersey = "#08d5ef", jersey2 = "#102a43", shorts = "#102a43", socks = "#08d5ef", jerseyStyle = "plain", label = "CYAN" },
  { jersey = "#ff8a18", jersey2 = "#21150b", shorts = "#21150b", socks = "#ff8a18", jerseyStyle = "stripe", label = "ORANGE" },
  { jersey = "#fbfbfb", jersey2 = "#35445b", shorts = "#35445b", socks = "#fbfbfb", jerseyStyle = "plain", label = "WHITE" },
  { jersey = "#782bda", jersey2 = "#f5c518", shorts = "#171923", socks = "#782bda", jerseyStyle = "hoops", label = "VIOLET" },
  { jersey = "#f5d400", jersey2 = "#152238", shorts = "#152238", socks = "#f5d400", jerseyStyle = "plain", label = "YELLOW" },
  { jersey = "#111827", jersey2 = "#f5f5f5", shorts = "#f5f5f5", socks = "#111827", jerseyStyle = "stripe", label = "DARK" },
}
K.refereeOptions = {
  { jersey = "#ed3cff", jersey2 = "#ffffff", shorts = "#23142f", socks = "#ed3cff", jerseyStyle = "plain", label = "MAGENTA" },
  { jersey = "#d8ff00", jersey2 = "#111827", shorts = "#111827", socks = "#d8ff00", jerseyStyle = "plain", label = "LIME" },
  { jersey = "#0d1928", jersey2 = "#ffdf00", shorts = "#0d1928", socks = "#ffdf00", jerseyStyle = "stripe", label = "DARK/GOLD" },
  { jersey = "#08d5ef", jersey2 = "#ffffff", shorts = "#102a43", socks = "#08d5ef", jerseyStyle = "stripe", label = "CYAN" },
  { jersey = "#f13826", jersey2 = "#ffffff", shorts = "#21150b", socks = "#f13826", jerseyStyle = "stripe", label = "RED" },
  { jersey = "#79e6a2", jersey2 = "#164f63", shorts = "#164f63", socks = "#79e6a2", jerseyStyle = "hoops", label = "MINT" },
  { jersey = "#f3a7ff", jersey2 = "#30134b", shorts = "#30134b", socks = "#f3a7ff", jerseyStyle = "plain", label = "LILAC" },
  { jersey = "#f5f5f5", jersey2 = "#d3008d", shorts = "#d3008d", socks = "#f5f5f5", jerseyStyle = "stripe", label = "WHITE/PINK" },
}

-- Third kit: original, generated per nation (never typed in). Base colour = the palette entry that
-- stands furthest from both the home and away shirts; the home shirt colour comes back as the accent.
local THIRD_BASE = { "#0f172a", "#f8fafc", "#14532d", "#7c2d12", "#1e3a8a", "#facc15",
  "#9d174d", "#0e7490", "#4c1d95", "#374151", "#ea580c", "#65a30d" }
local THIRD_STYLE = { "sash", "halves", "fade", "hoops", "stripe", "sleeves" }
local thirdCache = {}
function K.third(team)
  local key = team.id or team.name
  if thirdCache[key] then return thirdCache[key] end
  local h, a = team.home or {}, team.away or team.home or {}
  -- first colour (in a per-nation rotation) that is clearly apart from both kits; else the furthest one
  local n, best, bestD = #THIRD_BASE, nil, -1
  for i = 0, n - 1 do
    local c = THIRD_BASE[((team.id or 0) * 5 + i) % n + 1]
    local d = math.min(delta(c, h.jersey or "#ffffff"), delta(c, a.jersey or "#000000"))
    if d > 45 then best, bestD = c, d; break end
    if d > bestD then best, bestD = c, d end
  end
  local accent = h.jersey
  if delta(accent or best, best) < 30 then accent = h.jersey2 or "#f5f5f5" end
  if delta(accent, best) < 30 then accent = luminance(best) > 0.4 and "#111827" or "#f5f5f5" end
  local kit = { jersey = best, jersey2 = accent, shorts = luminance(best) > 0.5 and best or "#111827",
    socks = accent, jerseyStyle = THIRD_STYLE[(team.id or 0) % #THIRD_STYLE + 1], label = "THIRD" }
  thirdCache[key] = kit
  return kit
end
K.OUTFIELD_LABELS = { "HOME", "AWAY", "THIRD" }

local function outfield(team, index)
  if index == 3 then return K.third(team) end
  return index == 1 and team.home or team.away
end
local function bestKeeper(team, fieldA, fieldB, otherGK, preferred)
  local best, bestScore
  for i, option in ipairs(K.keeperOptions) do
    local s1 = K.compare(option, fieldA)
    local s2 = K.compare(option, fieldB)
    local s3 = otherGK and K.compare(option, otherGK) or 100
    local score = math.min(s1, s2, s3) + (i == preferred and 1.5 or 0)
    if not bestScore or score > bestScore then best, bestScore = i, score end
  end
  return best, bestScore
end

local function autoOutfield(a, b)
  local _, clash = K.compare(a.home, b.away)
  if not clash then return 1, 2, false end
  local options = { {1, 1}, {1, 2}, {2, 2}, {2, 1}, {1, 3}, {3, 2} }
  local bestA, bestB, bestScore
  for _, pair in ipairs(options) do
    local score, bad = K.compare(outfield(a, pair[1]), outfield(b, pair[2]))
    local preference = (pair[1] == 1 and pair[2] == 2) and 1000 or (pair[1] == 1 and 200 or 0)
    if pair[1] == 3 or pair[2] == 3 then preference = preference - 150 end  -- third kit only when needed
    if not bad then
      local rank = preference + score
      if not bestScore or rank > bestScore then bestA, bestB, bestScore = pair[1], pair[2], rank end
    end
  end
  if bestA then return bestA, bestB, true end
  -- If a club's two palettes are unusually close, prefer the pair with the largest real contrast.
  local score = -1
  for _, pair in ipairs(options) do
    local s = K.compare(outfield(a, pair[1]), outfield(b, pair[2]))
    if s > score then bestA, bestB, score = pair[1], pair[2], s end
  end
  return bestA, bestB, true
end

function K.select(a, b, choice)
  choice = choice or {}
  local homeIdx, awayIdx, adjusted = autoOutfield(a, b)
  if choice.home then homeIdx = math.max(1, math.min(3, choice.home)) end
  if choice.away then awayIdx = math.max(1, math.min(3, choice.away)) end
  local home, away = outfield(a, homeIdx), outfield(b, awayIdx)
  local outfieldScore, outfieldClash = K.compare(home, away)
  local autoGKHome = bestKeeper(a, home, away, nil, a.homeGKIndex or 1)
  local autoGKAway = bestKeeper(b, home, away, K.keeperOptions[autoGKHome], b.awayGKIndex or 2)
  local gkHomeIdx = choice.gkHome or autoGKHome
  local gkAwayIdx = choice.gkAway or autoGKAway
  local gkHome, gkAway = K.keeperOptions[gkHomeIdx], K.keeperOptions[gkAwayIdx]
  local refIdx, refBest, safeRef = 1, -1, false
  for i, option in ipairs(K.refereeOptions) do
    local s1, c1 = K.compare(option, home)
    local s2, c2 = K.compare(option, away)
    local s3, c3 = K.compare(option, gkHome)
    local s4, c4 = K.compare(option, gkAway)
    local safe = not (c1 or c2 or c3 or c4)
    local minimum = math.min(s1, s2, s3, s4)
    if (safe and not safeRef) or (safe == safeRef and minimum > refBest) then
      refIdx, refBest, safeRef = i, minimum, safe
    end
  end
  return {
    homeIndex = homeIdx, awayIndex = awayIdx, home = home, away = away,
    gkHomeIndex = gkHomeIdx, gkAwayIndex = gkAwayIdx, gkHome = gkHome, gkAway = gkAway,
    refereeIndex = refIdx, referee = K.refereeOptions[refIdx],
    adjusted = adjusted, score = outfieldScore, clash = outfieldClash,
  }
end

-- Human-readable list of clashes in a selection (empty = all good).
function K.conflicts(sel)
  local out = {}
  if not sel then return { "NO KITS" } end
  local function chk(a, b, msg) local _, bad = K.compare(a, b); if bad then out[#out + 1] = msg end end
  chk(sel.home, sel.away, "OUTFIELD KITS TOO SIMILAR")
  chk(sel.gkHome, sel.home, "YOUR KEEPER MATCHES YOUR OUTFIELD")
  chk(sel.gkHome, sel.away, "YOUR KEEPER MATCHES THE OPPONENT")
  chk(sel.gkAway, sel.away, "THEIR KEEPER MATCHES THEIR OUTFIELD")
  chk(sel.gkAway, sel.home, "THEIR KEEPER MATCHES YOUR OUTFIELD")
  chk(sel.gkHome, sel.gkAway, "KEEPERS TOO SIMILAR")
  return out
end

function K.valid(selection)
  if not selection then return false end
  local _, fieldClash = K.compare(selection.home, selection.away)
  local _, homeGKHomeClash = K.compare(selection.gkHome, selection.home)
  local _, homeGKAwayClash = K.compare(selection.gkHome, selection.away)
  local _, awayGKHomeClash = K.compare(selection.gkAway, selection.home)
  local _, awayGKAwayClash = K.compare(selection.gkAway, selection.away)
  local _, keepersClash = K.compare(selection.gkHome, selection.gkAway)
  local _, refHomeClash = K.compare(selection.referee, selection.home)
  local _, refAwayClash = K.compare(selection.referee, selection.away)
  local _, refHomeGKClash = K.compare(selection.referee, selection.gkHome)
  local _, refAwayGKClash = K.compare(selection.referee, selection.gkAway)
  return not (fieldClash or homeGKHomeClash or homeGKAwayClash or awayGKHomeClash or awayGKAwayClash
    or keepersClash or refHomeClash or refAwayClash or refHomeGKClash or refAwayGKClash)
end

return K
