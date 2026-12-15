# Project Structure & Module Ownership

This project follows a **strict, responsibility-driven modular architecture**. Every system has one obvious home, all shared mathematics lives in `src/physics/`, all ball mechanics live in `src/gameplay/ball/`, and AI is split by football scenario under `src/ai/scenarios/`.

## Complete Folder Tree
```text
pixel-football-26/
├── main.lua                                   # LÖVE entry point & scene router
├── conf.lua                                   # LÖVE window & mobile configuration
├── engine/                                    # Procedural 16-bit pixel sprite generator
├── src/
│   ├── physics/                               # Centralized pure-Lua math & physics
│   │   ├── vectors/vector2d.lua               # Vector length, normalize, dot, perpendicular
│   │   ├── distance/distance.lua              # 2D & 3D Euclidean distance
│   │   ├── angles/angles.lua                  # Bearing angles, shortest delta, deg/rad
│   │   ├── interpolation/interpolation.lua    # Clamp & linear interpolation
│   │   ├── trajectories/projectile.lua        # Ballistic landing prediction & Magnus acceleration
│   │   └── collisions/circle_collision.lua    # Circle overlap & elastic velocity reflection
│   │
│   ├── gameplay/                              # Pure-Lua football rules & execution (NO love.*)
│   │   ├── ball/
│   │   │   ├── physics/ball_physics.lua       # 3D ball integration, bounce, spin, posts
│   │   │   ├── passing/
│   │   │   │   ├── pass.lua                   # Ground pass speed & direction
│   │   │   │   └── through_ball.lua           # Through-ball lead-point targeting
│   │   │   └── shooting/
│   │   │       ├── shot.lua                   # Normal, driven & chip shot ballistics
│   │   │       └── curved_shot.lua            # Curved shot spin & Magnus formula
│   │   ├── players/attributes/attributes.lua  # 19 player attributes & role profiles
│   │   ├── match/match.lua                    # Match simulation, clock, players, events
│   │   ├── rules/offside/offside.lua          # FIFA Law 11 offside snapshots & checks
│   │   ├── set_pieces/free_kicks/free_kick.lua# Free-kick setup & direct kick execution
│   │   └── training/                          # Training Ground (pure Lua, drives the real match sim)
│   │       ├── training.lua                   #   session orchestrator (tutorial / game / drill / free)
│   │       ├── lessons.lua                    #   11 lessons: steps, success checks, demos
│   │       ├── skill_games.lua                #   5 scored games, bronze/silver/gold
│   │       ├── drills.lua                     #   attacking / defending / set-piece practice
│   │       ├── scene.lua                      #   pitch setup, parking, opposition levels
│   │       ├── evaluator.lua                  #   match state -> events (shot, pass, won, goal...)
│   │       └── progress.lua                   #   local progress file (training_progress.lua)
│   │
│   ├── ai/                                    # Scenario-based AI (NO gameplay physics)
│   │   ├── core/
│   │   │   ├── ai_manager.lua                 # Identifies match situation -> delegates scenario
│   │   │   └── player_ai.lua                  # Core AI execution loop
│   │   └── scenarios/
│   │       ├── attack/attacking_decisions.lua
│   │       ├── defend/defensive_decisions.lua
│   │       ├── set_pieces/free_kick_ai.lua
│   │       ├── transition/transition_decisions.lua
│   │       └── goalkeeper/goalkeeper_decisions.lua
│   │
│   ├── competitions/                          # bracket.lua, league.lua, worldcup.lua
│   ├── data/                                  # nations.lua, kits.lua, environment.lua
│   ├── input/mobile/                          # touch.lua, touch_preview.lua
│   ├── presentation/
│   │   ├── rendering/render.lua               # World, player & ball rendering
│   │   ├── stadium/                           # stadium.lua, stadium25d.lua
│   │   └── replays/replay.lua                 # Slow-motion replay system
│   ├── ui/                                    # Menus, HUD, competition hubs, broadcast, pixfont
│   ├── audio/                                 # audio_manager, crowd_audio, commentary & worker
│   ├── developer/
│   │   ├── dashboard/                         # dev_mode.lua, dev_state.lua
│   │   ├── scenarios/dev_scenarios.lua        # 14 Match Testing & 5 Set-Piece presets
│   │   ├── inspectors/dev_inspectors.lua      # Player, Ball, AI & Game State inspectors
│   │   └── labs/                              # dev_labs.lua, fk_tester.lua, legacy_lab.lua
│   └── utilities/                             # math_utils.lua (facade), formatting.lua
├── assets/                                    # Audio, brand art, broadcast art, venues
├── tests/                                     # Headless test suites
└── docs/                                      # Beginner-friendly guides
```

## Module Ownership (Acceptance Test Quick Lookup)
| Question | Exact Location |
|---|---|
| Where is ball physics? | `src/physics/ball/ball_physics.lua` |
| Where is the formula for curved shots? | `src/gameplay/ball/shooting/curved_shot.lua` (+ `src/physics/trajectories/projectile.lua`) |
| Where is passing? | `src/gameplay/ball/passing/pass.lua` |
| Where is shooting? | `src/gameplay/ball/shooting.lua` |
| Where is through-ball targeting? | `src/gameplay/ball/passing/through_ball.lua` |
| Where is the offside calculation? | `src/gameplay/rules/offside/offside.lua` |
| Where does attacking AI live? | `src/ai/scenarios/attack/attacking_decisions.lua` |
| Where does defensive AI live? | `src/ai/scenarios/defend/defensive_decisions.lua` |
| Where does free-kick AI live? | `src/ai/scenarios/set_pieces/free_kick_ai.lua` |
| Where is free-kick execution? | `src/gameplay/set_pieces/free_kicks/free_kick.lua` |
| Where is mobile touch input? | `src/input/mobile/touch.lua` |
| Where is stadium rendering? | `src/presentation/stadium/stadium.lua` & `stadium25d.lua` |

## Dependency Direction
```text
Input / AI  --->  Gameplay  --->  Physics (pure math, zero dependencies)
                     |
                     v
            Presentation / UI / Audio (read-only view of gameplay state)
```
- **Physics** never depends on Gameplay, AI, UI, or LÖVE.
- **AI** chooses actions and delegates execution to Gameplay.
- **Presentation & UI** never mutate gameplay physics.
