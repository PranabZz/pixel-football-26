# Architecture Overview

PIXEL FOOTBALL 26 separates **headless simulation**, **rendering**, **UI/presentation**, and **platform input** so gameplay logic can be verified rapidly without opening a LÖVE window.

## Core Design Invariants
1. **Headless Simulation**: `game/match.lua`, `game/ball_physics.lua`, `game/shooting.lua`, `game/offside.lua`, `game/ai.lua`, `game/attributes.lua`, `game/worldcup.lua`, `game/league.lua`, `game/bracket.lua`, and `game/training.lua` never require `love.*` at runtime.
2. **Ball Independence**: The football is always its own entity (`match.ball` + `Render.drawBall`), never baked into player sprites.
3. **Zero External Dependencies**: Pure Lua + LÖVE 11.x.
4. **LuaJIT Upvalue Discipline**: `main.lua` groups optional/feature modules inside a single `M = { ... }` table so the file stays well below LuaJIT's 60-upvalue-per-function limit.
5. **On-Demand High-Res Texture Memory**: `game/brand.lua` keeps at most one high-resolution stadium backdrop in GPU memory at a time, releasing the previous texture before loading the next.

## Module Ownership Map

| Layer | Modules | Responsibility |
|---|---|---|
| **Core Simulation** | `game/match.lua`, `game/ball_physics.lua`, `game/shooting.lua`, `game/offside.lua`, `game/ai.lua`, `game/attributes.lua` | 11v11 physics, movement, passing, shooting, offside, fouls, cards, set pieces, shootouts, AI |
| **Competitions** | `game/worldcup.lua`, `game/league.lua`, `game/bracket.lua`, `game/training.lua` | Tournament brackets, group standings, FIFA H2H tiebreaks, schedules, persistence, Training Ground |
| **Data** | `game/nations.lua`, `game/teams.lua`, `game/kits.lua`, `game/environment.lua` | 64+ national teams, clubs, automatic kit contrast, 6 weathers, 6 venues, 7 global stadiums |
| **World Rendering** | `game/render.lua`, `game/stadium.lua`, `game/stadium25d.lua`, `engine/*` | Procedural pixel sprites, 2.5D layered stadiums, animated crowds, weather FX, confetti, training cones |
| **Presentation & UI** | `game/hud.lua`, `game/brand.lua`, `game/broadcast.lua`, `game/menu_ui.lua`, `game/world_ui.lua`, `game/league_ui.lua`, `game/training_ui.lua`, `game/trophy_ui.lua`, `game/pixfont.lua` | Broadcast overlays, vector logos, cover-cropped backdrops, mobile-first touch menus |
| **Input & Replays** | `game/touch.lua`, `game/touch_preview.lua`, `game/replay.lua` | Virtual joystick, contextual Shoot gestures, GK Rush, rolling replay buffer |
| **Audio** | `game/audio.lua`, `game/crowd.lua`, `game/commentary.lua` | Match SFX/whistles, 3-bus stadium crowd engine, single-voice ElevenLabs commentary |
| **Shell** | `main.lua`, `dev/init.lua` | Scene state machine, LÖVE callbacks, Dev Mode (`F1`), Free Kick Position Tester |

## Data Flow
```text
Keyboard / Touch (main.lua + game/touch.lua)
        │  normalized `input` table
        ▼
Match Simulation (game/match.lua -> shooting.lua, ball_physics.lua, offside.lua, ai.lua)
        │  read-only match state + audioEvents queue
        ├──► World Renderer (game/render.lua -> stadium25d.lua, engine/)
        ├──► Broadcast HUD (game/hud.lua -> brand.lua, broadcast.lua)
        ├──► Replay Buffer (game/replay.lua)
        └──► Audio & Commentary (game/audio.lua, crowd.lua, commentary.lua)
```
Rendering and UI modules treat `match` as read-only and never mutate ball physics or match rules.
