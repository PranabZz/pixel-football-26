# PIXEL FOOTBALL 26

An international 11-a-side arcade football game built in **pure Lua + LÖVE 11.x** with procedural sprites, 3D ball physics, dynamic tactical AI, 2.5D living stadiums, international World Cup & World League competitions, Training Ground, ElevenLabs broadcast commentary, and native Android touch controls.

## Features
- **Global Competitions**: 32/48-team **World Cup** (group stage, FIFA H2H tie-breakers, knockouts, extra time, penalties, trophy ceremony), 8/16/20-team **World League** (Player Mode & Manager Mode), **Kick-Off** (64+ national teams + clubs, mirror matches allowed), and **Training Ground** (7 interactive Tutorial lessons + open Free Roam).
- **3D Ball & Shooting Physics**: Ground, driven, curved (Magnus sidespin), chip/lob shots, headers, bicycle kicks, 3D goalpost/crossbar reflections, and surface-dependent weather physics.
- **Dynamic Tactical AI**: 5 tactical styles (`Gegenpress`, `Tiki-Taka`, `Counter`, `Park Bus`, `Long Ball`), 12 selectable formations, 4-way rotating attacking plans (crosses/headers, long-range shots, dribbles, pass-pass combinations), and geometric set-piece wall/marking AI.
- **2.5D Broadcast Presentation**: Layered 2.5D stadiums with animated multi-section crowds, 6 weathers, 6 venues, 7 global stadiums, slow-motion goal/foul/close-chance replays, and a vector-source brand identity.
- **Cross-Platform**: Runs natively on macOS, Linux, and Android (APK build script included).

## Tech Stack
- **Language**: Lua 5.1 / LuaJIT (via LÖVE 11.x)
- **Engine**: [LÖVE 11.5](https://love2d.org/) (zero external Lua dependencies)
- **Audio**: Bundled ElevenLabs single-voice expressive commentary (`assets/audio/commentary/`) + multi-layer stadium crowd ambience (`assets/audio/crowd/`)
- **Testing**: Headless pure-Lua test suite (`luajit tests/run.lua` — runs without LÖVE)

## Installation & Running

### Quick Setup (macOS / Linux)
```sh
./setup.sh
```
Or install LÖVE manually:
- **macOS**: `brew install --cask love && brew install luajit`
- **Ubuntu / Debian**: `sudo apt install love luajit`
- **Arch**: `sudo pacman -S love luajit`

### Run on Desktop
Run from the **project root** (where `main.lua` lives):
```sh
love .
```

### Build & Install Android APK
Requires Java, Android SDK (`adb`, `apksigner`, `zipalign`), and a connected device:
```sh
./tools/build_apk.sh
adb install -r pixel-football-26.apk
```

## Project Directory Structure
```text
pixelcup/
├── main.lua                 # LÖVE entry point, scene state machine, input wiring, HUD dispatch
├── conf.lua                 # LÖVE window & mobile configuration
├── engine/                  # Procedural pixel-art sprite generator (zero art files for players)
├── game/
│   ├── match.lua            # Core 11v11 headless match coordinator (NO love.* calls)
│   ├── ball_physics.lua     # 3D ball kinematics, gravity, Magnus curve, drag & goal-frame collisions
│   ├── shooting.lua         # Normal, low driven, curved & chip shot aiming + ballistics
│   ├── offside.lua          # FIFA Law 11 offside line & open-play pass snapshot
│   ├── ai.lua               # Tactical positioning, lane risk, xG shooting & dribble gradients
│   ├── attributes.lua       # Position-based player attributes & shot/pass/aerial profiles
│   ├── worldcup.lua         # 32/48-team World Cup engine, H2H tiebreaks & incremental sim queue
│   ├── league.lua           # 8/16/20-team World League schedule, standings & Player/Manager modes
│   ├── bracket.lua          # Knockout cup bracket logic
│   ├── training.lua         # Training Ground engine (7 interactive Tutorial lessons + Free Roam)
│   ├── touch.lua            # Mobile eFootball touch controls, 5-way Shoot gestures & GK Rush
│   ├── render.lua           # World renderer (pitch, 2.5D stadium, players, ball, confetti, cones)
│   ├── stadium25d.lua       # 2.5D layered stadium architecture, parallax & living crowd
│   ├── hud.lua              # Broadcast scoreboard, pre-match intro, tactical board & match results
│   ├── brand.lua            # On-demand broadcast backdrop loader, cover-crop & vector logos
│   ├── broadcast.lua        # Competition-specific broadcast themes & metadata
│   ├── replay.lua           # Rolling frame buffer for goal, foul & close-chance slow-mo replays
│   ├── audio.lua / crowd.lua / commentary.lua  # Match SFX, 3-bus stadium crowd & commentary
│   └── nations.lua / teams.lua / kits.lua / environment.lua  # Data tables & kit contrast
├── assets/
│   ├── brand/               # Optimized broadcast stadium backdrops, logos & SVG/JPG sources
│   ├── audio/               # Bundled commentary & crowd MP3s
│   └── venues/              # Venue background artwork
├── tests/run.lua            # Comprehensive headless test suite (147+ checks)
├── tools/                   # APK builder, brand logo generator, audio generators, scope checker
└── docs/                    # Detailed architecture, math, AI, input & competition documentation
```

## Detailed Documentation
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — Module ownership, dependency boundaries & invariants
- [docs/GAME_LOOP.md](docs/GAME_LOOP.md) — Initialization, state machine, update/render pipeline & canvas scaling
- [docs/GAMEPLAY_MATH.md](docs/GAMEPLAY_MATH.md) — Ball physics, trajectories, Magnus spin, offside, xG & clock math
- [docs/AI_SYSTEM.md](docs/AI_SYSTEM.md) — Tactical positioning, 5 styles, 4-way attacking plans & set-piece AI
- [docs/INPUT_SYSTEM.md](docs/INPUT_SYSTEM.md) — Keyboard, mobile touch, 5-way Shoot swipes & shared input contract
- [docs/COMPETITIONS.md](docs/COMPETITIONS.md) — World Cup, World League, Kick-Off & Training Ground rules

## How to Extend the Game
- **Add a Gameplay Feature**: Implement pure simulation logic inside `game/` (no `love.*` calls) so it remains headless-testable, wire inputs through the shared `input` table in `main.lua`, and add a regression test in `tests/run.lua`.
- **Add a UI Screen**: Create a dedicated `game/<feature>_ui.lua` module using `Pix` and `MenuUI.button` (so mobile touch works automatically), register the module on the `M` table in `main.lua` (respecting LuaJIT's 60-upvalue limit), and add a scene branch in `love.draw` / `love.keypressed`.
- **Add Visual or Audio Assets**: Place runtime backdrops/logos in `assets/brand/` and register them in `game/brand.lua` (which loads on-demand and releases unused textures). Place audio clips in `assets/audio/` and register in `game/audio.lua`, `game/crowd.lua`, or `game/commentary.lua`.

## Running Tests
```sh
luajit tests/run.lua
```
Check LuaJIT bytecode & upvalue limits for any file:
```sh
luajit -bl game/match.lua > /dev/null
```
