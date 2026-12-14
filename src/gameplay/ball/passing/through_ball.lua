-- src/gameplay/ball/passing/through_ball.lua
-- Responsibility: Through-ball lead-point targeting and weighted pass calculation.
-- Owns: Calculating the space ahead of a sprinting receiver.
-- Does NOT own: AI decision to attempt a through ball (src/ai/scenarios/attack/).
-- Dependencies: src/physics/vectors/vector2d.lua, src/physics/distance/distance.lua, src/physics/interpolation/interpolation.lua

local Vector2D      = require("src.physics.vectors.vector2d")
local Distance      = require("src.physics.distance.distance")
local Interpolation = require("src.physics.interpolation.interpolation")

local ThroughBall = {}

--- Compute the lead target point (leadX, leadY) and pass velocity (vx, vy)
--- ahead of a moving receiver.
--- Formula: leadPoint = receiverPos + receiverVel * leadTime
--- @param passerX number Passer X (px).
--- @param passerY number Passer Y (px).
--- @param receiver table Receiver entity with x, y, vx, vy.
--- @param power number Normalized power [0.2 .. 1.0].
--- @return table result { leadX, leadY, vx, vy, leadTime }
function ThroughBall.computeTarget(passerX, passerY, receiver, power)
  local p = Interpolation.clamp(power or 0.7, 0.2, 1.0)
  local dist = Distance.between2D(passerX, passerY, receiver.x, receiver.y)
  local passSpeed = 240 + p * 200
  local leadTime = Interpolation.clamp(dist / passSpeed, 0.15, 0.95)
  local leadX = receiver.x + (receiver.vx or 0) * leadTime
  local leadY = receiver.y + (receiver.vy or 0) * leadTime
  local ux, uy = Vector2D.normalize(leadX - passerX, leadY - passerY)
  return {
    leadX = leadX,
    leadY = leadY,
    vx = ux * passSpeed,
    vy = uy * passSpeed,
    leadTime = leadTime,
  }
end

return ThroughBall
