# Developer Mode Guide

Developer Mode (`src/developer/`) is an isolated, professional in-game toolkit for testing and debugging football mechanics without playing full matches.

## How to Open Developer Mode
- Launch directly: `love . --dev`
- Toggle in-game: press **`F10`** (press **`ESC`** or **`F10`** to exit).
- **Safety**: Disabled by default. Setting `DevState.releaseBuild = true` in `src/developer/dev_state.lua` blocks activation in release builds. All scenarios set `match.isDevScenario = true` and never touch tournament standings or permanent player data.

## Navigation
- **Desktop**: Persistent left sidebar (or keys `1`-`9`, `0`, `-`, `Tab`).
- **Mobile**: Touch-friendly top bar with a collapsible **SECTIONS** drawer.
- **Global Reset**: Click **Reset Test Environment** in the top-right to restore all overrides, physics defaults, and presentation settings.

## The 11 Dashboard Sections
1. **Match Testing**: Launch 14 real match presets (Normal Kickoff, Attacking Opponent Half, One-on-One vs GK, Defending, Penalty, Central/Left/Right Free Kick, Left/Right Corner, Goal Kick, Throw-In, Extra Time, Penalty Shootout).
2. **Player Inspector**: Select any player, inspect live coordinates/velocity/stamina/AI state, apply temporary attribute tweaks, and click **Reset Player** or **Reset All Attrs**.
3. **Ball Physics Lab**: View live 3D ball telemetry & predicted landing point, adjust physics parameters, and trigger 8 real kicks (Normal Shot, Chip Shot, Low Driven, Curved Shot, Lob Pass, Through Ball, Header, Bicycle Kick).
4. **AI Debugger**: Inspect any AI player's state, target, decision scores (`shoot`, `pass`, `clear`), and plain-English reasoning. Pause/Resume AI, Force Action, Change Role, or Reset AI State.
5. **Set-Piece Lab**: Place and test Free Kicks, Corners, Goal Kicks, Throw-Ins, and Penalties using the exact real match setup.
6. **Training & Gameplay**: Run live training drills and gameplay experiments.
7. **Stadium & Presentation**: Preview stadiums, weather, time of day, lighting, crowd density, goal reactions, confetti, replay cameras, and broadcast intros.
8. **Audio Testing**: Trigger individual whistles, goal net, crowd cheers/boos, goal reactions, and commentary clips with category volume controls.
9. **Performance Monitor**: Lightweight 10 Hz sampler with rolling FPS graph, frame/update/render time, Lua memory, active players, particles, sounds, and loaded textures.
10. **Game State Inspector**: Live match phase, clock, half, score, set-piece state, weather, stadium, and isolation status.
11. **Settings & Reset**: Configure debug overlays and reset the entire test environment.
