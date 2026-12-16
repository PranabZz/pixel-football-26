-- game/broadcast.lua — Mode-specific televised broadcast identity & artwork manager.
-- Pure-Lua metadata & themes (headless-testable); LÖVE image loading is lazy & safe.
local Nations = require("src.data.nations")
local Brand = require("src.ui.brand")

local BC = {}

-- Competition broadcast themes (original designs, zero copyrighted broadcaster/tournament logos)
BC.THEMES = {
  worldcup = {
    id = "worldcup",
    title = "INTERNATIONAL WORLD CUP",
    shortTitle = "WORLD CUP",
    bug = "GLOBAL TV",
    replayTag = "WC REPLAY",
    bgPath = Brand.BACKDROPS.worldcup,
    primary = { 0.90, 0.72, 0.29, 1 },   -- Championship Gold
    accent  = { 0.84, 0.16, 0.22, 1 },   -- International Crimson
    panel   = { 0.04, 0.07, 0.14, 0.90 },
    border  = { 0.90, 0.72, 0.29, 1 },
    dramatic = true,
  },
  league = {
    id = "league",
    title = "WORLD INTERNATIONAL LEAGUE",
    shortTitle = "WORLD LEAGUE",
    bug = "LEAGUE TV",
    replayTag = "LEAGUE REPLAY",
    bgPath = Brand.BACKDROPS.league,
    primary = { 0.22, 0.76, 0.92, 1 },   -- Broadcast Steel Cyan
    accent  = { 0.16, 0.74, 0.45, 1 },   -- Pitch Emerald
    panel   = { 0.04, 0.08, 0.16, 0.90 },
    border  = { 0.22, 0.76, 0.92, 1 },
    dramatic = false,
  },
  friendly = {
    id = "friendly",
    title = "INTERNATIONAL FRIENDLY",
    shortTitle = "FRIENDLY",
    bug = "MATCHDAY TV",
    replayTag = "REPLAY",
    bgPath = Brand.BACKDROPS.friendly,
    primary = { 0.96, 0.97, 0.99, 1 },   -- Crisp Broadcast White
    accent  = { 0.30, 0.74, 0.94, 1 },   -- Clear Sky Blue
    panel   = { 0.05, 0.11, 0.20, 0.88 },
    border  = { 0.52, 0.78, 0.96, 1 },
    dramatic = false,
  },
}

-- Club Career: the league broadcast look with its own titles (backdrop + emblem stay the league's).
BC.THEMES.career = setmetatable({ id = "career", title = "CLUB CAREER", shortTitle = "CLUB CAREER", bug = "CLUB TV",
  replayTag = "REPLAY" }, { __index = BC.THEMES.league })

function BC.getImage(compId, match)
  local key = Brand.backdropKeyFor(match, compId)
  return Brand.getBackdrop(key)
end

-- Build normalized broadcast metadata from match options / competition state
function BC.buildMeta(opts)
  opts = opts or {}
  local compId = opts.compId or "friendly"
  if not BC.THEMES[compId] then compId = "friendly" end
  local th = BC.THEMES[compId]
  return {
    compId = compId,
    theme = th,
    compName = opts.compName or th.title,
    stage = opts.stage or (compId == "worldcup" and "GROUP STAGE" or ((compId == "league" or compId == "career") and "MATCHWEEK 01" or "INTERNATIONAL FRIENDLY")),
    matchNum = opts.matchNum or nil,
    homeRank = opts.homeRank or nil,
    homePts = opts.homePts or nil,
    awayRank = opts.awayRank or nil,
    awayPts = opts.awayPts or nil,
    stadiumName = opts.stadiumName or "NATIONAL ARENA",
    venueName = opts.venueName or nil,
  }
end

function BC.themeOf(match)
  local meta = match and match.broadcast
  if meta and meta.compId and BC.THEMES[meta.compId] then
    return BC.THEMES[meta.compId], meta
  end
  -- Infer cleanly from roundName if no explicit broadcast metadata was attached
  local rn = (match and match.roundName or ""):upper()
  if rn:find("WORLD CUP") or rn:find("GROUP") or rn:find("FINAL") or rn:find("CUP") then
    return BC.THEMES.worldcup, BC.buildMeta({ compId = "worldcup", stage = rn ~= "" and rn or "KNOCKOUT" })
  elseif rn:find("LEAGUE") or rn:find("WEEK") or rn:find("MW") then
    return BC.THEMES.league, BC.buildMeta({ compId = "league", stage = rn ~= "" and rn or "MATCHWEEK" })
  end
  return BC.THEMES.friendly, BC.buildMeta({ compId = "friendly", stage = "INTERNATIONAL FRIENDLY" })
end

-- Draw a crisp team flag or club color crest at (x, y, w, h)
function BC.drawTeamBadge(team, x, y, w, h)
  if not team then return end
  if team.flag then
    Nations.drawFlag(team, x, y, w, h)
    return
  end
  -- Club kit fallback badge
  local j = (team.home and team.home.jersey) or "#dc2626"
  local j2 = (team.home and team.home.jersey2) or "#ffffff"
  local function hexCol(h)
    h = h:gsub("#", "")
    return tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, 1
  end
  love.graphics.setColor(hexCol(j))
  love.graphics.rectangle("fill", x, y, w, h)
  love.graphics.setColor(hexCol(j2))
  love.graphics.rectangle("fill", x + math.floor(w * 0.35), y, math.max(2, math.floor(w * 0.30)), h)
  love.graphics.setColor(0.05, 0.08, 0.14, 1)
  love.graphics.rectangle("line", x, y, w, h)
end

-- Draw competition-specific original pixel crest emblem (trophy / shield / globe)
function BC.drawCompEmblem(compId, cx, cy, scale)
  local s = scale or 1
  if compId == "worldcup" then
    -- Original golden cup silhouette
    love.graphics.setColor(0.96, 0.77, 0.09, 1)
    love.graphics.rectangle("fill", cx - 5 * s, cy - 6 * s, 10 * s, 6 * s)
    love.graphics.rectangle("fill", cx - 3 * s, cy, 6 * s, 3 * s)
    love.graphics.rectangle("fill", cx - 2 * s, cy + 3 * s, 4 * s, 3 * s)
    love.graphics.rectangle("fill", cx - 5 * s, cy + 6 * s, 10 * s, 2 * s)
    love.graphics.setColor(0.86, 0.08, 0.24, 1)
    love.graphics.rectangle("fill", cx - 3 * s, cy - 4 * s, 6 * s, 2 * s)
  elseif compId == "league" or compId == "career" then
    -- Original shield & pitch emblem
    love.graphics.setColor(0.13, 0.83, 0.93, 1)
    love.graphics.rectangle("fill", cx - 5 * s, cy - 6 * s, 10 * s, 9 * s)
    love.graphics.rectangle("fill", cx - 3 * s, cy + 3 * s, 6 * s, 3 * s)
    love.graphics.setColor(0.09, 0.64, 0.29, 1)
    love.graphics.rectangle("fill", cx - 3 * s, cy - 4 * s, 6 * s, 5 * s)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.rectangle("fill", cx - 1 * s, cy - 2 * s, 2 * s, 2 * s)
  else
    -- Clean matchday ball emblem
    love.graphics.setColor(0.94, 0.97, 1, 1)
    love.graphics.circle("fill", cx, cy, 5 * s)
    love.graphics.setColor(0.22, 0.74, 0.97, 1)
    love.graphics.circle("line", cx, cy, 5 * s)
    love.graphics.rectangle("fill", cx - 1 * s, cy - 1 * s, 2 * s, 2 * s)
  end
end

return BC
