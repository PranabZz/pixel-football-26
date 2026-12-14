-- src/gameplay/ball/passing/pass.lua
-- Responsibility: Standard ground and lofted pass velocity calculation.
-- Owns: Pass speed scaling by distance and player passing attribute.
-- Does NOT own: AI pass selection (src/ai/scenarios/attack/) or ball integration (src/gameplay/ball/physics/).
-- Dependencies: src/physics/vectors/vector2d.lua, src/physics/distance/distance.lua, src/physics/interpolation/interpolation.lua

local Vector2D      = require("src.physics.vectors.vector2d")
local Distance      = require("src.physics.distance.distance")
local Interpolation = require("src.physics.interpolation.interpolation")

local Pass = {}

--- Compute ground pass velocity (vx, vy, vz) from passer to target point.
--- @param fromX number Passer X (px).
--- @param fromY number Passer Y (px).
--- @param toX number Target X (px).
--- @param toY number Target Y (px).
--- @param power number Normalized pass power [0.1 .. 1.0].
--- @return number vx, number vy, number vz
function Pass.computeGroundPass(fromX, fromY, toX, toY, power)
  local dist = Distance.between2D(fromX, fromY, toX, toY)
  local ux, uy = Vector2D.normalize(toX - fromX, toY - fromY)
  local baseSpeed = Interpolation.clamp(190 + dist * 0.85, 210, 440)
  local speed = baseSpeed * Interpolation.clamp(power or 0.75, 0.4, 1.15)
  return ux * speed, uy * speed, 0
end

return Pass
