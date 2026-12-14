-- src/gameplay/ball/shooting/curved_shot.lua
-- Responsibility: Curved shot velocity, elevation, and Magnus spin preparation.
-- Owns: Computing lateral spin and initial launch parameters for curved shots.
-- Does NOT own: Gravity integration or collision detection (delegated to src/physics/).
-- Dependencies: src/physics/vectors/vector2d.lua, src/physics/trajectories/projectile.lua

local Vector2D   = require("src.physics.vectors.vector2d")
local Projectile = require("src.physics.trajectories.projectile")

local CurvedShot = {}

--- Compute initial velocity (vx, vy, vz) and spin for a curved shot.
--- Formula:
---   speed = 330 + power * 210  (px/s)
---   spin  = curveDirection * (3.2 + (curveStat / 99) * 2.4)
---   Lateral Magnus acceleration during flight is computed by
---   src/physics/trajectories/projectile.lua:magnusAcceleration().
--- @param dirX number Aim direction X.
--- @param dirY number Aim direction Y.
--- @param power number Normalized shot power in [0.1, 1.0].
--- @param curveDirection number -1 (bend right) to +1 (bend left).
--- @param curveStat number Player curve attribute [1..99].
--- @return table params { vx, vy, vz, spin, initialMagnusAx, initialMagnusAy }
function CurvedShot.compute(dirX, dirY, power, curveDirection, curveStat)
  local ux, uy = Vector2D.normalize(dirX, dirY)
  local p = math.max(0.1, math.min(1.0, power or 0.75))
  local stat = math.max(1, math.min(99, curveStat or 75))
  local speed = 330 + p * 210
  local vx, vy = ux * speed, uy * speed
  local vz = 70 + p * 95
  local spin = (curveDirection or 1) * (3.2 + (stat / 99) * 2.4)
  local ax, ay = Projectile.magnusAcceleration(vx, vy, spin)
  return {
    vx = vx,
    vy = vy,
    vz = vz,
    spin = spin,
    initialMagnusAx = ax,
    initialMagnusAy = ay,
  }
end

return CurvedShot
