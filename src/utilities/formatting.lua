-- src/utilities/formatting.lua
-- Human-readable formatting helpers for match clocks, coordinates, velocities,
-- and developer overlays. Pure Lua (no LÖVE dependencies).

local Formatting = {}

--- Format match elapsed seconds as MM:SS (e.g. "45:00").
--- @param seconds number Elapsed match seconds.
--- @return string Formatted clock string.
function Formatting.formatClock(seconds)
  local total = math.max(0, math.floor(seconds or 0))
  local minutes = math.floor(total / 60)
  local secs = total % 60
  return string.format("%02d:%02d", minutes, secs)
end

--- Format a 2D coordinate pair for compact inspector display.
--- @param x number X coordinate.
--- @param y number Y coordinate.
--- @return string Formatted string like "(560.0, 350.0)".
function Formatting.formatPoint2D(x, y)
  return string.format("(%.1f, %.1f)", x or 0, y or 0)
end

--- Format a 3D coordinate triple (X, Y, Z height) for Ball Physics Lab.
--- @param x number X coordinate.
--- @param y number Y coordinate.
--- @param z number Height Z above pitch.
--- @return string Formatted string like "(560.0, 350.0, z=12.4)".
function Formatting.formatPoint3D(x, y, z)
  return string.format("(%.1f, %.1f, z=%.1f)", x or 0, y or 0, z or 0)
end

--- Format a percentage from a 0..1 ratio (e.g. 0.84 -> "84%").
--- @param ratio number Ratio in [0, 1].
--- @return string Formatted percentage string.
function Formatting.formatPercent(ratio)
  return string.format("%d%%", math.floor((ratio or 0) * 100 + 0.5))
end

return Formatting
