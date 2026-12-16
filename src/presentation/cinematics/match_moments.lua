-- Broadcast presentation for match events. The match has already made the change.
--   red card (moment): holds the sim ~3 s, frames the dismissed player while he walks off, shows the card.
--   substitution (notice): a short OFF/ON strip at the top; play is NOT held and nobody walks.
local Pix   = require("src.ui.pixfont")
local Color = require("engine.color")
local Icons = require("src.ui.icons")

local Mo = {}
Mo.NOTICE_DUR, Mo.RED_DUR = 2.8, 3.0

local function lg() return love and love.graphics end
local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
local function ease(t) t = clamp(t, 0, 1); return t * t * (3 - 2 * t) end

-- Next red-card moment, or nil. Consumes the match's event.
function Mo.poll(match)
  local rc = match.redCardShow
  if rc and not rc.seen then
    rc.seen = true
    return { kind = "red", t = 0, p = rc.p, info = rc, dur = Mo.RED_DUR }
  end
end

-- Advance a red-card moment; returns true when finished. The sim is held by the caller meanwhile.
function Mo.step(s, match, dt)
  s.t = s.t + dt
  match:updateWalkOffs(dt)
  return s.t >= s.dur
end

-- Next substitution notice (non-blocking), or nil.
function Mo.pollNotice(match)
  local e = match.subEvents and table.remove(match.subEvents, 1)
  if e then return { kind = "sub", t = 0, ev = e, out = e.out, inn = e.inn, dur = Mo.NOTICE_DUR } end
end

function Mo.stepNotice(n, dt)
  n.t = n.t + dt
  return n.t >= n.dur
end

-- Skip (tap / enter): end now. Players keep walking under the normal match update.
function Mo.skip(s) s.t = s.dur end

-- Camera centre (world coords) and zoom for the red-card moment.
function Mo.camera(s)
  return s.p.x, s.p.y - 10, 1.12
end

local function teamCol(match, team)
  local t = match.teams[team]
  return (t and t.home and Color.hex(t.home.jersey)) or { 0.3, 0.5, 0.9, 1 }
end

-- Red-card overlay.
function Mo.drawScreen(s, match, VW, VH)
  local g = lg()
  if not g then return end
  local a = math.min(1, s.t / 0.3, (s.dur - s.t) / 0.3)
  if s.kind == "red" then
    local p, info = s.p, s.info
    local slide = (1 - ease(math.min(1, s.t / 0.25))) * 18
    local w, h = 224, 54
    local x, y = math.floor((VW - w) / 2), math.floor(VH - h - 22 + slide)
    Pix.box(x, y, w, h, { 0.10, 0.02, 0.04, 0.94 * a }, { 0.95, 0.20, 0.24, a })
    g.setColor(0.95, 0.18, 0.22, a); g.rectangle("fill", x, y, 4, h)
    Icons.draw("redcard", x + 10, y + 11, 32, { alpha = a })
    Pix.print("RED CARD", x + 48, y + 8, 2, { 1, 0.38, 0.38, a }, "left", w - 56, true)
    Pix.print(Pix.fit((p.num and (p.num .. "  ") or "") .. (p.name or ""):upper(), w - 56, 1, 1), x + 48, y + 26, 1, { 1, 1, 1, a }, "left", w - 56, true)
    Pix.print(info.reason or "", x + 48, y + 38, 1, { 1, 0.78, 0.62, a })
  end
end

-- Substitution notice: one compact strip under the top of the screen, slides in and out.
function Mo.drawNotice(n, match, VW)
  local g = lg()
  if not g then return end
  local a = math.min(1, n.t / 0.25, (n.dur - n.t) / 0.25)
  local col = teamCol(match, n.ev.team)
  local team = match.teams[n.ev.team]
  local w, h = 250, 40
  local x, y = math.floor((VW - w) / 2), math.floor(-h + ease(math.min(1, n.t / 0.3, (n.dur - n.t) / 0.3)) * (h + 34))
  Pix.box(x, y, w, h, { 0.04, 0.07, 0.13, 0.94 * a }, col)
  g.setColor(col[1], col[2], col[3], a); g.rectangle("fill", x + 2, y + 2, 4, h - 4)
  Pix.print("SUBSTITUTION  " .. ((team and team.short) or ""):upper(), x + 10, y + 5, 1, { 1, 0.92, 0.3, a }, "left", w - 20, true)
  local function line(ly, tag, tagCol, p)
    g.setColor(tagCol[1], tagCol[2], tagCol[3], a); g.rectangle("fill", x + 10, ly - 1, 22, 9)
    Pix.print(tag, x + 10, ly, 1, { 1, 1, 1, a }, "center", 22, true)
    Pix.print(Pix.fit((p.num or "") .. "  " .. (p.name or ""):upper(), w - 50, 1, 1), x + 38, ly, 1, { 1, 1, 1, a }, "left", w - 50, true)
  end
  line(y + 17, "OFF", { 0.80, 0.16, 0.18 }, n.out)
  line(y + 28, "ON", { 0.12, 0.62, 0.30 }, n.inn)
end

return Mo
