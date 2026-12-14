# Gameplay Mathematics & Physics Reference

All world positions use **world units** on a `1120 × 660` pitch (`x ∈ [0, 1120]`, `y ∈ [0, 660]`, vertical height `z ≥ 0`). Time is in **seconds**.

## 1. Ball Kinematics (`game/ball_physics.lua`)
Fast shots are sub-stepped (`steps = clamp(ceil(maxSpeed * dt / 1.5), 1, 32)`) so the ball never tunnels through goalposts or players.

### Gravity & Position Integration
```text
x_new  = x  + vx * sdt
y_new  = y  + vy * sdt
z_new  = z  + vz * sdt
vz_new = vz - GRAVITY * sdt        (GRAVITY = 560 units/s²)
```

### Turf Bounce
When `z_new <= 0`:
- If `vz < -28`:
  - `vz_after = -vz * (0.58 * envPhys.ballBounce)`
  - `vx, vy = vx * 0.94, vy * 0.94`
- Otherwise `vz = 0` (ball settles cleanly onto grass).

### Aerodynamic Drag & Turf Friction
```text
newSpeed = max(0, speed - (speed * quadraticCoeff + linearCoeff) * sdt)
```
- **Airborne (`z > 0`)**: `quadraticCoeff = 0.14`, `linearCoeff = 2`.
- **On Grass (`z = 0`)**: `quadraticCoeff = 1.45 * ballDrag`, `linearCoeff = 12 * ballDrag`.

### Magnus Aerodynamic Curve (Spinning Shots & Free Kicks)
While airborne (`z > 0`) and `speed > 20`:
```text
perpUnit = (-vy / speed, vx / speed)
(vx, vy) += perpUnit * spin * 95 * sdt
spin     *= max(0, 1 - 0.9 * sdt)
```

### 3D Goalpost & Crossbar Collisions
- 4 vertical cylindrical posts at `(0 or W, H/2 ± 50)`, radius `4.5`, height `z ≤ 32`.
- 2 horizontal crossbars along `x = 0, W` at `z = 30`, radius `4.8`.
- Reflection along normal `n` and tangent `t`: `v_n' = -v_n * restitution`, `v_t' = v_t * tangentialRetain`, adding glancing spin.

## 2. Shooting Ballistics (`game/shooting.lua`)
- **Low Driven (`mode = "low"`)**: `speed = (415 + 225 * power) * speedMul * shotSpeed`, `vz = 0`.
- **Curved (`mode = "curve"`)**: `speed = (315 + 215 * power) * speedMul * shotSpeed`, `vz = 75 + 125 * power`; launches outward by `0.14 + 0.08 * curveSkill` radians with Magnus `spin = ±(3.2 + 2.4 * curveSkill * weakFootFactor)`.
- **Normal (`mode = "normal"`)**: `speed = (305 + 235 * power) * speedMul * shotSpeed`; flat (`vz = 0`) for `power <= 0.25`, lifting smoothly as `235 * ((power - 0.25) / 0.75)^0.92` up to and above crossbar height.
- **Chip Shot (`mode = "chip"`)**: Horizontal reach is capped at `205 + sht * 7.5` (~212–246 units) so midfield chips fall short. Vertical launch velocity solves `vz = (zGoal + 0.5 * 560 * T²) / T` for `T = clamp(distFly / 195, 0.56, 0.92)`.

## 3. Aerial Intercept Prediction (`BallPhysics.predictDescentTime`)
Players predicting where a cross will reach header height (`z_target = 18`) solve:
```text
z0 + vz * t - 0.5 * 560 * t² = z_target
t = clamp((vz + sqrt(max(0, vz² + 2 * 560 * (z0 - z_target)))) / 560, 0.08, 0.72)
```

## 4. FIFA Law 11 Offside (`game/offside.lua`)
Captured at the exact moment of an open-play kick (`phase == "play"`). Attacking player `q` is offside iff:
1. `q` is strictly in the opponent's half (`q.x > W/2` when attacking right).
2. `q` is strictly ahead of the ball (`q.x > ballX + 1.0`).
3. `q` is strictly ahead of the second-last opponent (`q.x > secondLastDefenderX + 1.0`).

## 5. Match Clock & Stoppage Time (`game/match.lua`)
```text
displayedMinute = floor((elapsedRealSeconds / (2 * realHalfSeconds)) * 90)
stoppageSeconds = stoppageMinutes * (realHalfSeconds / 45)
```
Extra time halves scale proportionally to `etHalf = realHalfSeconds / 3` (15 match minutes each).

## 6. 2.5D Stadium Camera Parallax (`game/stadium25d.lua`)
Upper tiers and roof structures shift subtly opposite to camera pan relative to pitch center, bounded symmetrically so gameplay pitch coordinates and collisions remain 100% 2D-accurate.
