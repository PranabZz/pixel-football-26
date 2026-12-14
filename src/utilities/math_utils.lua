-- src/utilities/math_utils.lua
-- Facade re-exporting centralized physics math from src/physics/ so callers
-- have one canonical implementation with zero duplicated formulas.

local Vector2D      = require("src.physics.vectors.vector2d")
local Distance      = require("src.physics.distance.distance")
local Angles        = require("src.physics.angles.angles")
local Interpolation = require("src.physics.interpolation.interpolation")
local Projectile    = require("src.physics.trajectories.projectile")

local MathUtils = {}

MathUtils.clamp              = Interpolation.clamp
MathUtils.lerp               = Interpolation.lerp
MathUtils.distance2D         = Distance.between2D
MathUtils.vectorLength       = Vector2D.length
MathUtils.normalize2D        = Vector2D.normalize
MathUtils.angleBetween       = Angles.between
MathUtils.radiansToDegrees   = Angles.toDegrees
MathUtils.predictLandingPoint = Projectile.predictLanding

return MathUtils
