# How the Game Works

This guide traces how data flows through the game every frame.

## 1. The Main Loop (`main.lua`)
LÖVE calls three core callbacks on `main.lua`:
1. `love.load()` — Loads fonts, audio, brand assets, and initializes the title scene.
2. `love.update(dt)` — Reads input, steps the active scene (e.g., `Match.update(match, dt, input)`), updates audio, crowd, and replays.
3. `love.draw()` — Renders the world onto a crisp **426x240** pixel canvas using nearest-neighbor scaling, then draws the HUD or Developer Mode overlay.

## 2. Example Flow: Player Presses Shoot
```text
Player presses A (or Shoot gesture)
  -> Input layer (main.lua / src/input/touch.lua) records the shoot action & charge
  -> Match system (src/gameplay/match.lua) validates possession & player stance
  -> Shooting system (src/gameplay/shooting.lua) computes velocity (vx, vy, vz) & spin
  -> Ball physics (src/gameplay/ball_physics.lua) integrates 3D motion, gravity & Magnus curl
  -> Collision checks test goalposts, crossbar, goalkeeper & goal line
  -> Presentation (src/presentation/render.lua) draws the ball, shadow & net ripple
  -> Audio (src/audio/audio_manager.lua) plays kick/net/crowd reactions
```

## 3. Scene State Machine
`main.lua` routes between scenes cleanly:
`boot` -> `title` -> `select` / `league` / `worldcup` / `training` -> `loading` -> `match` -> `out` / `champion` (or `devlab` when Developer Mode is active).
