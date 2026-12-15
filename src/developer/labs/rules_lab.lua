-- Dev Mode section 12: Red Card Inspector, Substitution / Formation tester and Curve Physics Lab.
-- Every button calls the real match API (sendOff via whistleFoul, requestSubstitution, applyFormation,
-- SubsAI.plan) on the isolated dev match; the curve plot fires real shots through curve_lab.
local SubsAI = require("src.ai.core.subs_ai")
local Lab    = require("src.developer.labs.curve_lab")

local R = { log = "", shots = nil }

local function queued(m, team, p, inn)
  for _, q in ipairs(m.subQueue[team]) do if q.inn == inn or (p and q.outSlot == p.slot) then return true end end
end

local function firstFree(m, team)
  for i, b in ipairs(m.bench[team]) do
    if b.role ~= "GK" and not queued(m, team, nil, b) then return i end
  end
end

local function outfield(m, team, role)
  for slot = 2, 11 do
    local p = m:get(team, slot)
    if p and not p.dismissed and (not role or p.role == role) and not queued(m, team, p) then return p end
  end
end

local function foul(m, offender, sev)
  local victim = outfield(m, 3 - offender.team) or m:get(3 - offender.team, 1)
  m.phase = "play"
  m:whistleFoul(offender, victim, offender.x, offender.y, "DEV TEST", sev)
end

R.ACTIONS = {
  { id = "red",    label = "Direct Red (home)",  run = function(m) local p = outfield(m, 1, "MID"); foul(m, p, 3); return p end },
  { id = "yellow", label = "Second Yellow (home)", run = function(m) local p = outfield(m, 1, "DEF"); foul(m, p, 2); if not p.dismissed then foul(m, p, 2) end; return p end },
  { id = "gkred",  label = "Keeper Red (home)",  run = function(m) local p = m:get(1, 1); foul(m, p, 3); return p end },
  { id = "aired",  label = "AI Red (away)",      run = function(m) local p = outfield(m, 2, "FWD") or outfield(m, 2); foul(m, p, 3); return p end },
  { id = "sub",    label = "Request Home Sub",   run = function(m)
      local p, b = outfield(m, 1), firstFree(m, 1)
      if not (p and b) then return nil, "no player / bench left" end
      local ok, why = m:requestSubstitution(1, p.slot, b)
      return p, ok and (why == "queued" and "queued for next stoppage" or "done") or tostring(why)
    end },
  { id = "aisub",  label = "AI Sub Plan (away)", run = function(m)
      local plan = SubsAI.plan(m, 2)
      return nil, plan and ("out slot " .. plan.outSlot .. " -> bench " .. plan.benchIndex) or "no sub wanted now"
    end },
  { id = "form",   label = "Next Formation (home)", run = function(m)
      local keys = {}
      for k in pairs(m.FORMATIONS) do keys[#keys + 1] = k end
      table.sort(keys)
      local cur = m.teams[1].formation
      local nxt = keys[1]
      for i, k in ipairs(keys) do if k == cur then nxt = keys[i % #keys + 1] end end
      return nil, m:applyFormation(1, nxt) and ("formation " .. nxt) or "rejected"
    end },
}

function R.run(m, id)
  for _, a in ipairs(R.ACTIONS) do
    if a.id == id then
      local p, msg = a.run(m)
      R.log = a.label .. ": " .. (p and ((p.name or "?") .. (p.dismissed and " SENT OFF" or "")) or "") .. (msg and (" " .. msg) or "")
      return p, msg
    end
  end
end

-- Real shots at 260 px, power 0.75: low (35) vs high (95) curve rating, from both sides of the box.
function R.fireCurves()
  R.shots = {}
  for _, cfg in ipairs({ { 35, 60 }, { 35, -60 }, { 95, 60 }, { 95, -60 } }) do
    local a = cfg[1]
    local r = Lab.fire({ dist = 260, power = 0.75, side = cfg[2], attrs = { curve = a, shooting = a, composure = a } })
    r.rating = a
    R.shots[#R.shots + 1] = r
  end
end

function R.summary(m)
  local lines = {}
  for t = 1, 2 do
    local on = 0
    for _, p in ipairs(m:onPitch()) do if p.team == t then on = on + 1 end end
    lines[#lines + 1] = ("Team %d: %d on pitch | subs used %d left %d | queued %d | keeper swapped %s"):format(
      t, on, m.substitutionsUsed[t] or 0, m:subsLeft(t), #m.subQueue[t], tostring(m.keeperSwapped and m.keeperSwapped[t] or false))
  end
  lines[#lines + 1] = ("Phase %s | formation %s"):format(m.phase, m.teams[1].formation or "?")
  return lines
end

function R.draw(m, x, y, w, button)
  local lg = love.graphics
  local cols = 4
  local bw = math.floor((w - (cols - 1) * 6) / cols)
  for i, a in ipairs(R.ACTIONS) do
    local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
    button(x + c * (bw + 6), y + r * 32, bw, 26, a.label, false, function() R.run(m, a.id) end)
  end
  local ty = y + 70
  lg.setColor(0.9, 0.95, 1, 1)
  for i, l in ipairs(R.summary(m)) do lg.print(l, x, ty + (i - 1) * 18) end
  lg.setColor(1, 0.85, 0.4, 1)
  lg.print(R.log, x, ty + 56)

  -- Curve Physics Lab: top-down plot of the attacking third
  local py = ty + 84
  button(x, py, 220, 26, "Fire Curve Shots (real physics)", false, R.fireCurves)
  lg.setColor(0.75, 0.82, 0.95, 1)
  lg.print("orange = curve 35   cyan = curve 95   dist 260 power 0.75", x + 230, py + 6)
  local W, H = m.W, m.H
  -- frame: last 300 px of pitch, 280 px around the goal centre (same scale both axes)
  local gx, gy, gh = x, py + 34, 220
  local k = gh / 280
  local gw = math.floor(300 * k)
  local function P(px, pyy) return gx + (px - (W - 300)) * k, gy + (pyy - (H / 2 - 140)) * k end
  lg.setColor(0.10, 0.36, 0.16, 1); lg.rectangle("fill", gx, gy, gw, gh)
  lg.setColor(1, 1, 1, 0.8)
  local gx1, gy1 = P(W, H / 2 - m.GOAL_HALF)
  local _, gy2 = P(W, H / 2 + m.GOAL_HALF)
  lg.setLineWidth(3); lg.line(gx1 - 1, gy1, gx1 - 1, gy2); lg.setLineWidth(1)
  for _, s in ipairs(R.shots or {}) do
    if s.rating < 50 then lg.setColor(1, 0.6, 0.2, 1) else lg.setColor(0.3, 0.9, 1, 1) end
    for i = 2, #s.path do
      local ax, ay = P(s.path[i - 1][1], s.path[i - 1][2])
      local bx, by = P(s.path[i][1], s.path[i][2])
      lg.line(ax, ay, bx, by)
    end
  end
  lg.setColor(0.9, 0.95, 1, 1)
  for i, s in ipairs(R.shots or {}) do
    lg.print(("curve %d side %s: bend %.0f px  peak z %.0f  %s"):format(s.rating, i % 2 == 1 and "+" or "-", s.bend, s.peakZ,
      s.onTarget and "ON TARGET" or "off"), gx + gw + 12, gy + (i - 1) * 18)
  end
end

return R
