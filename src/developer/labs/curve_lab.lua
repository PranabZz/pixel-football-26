-- Curve shot lab (headless): fires REAL curve shots through Shooting.executeShot + match:update and
-- reports bend (max sideways distance from the launch line), where the ball crosses the goal line and
-- how often it is on target. Used by the Dev Mode Curve Lab (F10 > 12), tests/curve_balance.lua and
-- the CLI table (luajit tools/curve_lab.lua [trials]). Needs the roster booted (Roster.boot()).
local Match = require("src.gameplay.match.match")
local Shot = require("src.gameplay.ball.shooting")
local Teams = require("src.data.nations").all()
local Lab = {}

-- One shot; returns { bend, crossY, onTarget, peakZ, flight, path = {{x,y,z}...} } (crossY nil if it never reached the line)
function Lab.fire(opts)
  local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 600 })
  m.phase = "play"
  for _, q in ipairs(m.players) do if q ~= m:get(1, 10) then q.x, q.y, q.dismissed = 40, 20, true end end
  local p = m:get(1, 10)
  p.x, p.y = m.W - opts.dist, m.H / 2 + (opts.side or 60)
  p.dirx, p.diry = 1, 0
  p.attrs = p.attrs or {}
  for k, v in pairs(opts.attrs or {}) do p.attrs[k] = v end
  m.ball.owner, m.ball.x, m.ball.y, m.ball.z = p, p.x + 6, p.y, 0
  m.ctrl = p
  Shot.executeShot(m, p, opts.power, true, opts.mode or "curve")
  local b = m.ball
  local x0, y0, ux, uy
  local bend, peakZ, t, path = 0, 0, 0, {}
  for _ = 1, 240 do
    m:update(1 / 60, {})
    t = t + 1 / 60
    if not b.owner and not x0 then
      x0, y0 = b.x, b.y
      local l = math.sqrt(b.vx * b.vx + b.vy * b.vy)
      ux, uy = b.vx / l, b.vy / l
    end
    if x0 then
      if b.owner or (b.vx * ux + b.vy * uy) < 0 or b.lastTouch ~= p then break end   -- saved / off the frame
      bend = math.max(bend, math.abs((b.x - x0) * uy - (b.y - y0) * ux))
      peakZ = math.max(peakZ, b.z or 0)
      path[#path + 1] = { b.x, b.y, b.z or 0 }
      if b.x >= m.W - 1 then
        local on = math.abs(b.y - m.H / 2) <= m.GOAL_HALF and (b.z or 0) <= m.GOAL_H
        return { bend = bend, crossY = b.y - m.H / 2, onTarget = on, peakZ = peakZ, flight = t, path = path }
      end
      if m.phase ~= "play" then break end
    end
  end
  return { bend = bend, peakZ = peakZ, flight = t, path = path }
end

function Lab.table(trials)
  local rows = {}
  for _, dist in ipairs({ 150, 260, 380 }) do
    for _, power in ipairs({ 0.4, 0.75, 1.0 }) do
      for _, curve in ipairs({ 35, 70, 95 }) do
        local n, on, bend, spread, mean = 0, 0, 0, {}, 0
        for i = 1, trials do
          math.randomseed(i * 17 + dist)
          local r = Lab.fire({ dist = dist, power = power, attrs = { curve = curve, shooting = curve, composure = curve } })
          n = n + 1; bend = bend + r.bend
          if r.onTarget then on = on + 1 end
          if r.crossY then spread[#spread + 1] = r.crossY; mean = mean + r.crossY end
        end
        mean = #spread > 0 and mean / #spread or 0
        local sd = 0
        for _, v in ipairs(spread) do sd = sd + (v - mean) ^ 2 end
        sd = #spread > 1 and math.sqrt(sd / (#spread - 1)) or 0
        rows[#rows + 1] = { dist = dist, power = power, curve = curve, bend = bend / n, onPct = on / n, crossSd = sd }
      end
    end
  end
  return rows
end

return Lab
