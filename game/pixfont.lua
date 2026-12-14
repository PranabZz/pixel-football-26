-- Pure-Lua 16-bit pixel bitmap font (5x7) & retro SNES/arcade UI primitives.
-- Designed to draw onto a low-res pixel canvas (426x240) scaled by integers with nearest filtering.
local Pix = {}

local GLYPHS = {
  A={"01110","10001","10001","11111","10001","10001","10001"},
  B={"11110","10001","10001","11110","10001","10001","11110"},
  C={"01111","10000","10000","10000","10000","10000","01111"},
  D={"11110","10001","10001","10001","10001","10001","11110"},
  E={"11111","10000","10000","11110","10000","10000","11111"},
  F={"11111","10000","10000","11110","10000","10000","10000"},
  G={"01111","10000","10000","10111","10001","10001","01111"},
  H={"10001","10001","10001","11111","10001","10001","10001"},
  I={"11111","00100","00100","00100","00100","00100","11111"},
  J={"00111","00010","00010","00010","10010","10010","01100"},
  K={"10001","10010","10100","11000","10100","10010","10001"},
  L={"10000","10000","10000","10000","10000","10000","11111"},
  M={"10001","11011","10101","10101","10001","10001","10001"},
  N={"10001","11001","10101","10011","10001","10001","10001"},
  O={"01110","10001","10001","10001","10001","10001","01110"},
  P={"11110","10001","10001","11110","10000","10000","10000"},
  Q={"01110","10001","10001","10001","10101","10010","01101"},
  R={"11110","10001","10001","11110","10100","10010","10001"},
  S={"01111","10000","10000","01110","00001","00001","11110"},
  T={"11111","00100","00100","00100","00100","00100","00100"},
  U={"10001","10001","10001","10001","10001","10001","01110"},
  V={"10001","10001","10001","10001","10001","01010","00100"},
  W={"10001","10001","10001","10101","10101","11011","10001"},
  X={"10001","10001","01010","00100","01010","10001","10001"},
  Y={"10001","10001","01010","00100","00100","00100","00100"},
  Z={"11111","00001","00010","00100","01000","10000","11111"},
  ["0"]={"01110","10011","10101","10101","11001","10001","01110"},
  ["1"]={"00100","01100","00100","00100","00100","00100","01110"},
  ["2"]={"01110","10001","00001","00110","01000","10000","11111"},
  ["3"]={"11110","00001","00001","01110","00001","00001","11110"},
  ["4"]={"00010","00110","01010","10010","11111","00010","00010"},
  ["5"]={"11111","10000","11110","00001","00001","10001","01110"},
  ["6"]={"01110","10000","11110","10001","10001","10001","01110"},
  ["7"]={"11111","00001","00010","00100","01000","01000","01000"},
  ["8"]={"01110","10001","10001","01110","10001","10001","01110"},
  ["9"]={"01110","10001","10001","01111","00001","00001","01110"},
  [" "]={"00000","00000","00000","00000","00000","00000","00000"},
  ["-"]={"00000","00000","00000","11111","00000","00000","00000"},
  [":"]={"00000","00100","00100","00000","00100","00100","00000"},
  ["/"]={"00001","00010","00010","00100","01000","01000","10000"},
  ["."]={"00000","00000","00000","00000","00000","01100","01100"},
  ["!"]={"00100","00100","00100","00100","00100","00000","00100"},
  ["<"]={"00010","00100","01000","10000","01000","00100","00010"},
  [">"]={"01000","00100","00010","00001","00010","00100","01000"},
  ["^"]={"00100","01110","11111","00100","00100","00100","00000"},
  ["("]={"00010","00100","01000","01000","01000","00100","00010"},
  [")"]={"01000","00100","00010","00010","00010","00100","01000"},
  ["#"]={"01010","11111","01010","01010","11111","01010","00000"},
  ["'"]={"00100","00100","00000","00000","00000","00000","00000"},
  ["+"]={"00000","00100","00100","11111","00100","00100","00000"},
  ["*"]={"00000","00000","00100","01110","00100","00000","00000"},
}

function Pix.width(text, sc)
  sc = sc or 1
  local n = #tostring(text)
  if n == 0 then return 0 end
  return (n * 6 - 1) * sc
end

-- Fit a single line to a pixel width without making it smaller than minScale.
function Pix.fit(text, maxW, preferredScale, minScale)
  text = tostring(text or "")
  preferredScale, minScale = preferredScale or 1, minScale or 1
  local scale = preferredScale
  while scale > minScale and Pix.width(text, scale) > maxW do scale = scale - 1 end
  if Pix.width(text, scale) <= maxW then return text, scale end
  local suffix = (#text > 3) and "..." or ""
  while #text > 0 and Pix.width(text .. suffix, scale) > maxW do text = text:sub(1, -2) end
  return text .. suffix, scale
end

-- Wrap words into bounded pixel-font lines; the last permitted line is ellipsized.
function Pix.wrap(text, maxW, sc, maxLines)
  sc, maxLines = sc or 1, maxLines or math.huge
  local lines, line = {}, ""
  for word in tostring(text or ""):gmatch("%S+") do
    local wrappedWord = word
    if Pix.width(wrappedWord, sc) > maxW then wrappedWord = Pix.fit(wrappedWord, maxW, sc, sc) end
    local candidate = line == "" and wrappedWord or (line .. " " .. wrappedWord)
    if line ~= "" and Pix.width(candidate, sc) > maxW then
      lines[#lines + 1] = line
      line = wrappedWord
      if #lines >= maxLines then break end
    else line = candidate end
  end
  if #lines < maxLines and line ~= "" then lines[#lines + 1] = line end
  if #lines == maxLines then
    local consumed = table.concat(lines, " ")
    local all = tostring(text or ""):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
    if #consumed < #all then
      local last = lines[#lines]
      while #last > 0 and Pix.width(last .. "...", sc) > maxW do last = last:sub(1, -2) end
      lines[#lines] = last .. "..."
    end
  end
  return lines
end

function Pix.printWrapped(text, x, y, sc, col, align, maxW, maxLines, outline)
  local lines = Pix.wrap(text, maxW, sc, maxLines)
  for i, line in ipairs(lines) do Pix.print(line, x, y + (i - 1) * 9 * (sc or 1), sc, col, align, maxW, outline) end
  return #lines
end

local function drawGlyphs(str, x, y, sc, colFn)
  str = tostring(str):upper()
  local cx = math.floor(x)
  local cy = math.floor(y)
  for k = 1, #str do
    local g = GLYPHS[str:sub(k, k)] or GLYPHS[" "]
    for row = 1, 7 do
      local line = g[row]
      local c = colFn(row)
      love.graphics.setColor(c)
      for col = 1, 5 do
        if line:sub(col, col) == "1" then
          love.graphics.rectangle("fill", cx + (col - 1) * sc, cy + (row - 1) * sc, sc, sc)
        end
      end
    end
    cx = cx + 6 * sc
  end
end

-- Crisp pixel text with optional 1px black outline/shadow
function Pix.print(text, x, y, sc, col, align, w, outline)
  sc = sc or 1
  col = col or { 1, 1, 1, 1 }
  local tw = Pix.width(text, sc)
  if align == "center" and w then x = x + math.floor((w - tw) / 2)
  elseif align == "right" and w then x = x + (w - tw) end
  if outline then
    local blk = { 0.04, 0.05, 0.09, 1 }
    for _, o in ipairs{ {-1,0},{1,0},{0,-1},{0,1},{1,1} } do
      drawGlyphs(text, x + o[1]*sc, y + o[2]*sc, sc, function() return blk end)
    end
  else
    local sh = { 0.04, 0.05, 0.09, 0.9 }
    drawGlyphs(text, x + sc, y + sc, sc, function() return sh end)
  end
  drawGlyphs(text, x, y, sc, function() return col end)
  love.graphics.setColor(1, 1, 1, 1)
end

-- Iconic 16-bit SNES arcade gold-to-orange outlined header (like SUPER SOCCER / SELECT TEAM!)
function Pix.arcadeTitle(text, x, y, sc, align, w, topCol, botCol)
  sc = sc or 2
  topCol = topCol or { 1.00, 0.92, 0.30, 1 }
  botCol = botCol or { 0.98, 0.56, 0.12, 1 }
  local hiCol = { 1, 1, 0.85, 1 }
  local tw = Pix.width(text, sc)
  if align == "center" and w then x = x + math.floor((w - tw) / 2)
  elseif align == "right" and w then x = x + (w - tw) end

  -- Thick chunky black pixel outline + drop
  local blk = { 0.04, 0.04, 0.08, 1 }
  for oy = -1, 2 do
    for ox = -1, 2 do
      if ox ~= 0 or oy ~= 0 then
        drawGlyphs(text, x + ox * math.max(1, math.floor(sc * 0.6)), y + oy * math.max(1, math.floor(sc * 0.6)), sc, function() return blk end)
      end
    end
  end
  -- 2-tone gold/orange fill with 1-row top highlight
  drawGlyphs(text, x, y, sc, function(row)
    if row == 1 then return hiCol
    elseif row <= 4 then return topCol
    else return botCol end
  end)
  love.graphics.setColor(1, 1, 1, 1)
end

-- Authentic 16-bit dithered teal-blue arcade background (like the SELECT TEAM screenshot!)
function Pix.ditherBg(w, h)
  love.graphics.setColor(0.04, 0.44, 0.56, 1)
  love.graphics.rectangle("fill", 0, 0, w, h)
  -- Vertical dithered bands
  love.graphics.setColor(0.03, 0.35, 0.48, 1)
  for y = 0, h - 1, 2 do
    for x = (y % 4 == 0) and 0 or 2, w - 1, 4 do
      love.graphics.rectangle("fill", x, y, 2, 2)
    end
  end
  -- Darker border vignette frame
  love.graphics.setColor(0.02, 0.24, 0.36, 1)
  love.graphics.rectangle("fill", 0, 0, w, 6)
  love.graphics.rectangle("fill", 0, h - 6, w, 6)
  love.graphics.rectangle("fill", 0, 0, 6, h)
  love.graphics.rectangle("fill", w - 6, 0, 6, h)
  love.graphics.setColor(1, 1, 1, 1)
end

-- Chunky 16-bit pixel panel with black outer border & 1px inner bevel
function Pix.box(x, y, w, h, fill, border, hi)
  x, y, w, h = math.floor(x), math.floor(y), math.floor(w), math.floor(h)
  love.graphics.setColor(0.04, 0.05, 0.09, 1)
  love.graphics.rectangle("fill", x - 1, y - 1, w + 2, h + 2)
  love.graphics.setColor(fill or { 0.08, 0.13, 0.22, 1 })
  love.graphics.rectangle("fill", x, y, w, h)
  if hi then
    love.graphics.setColor(hi)
    love.graphics.rectangle("fill", x + 1, y + 1, w - 2, 1)
  end
  if border then
    love.graphics.setColor(border)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1)
  end
  love.graphics.setColor(1, 1, 1, 1)
end

-- Chunky pixel keycap (for the home screen controls panel, like SUPER SOCCER!)
function Pix.keycap(label, x, y, w, h, col)
  x, y, w, h = math.floor(x), math.floor(y), math.floor(w), math.floor(h)
  col = col or { 0.58, 0.62, 0.70, 1 }
  -- dark 3D keycap base
  love.graphics.setColor(0.04, 0.05, 0.09, 1)
  love.graphics.rectangle("fill", x - 1, y - 1, w + 2, h + 4)
  love.graphics.setColor(col[1] * 0.55, col[2] * 0.55, col[3] * 0.55, 1)
  love.graphics.rectangle("fill", x, y + 2, w, h)
  -- top face
  love.graphics.setColor(col)
  love.graphics.rectangle("fill", x, y, w, h - 1)
  love.graphics.setColor(math.min(1, col[1] + 0.2), math.min(1, col[2] + 0.2), math.min(1, col[3] + 0.2), 1)
  love.graphics.rectangle("fill", x + 1, y + 1, w - 2, 1)
  Pix.print(label, x, y + math.floor((h - 7) / 2), 1, { 1, 1, 1, 1 }, "center", w, false)
end

-- Chunky pixel football cursor (bobs next to active menu item)
local BALL10 = {
  "...kkkk...",
  ".kkwwwwkk.",
  ".kwkwwkwk.",
  "kwwkkkkwwk",
  "kwkkoookwk",
  "kwkkoookwk",
  "kwwkkkkwwk",
  ".kwkwwkwk.",
  ".kkwwwwkk.",
  "...kkkk...",
}
function Pix.ballIcon(x, y, sc)
  sc = sc or 1
  x, y = math.floor(x), math.floor(y)
  local cols = { k = {0.06,0.06,0.10,1}, w = {0.96,0.96,0.98,1}, o = {0.98,0.58,0.12,1} }
  for j, row in ipairs(BALL10) do
    for i = 1, #row do
      local ch = row:sub(i, i)
      if ch ~= "." then
        love.graphics.setColor(cols[ch])
        love.graphics.rectangle("fill", x + (i - 1) * sc, y + (j - 1) * sc, sc, sc)
      end
    end
  end
  love.graphics.setColor(1, 1, 1, 1)
end

return Pix
