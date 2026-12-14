# Gameplay Systems

Every core football mechanic lives in `src/gameplay/` as pure Lua.

## Match Simulation (`src/gameplay/match.lua`)
- Owns the 22 players (11v11), the ball (`match.ball`), score, clock, halves, fouls, cards, substitutions, and set pieces.
- Team 1 attacks right (`x = Match.W`); Team 2 attacks left (`x = 0`). At halftime, attack directions swap.

## Ball Physics (`src/gameplay/ball_physics.lua`)
- Tracks 3D position `(x, y, z)`, velocity `(vx, vy, vz)`, and spin.
- Applies gravity while airborne, Magnus lateral curve from spin, surface-dependent rolling friction (rain skids more than snow), and 3D cylindrical goalpost/crossbar reflections.

## Shooting (`src/gameplay/shooting.lua`)
- Computes launch speed, elevation (`vz`), and spin for:
  - **Normal Shot**: balanced power and lift.
  - **Low Driven Shot**: high horizontal speed, minimal lift.
  - **Curved Shot**: lateral spin that bends around walls and keepers.
  - **Chip Shot**: high vertical lift (`vz`) with backspin to clear an advancing keeper.

## Offside (`src/gameplay/offside.lua`)
- Implements FIFA Law 11: snapshots attacker positions at the exact moment a teammate kicks the ball in open play, comparing against both the ball and the second-last defender.

## Player Attributes (`src/gameplay/attributes.lua`)
- Defines 19 individual attributes (pace, acceleration, finishing, shot power, short/long passing, tackling, interceptions, heading, jumping, strength, curve, etc.) tailored by role (`GK`, `DEF`, `MID`, `FWD`).
