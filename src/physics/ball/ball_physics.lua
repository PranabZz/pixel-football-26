--- 3D Football Ball Physics Engine.
---
--- Pure-Lua kinematic simulation for airborne trajectory, gravity, Magnus aerodynamic curve,
--- turf bounce, surface-dependent rolling/air drag, and cylindrical goal-post / crossbar collisions.
---
--- Coordinate & unit conventions:
---   - x, y : horizontal pitch coordinates in world units (0..1120, 0..660).
---   - z    : vertical height above the grass in world units (z = 0 is turf level, GOAL_H = 30).
---   - vx, vy, vz : velocity components in world units per second.
---   - spin : lateral Magnus spin rate (positive bends left of travel, negative bends right).
---   - dt   : simulation time step in seconds (sub-stepped so fast shots never tunnel through posts).

local BallPhysics = {}

--- Downward gravitational acceleration in world units / second^2.
--- Safe to tune slightly, but shooting elevation formulas in shooting.lua depend on this value.
--- The more the gravity is the more will the ball stay low and the ball will be harder to shoot meaning it defines the pull power.
BallPhysics.GRAVITY = 550

--- Lateral aerodynamic Magnus acceleration multiplier (world units / s^2 per unit spin).
--- Produces realistic bending free kicks and curved shots while the ball is airborne (z > 0).
BallPhysics.MAGNUS_COEFF = 95

--- Magnus force grows with ball speed: at MAGNUS_REF_SPEED the coefficient applies 1:1, slower balls bend
--- less, faster ones a little more (clamped). Spin is capped so no shot can produce a cartoon banana.
BallPhysics.MAGNUS_REF_SPEED = 460
BallPhysics.MAGNUS_SPEED_MIN, BallPhysics.MAGNUS_SPEED_MAX = 0.35, 1.2
BallPhysics.MAX_SPIN = 4.0

--- Exponential spin decay rate per second (1/s) due to air viscosity.
BallPhysics.SPIN_DECAY_RATE = 0.9

--- Minimum downward impact speed (world units / s) required to trigger a vertical bounce.
--- Impacts gentler than this settle smoothly to z = 0 without micro-bouncing.
BallPhysics.MIN_BOUNCE_SPEED = 8

--- Minimum downward impact speed (world units / s) required to emit a bounce audio event.
BallPhysics.AUDIO_BOUNCE_SPEED = 80

--- Base coefficient of restitution on dry turf (fraction of vertical speed retained on bounce).
--- Multiplied by weather/venue `envPhys.ballBounce` (e.g. wet turf bounces slightly less).
BallPhysics.BASE_RESTITUTION = 0.58

--- Horizontal velocity retention factor applied on each turf bounce (6% energy lost to impact).
BallPhysics.BOUNCE_HORIZONTAL_RETAIN = 0.94

--- Goal frame collision radii (world units) and restitution coefficients.
BallPhysics.POST_RESTITUTION = 0.74
BallPhysics.POST_TANGENTIAL_RETAIN = 0.88
BallPhysics.BAR_RESTITUTION = 0.72
BallPhysics.BAR_TANGENTIAL_RETAIN = 0.86

--- Visual ball rotation speed multiplier (radians per world unit travelled).
BallPhysics.ROTATION_PER_UNIT = 0.16

local function vectorLength(dx, dy)
    return math.sqrt(dx * dx + dy * dy)
end

local clamp = require("src.physics.interpolation.interpolation").clamp

--- Applies lateral Magnus curve acceleration to an airborne spinning ball.
---
--- Physics model:
---   A spinning sphere moving through air experiences a lateral force perpendicular to its
---   horizontal velocity vector (vx, vy):
---     perpUnit = (-vy / speed, vx / speed)
---     deltaV   = perpUnit * magnusAccel(spin, speed) * subDeltaTime   (spin capped, scaled by speed)
---
---   Spin decays exponentially over time: spin_new = spin * max(0, 1 - SPIN_DECAY_RATE * dt).
---   Only applied while airborne (z > 0) and moving faster than 20 units/s.
---
--- @param ball table Ball state `{ vx, vy, z, spin }`.
--- @param subDeltaTime number Sub-step elapsed time in seconds.
--- Sideways acceleration (world units / s^2) for a spin at a horizontal speed. Shared by the live ball,
--- the free-kick preview and the curve-shot aim compensation so all three agree.
function BallPhysics.magnusAccel(spin, horizontalSpeed)
    spin = clamp(spin or 0, -BallPhysics.MAX_SPIN, BallPhysics.MAX_SPIN)
    local f = clamp(horizontalSpeed / BallPhysics.MAGNUS_REF_SPEED, BallPhysics.MAGNUS_SPEED_MIN, BallPhysics.MAGNUS_SPEED_MAX)
    return spin * BallPhysics.MAGNUS_COEFF * f
end

function BallPhysics.applyMagnusCurve(ball, subDeltaTime)
    local spin = ball.spin or 0
    if math.abs(spin) > 0.02 and (ball.z or 0) > 0 then
        local horizontalSpeed = vectorLength(ball.vx, ball.vy)
        if horizontalSpeed > 20 then
            -- Unit vector rotated +90 degrees from the horizontal travel direction.
            local perpX = -ball.vy / horizontalSpeed
            local perpY = ball.vx / horizontalSpeed
            local lateralAccel = BallPhysics.magnusAccel(spin, horizontalSpeed) * subDeltaTime
            ball.vx = ball.vx + perpX * lateralAccel
            ball.vy = ball.vy + perpY * lateralAccel
        end
    end
    ball.spin = spin * math.max(0, 1 - BallPhysics.SPIN_DECAY_RATE * subDeltaTime)
end

--- Integrates ball position and vertical gravity for one sub-step, resolving turf bounce.
---
--- Kinematic equations (semi-implicit Euler):
---   x_new  = x  + vx * dt
---   y_new  = y  + vy * dt
---   z_new  = z  + vz * dt
---   vz_new = vz - GRAVITY * dt
---
--- Bounce condition (when z_new <= 0):
---   If |vz| > MIN_BOUNCE_SPEED:
---     vz_after = -vz * (BASE_RESTITUTION * bounceMultiplier)
---     (vx, vy) *= BOUNCE_HORIZONTAL_RETAIN
---   Else:
---     vz_after = 0  (ball settles cleanly onto the grass)
---
--- @param ball table Ball state `{ x, y, z, vx, vy, vz }`.
--- @param subDeltaTime number Sub-step elapsed time in seconds.
--- @param bounceMultiplier number Weather/surface bounce scale (1.0 on dry grass).
--- @return boolean bouncedHard True if the ball struck the turf hard enough for bounce audio.
--- @return number impactVolume Normalized [0.25..0.70] audio volume if bouncedHard is true.
function BallPhysics.stepMotionAndBounce(ball, subDeltaTime, bounceMultiplier)
    local previousHeight = ball.z or 0

    ball.x = ball.x + ball.vx * subDeltaTime
    ball.y = ball.y + ball.vy * subDeltaTime
    ball.z = previousHeight + ball.vz * subDeltaTime
    ball.vz = ball.vz - BallPhysics.GRAVITY * subDeltaTime

    local bouncedHard = false
    local impactVolume = 0

    if ball.z <= 0 then
        ball.z = 0
        if ball.vz < -BallPhysics.MIN_BOUNCE_SPEED then
            if previousHeight > 0 and ball.vz < -BallPhysics.AUDIO_BOUNCE_SPEED then
                bouncedHard = true
                impactVolume = clamp(-ball.vz / 500, 0.25, 0.70)
            end
            local restitution = BallPhysics.BASE_RESTITUTION * (bounceMultiplier or 1.0)
            ball.vz = -ball.vz * restitution
            ball.vx = ball.vx * BallPhysics.BOUNCE_HORIZONTAL_RETAIN
            ball.vy = ball.vy * BallPhysics.BOUNCE_HORIZONTAL_RETAIN
        else
            ball.vz = 0
        end
    end

    return bouncedHard, impactVolume
end

--- Applies aerodynamic drag (when airborne) or turf rolling friction (when on the grass).
---
--- Deceleration formula:
---   newSpeed = max(0, speed - (speed * quadraticCoeff + linearCoeff) * dt)
---
--- Combining a velocity-proportional term (`speed * coeff`) with a small constant linear term
--- (`linearCoeff`) gives natural exponential deceleration at high speed while ensuring slow
--- rolling balls come to a crisp stop instead of creeping forever.
---
--- @param ball table Ball state `{ vx, vy, z, rot, powerShot }`.
--- @param subDeltaTime number Sub-step elapsed time in seconds.
--- @param balance table Match.BALANCE table containing air/ground drag coefficients.
--- @param surfaceDragMultiplier number Weather/venue surface drag scale (1.0 on dry grass).
function BallPhysics.applyDrag(ball, subDeltaTime, balance, surfaceDragMultiplier)
    local horizontalSpeed = vectorLength(ball.vx, ball.vy)
    if horizontalSpeed <= 0 then return end

    local dragMul = surfaceDragMultiplier or 1.0
    local isAirborne = (ball.z or 0) > 0
    local quadraticCoeff, linearCoeff

    if ball.powerShot then
        quadraticCoeff = 0.025
        linearCoeff = 2
    elseif isAirborne then
        quadraticCoeff = balance.airResistance
        linearCoeff = balance.airLinearDrag
    else
        quadraticCoeff = balance.groundFriction * dragMul
        linearCoeff = balance.groundLinearDrag * dragMul
    end

    local newSpeed = math.max(0, horizontalSpeed - (horizontalSpeed * quadraticCoeff + linearCoeff) * subDeltaTime)
    local speedScale = newSpeed / horizontalSpeed
    ball.vx = ball.vx * speedScale
    ball.vy = ball.vy * speedScale
    ball.rot = (ball.rot or 0) + horizontalSpeed * subDeltaTime * BallPhysics.ROTATION_PER_UNIT
end

--- Resolves elastic 3D collisions between the ball and both goal frames (4 vertical posts + 2 crossbars).
---
--- Geometry:
---   - Each goalpost is a vertical cylinder at (0 or W, H/2 +/- GOAL_HALF) from z = 0..GOAL_H + 2.
---   - Each crossbar is a horizontal cylinder along x = 0 or x = W at height z = GOAL_H.
---
--- Impulse reflection formula along collision normal `n` and tangent `t`:
---   v_normal_after  = -v_normal  * restitution
---   v_tangent_after =  v_tangent * tangentialRetain
---   Deflection also imparts realistic glancing spin proportional to `v_tangent`.
---
--- @param ball table Ball state `{ x, y, z, vx, vy, vz, spin }`.
--- @param pitchW number Pitch width in world units (1120).
--- @param pitchH number Pitch height in world units (660).
--- @param goalHalf number Half-width of the goal mouth (50).
--- @param goalHeight number Crossbar height above grass (30).
--- @param postRadius number Post collision radius (4.5).
--- @param barRadius number Crossbar collision radius (4.8).
--- @return string|nil Hit classification: `"post"`, `"crossbar"`, `"bar-down"`, `"bar-over"`, or nil.
function BallPhysics.resolveGoalFrameCollision(ball, pitchW, pitchH, goalHalf, goalHeight, postRadius, barRadius)
    local hitKind = nil
    local halfH = pitchH * 0.5

    -- 1. Four vertical goalposts (cylinder check in the XY plane for z <= goalHeight + 2).
    if (ball.z or 0) <= goalHeight + 2 then
        local posts = {
            { 0,      halfH - goalHalf },
            { 0,      halfH + goalHalf },
            { pitchW, halfH - goalHalf },
            { pitchW, halfH + goalHalf },
        }
        for _, post in ipairs(posts) do
            local dx = ball.x - post[1]
            local dy = ball.y - post[2]
            local dist = vectorLength(dx, dy)
            if dist < postRadius then
                local nx, ny
                if dist > 1e-4 then
                    nx, ny = dx / dist, dy / dist
                else
                    nx, ny = (post[1] == 0) and 1 or -1, 0
                end
                -- Push ball cleanly outside post radius to prevent sticking.
                ball.x = post[1] + nx * postRadius
                ball.y = post[2] + ny * postRadius
                local vNormal = ball.vx * nx + ball.vy * ny
                if vNormal < 0 then
                    local vTangent      = -ball.vx * ny + ball.vy * nx
                    local vNormalAfter  = -vNormal * BallPhysics.POST_RESTITUTION
                    local vTangentAfter = vTangent * BallPhysics.POST_TANGENTIAL_RETAIN
                    ball.vx             = vNormalAfter * nx - vTangentAfter * ny
                    ball.vy             = vNormalAfter * ny + vTangentAfter * nx
                    if -vNormal > 80 then
                        ball.vz = ball.vz * 0.75 + 18
                    end
                    ball.spin = (ball.spin or 0) + vTangent * 0.006
                    hitKind = "post"
                end
            end
        end
    end

    -- 2. Two horizontal crossbars (cylinder check in the XZ plane within the goal mouth Y range).
    if math.abs(ball.y - halfH) <= goalHalf then
        for _, goalX in ipairs({ 0, pitchW }) do
            local dx = ball.x - goalX
            local dz = (ball.z or 0) - goalHeight
            local dist = vectorLength(dx, dz)
            if dist < barRadius then
                local nx, nz
                if dist > 1e-4 then
                    nx, nz = dx / dist, dz / dist
                else
                    nx, nz = (goalX == 0) and 1 or -1, 0
                end
                ball.x = goalX + nx * barRadius
                ball.z = math.max(0, goalHeight + nz * barRadius)
                local vNormal = ball.vx * nx + ball.vz * nz
                if vNormal < 0 then
                    local vTangent      = -ball.vx * nz + ball.vz * nx
                    local vNormalAfter  = -vNormal * BallPhysics.BAR_RESTITUTION
                    local vTangentAfter = vTangent * BallPhysics.BAR_TANGENTIAL_RETAIN
                    ball.vx             = vNormalAfter * nx - vTangentAfter * nz
                    ball.vz             = vNormalAfter * nz + vTangentAfter * nx
                    ball.vy             = ball.vy * 0.92
                    ball.spin           = (ball.spin or 0) + vTangent * 0.004
                    if nz < -0.35 then
                        hitKind = "bar-down"
                    elseif nz > 0.35 then
                        hitKind = "bar-over"
                    else
                        hitKind = "crossbar"
                    end
                end
            end
        end
    end

    if hitKind then
        ball.hitFrame = hitKind
    end
    return hitKind
end

--- Predicts the time (in seconds) until an airborne ball descends to `targetHeight`.
---
--- Solves the vertical projectile equation:
---   z(t) = z0 + vz * t - 0.5 * GRAVITY * t^2 = targetHeight
---   Using the positive quadratic root:
---     t = (vz + sqrt(vz^2 + 2 * GRAVITY * (z0 - targetHeight))) / GRAVITY
---
--- @param currentHeight number Current ball height z0 (world units).
--- @param verticalVelocity number Current vertical speed vz (world units / s).
--- @param targetHeight number Desired intercept height (default 18 = header height).
--- @return number Clamped intercept time in seconds [0.08..0.72].
function BallPhysics.predictDescentTime(currentHeight, verticalVelocity, targetHeight)
    local g = BallPhysics.GRAVITY
    local heightAboveTarget = math.max(0, (currentHeight or 0) - (targetHeight or 18))
    local vz = verticalVelocity or 0
    local discriminant = math.max(0, vz * vz + 2 * g * heightAboveTarget)
    return clamp((vz + math.sqrt(discriminant)) / g, 0.08, 0.72)
end

return BallPhysics
