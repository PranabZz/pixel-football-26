# Architecture audit (Phase 1)

Snapshot taken before the refactor. Baseline: `luajit tests/run.lua` = 248 PASS, behaviour fingerprint
(`luajit tools/arch/fingerprint.lua`) = `8a594468`. 118 Lua files, 36k lines.

## What is already sound (kept)

- Layer folders exist: `engine/` (sprite generator), `src/gameplay`, `src/ai`, `src/physics`, `src/presentation`,
  `src/ui`, `src/input`, `src/data`, `src/competitions`, `src/audio`, `src/developer`.
- Headless rule holds: match, AI, competitions, data and attribute modules never call `love.*`
  (the test suite runs them without LÖVE).
- Attributes become numbers in one place (`attributes.lua`); the player DB sits behind `store.lua`.
- No load-time require cycles in gameplay / AI / physics / data.

## Problems found

| # | Problem | Evidence | Fix |
|---|---|---|---|
| 1 | **God file** | `src/gameplay/match/match.lua` = 4,780 lines, ~150 functions: tactics, discipline, subs, abilities, passing/shooting/heading, tackles, restarts, set pieces, AI brain, player movement, ball + goal physics, shoot-out, clock. | Split by responsibility into modules that install methods on the same `Match` class (public API unchanged). |
| 2 | **AI inside gameplay** | `M:ai`, `M:aiKeeper`, `M:anchor`, `passReceiver`, `passInterceptPoint` (~400 lines) live in `match.lua`. | Move to `src/ai/match/`. |
| 3 | **AI file too large** | `src/ai/core/player_ai.lua` = 1,382 lines: positioning, passing, shooting, set pieces, pressing in one file. | Split into `src/ai/decisions/*` behind the same `AI.*` API. |
| 4 | **Fake architecture (dead code that looks real)** | `src/ai/core/ai_manager.lua` + 5 `src/ai/scenarios/*` files, `src/gameplay/ball/passing/*`, `src/gameplay/set_pieces/free_kicks/free_kick.lua`, `src/gameplay/ball/shooting/curved_shot.lua`, `src/physics/collisions/circle_collision.lua`: nothing in the game calls them; real logic is elsewhere. A reader edits the wrong file. | Delete (only dev inspectors / docs reference them). |
| 5 | **Ball physics filed under gameplay** | `src/gameplay/ball/physics/ball_physics.lua` (gravity, drag, Magnus curve, bounce) while `src/physics/` holds tiny helpers. | Move to `src/physics/ball/`. |
| 6 | **Duplicated maths helpers** | `clamp/len/norm/dist` re-declared locally in 15 files; `clamp` also exists in `math_utils` and `interpolation`. | One `src/physics/vectors/vec.lua`-style source; files import it. |
| 7 | **UI toolkit tangle** | runtime cycles `kit ↔ menu_ui`, `pixfont → kit`, `menu_ui → touch → pixfont`. The UI toolkit is named `kit.lua`, colliding with football kits (`src/data/kits.lua`). | Move toolkit to `src/ui/components/`, rename `kit.lua` → `widgets.lua`, break the cycles. |
| 8 | **Input draws UI** | `src/input/mobile/touch.lua` (588 lines) reads touches AND draws the on-screen pad. | Split the drawing into `src/ui/hud/touch_controls_view.lua`. |
| 9 | **Flat UI folder** | 17 screens + toolkit mixed in `src/ui/`. | `src/ui/components`, `src/ui/screens`, `src/ui/hud`, `src/ui/pause` (exists). |
| 10 | **`main.lua` = app + flow + input + draw** | 2,060 lines; `love.draw` sits at the 60-upvalue limit. | Pre-match flow, scene drawing and input routing out into `src/app/`. Done incrementally. |
| 11 | **Docs drift** | 17 docs, several describe the dead scenario modules as the real AI. | Rewrite the required set; delete stale ones. |
| 12 | **No architecture guard** | Nothing stops new cycles or a `src/physics → src/ai` import. | `tools/arch/check_deps.lua`, run by the test suite. |

## Dependency direction (target)

```
main.lua / src/app        (lifecycle, scenes, flow)
   │
   ├─ src/ui ── reads ──► gameplay state, calls match / competition APIs
   ├─ src/input ─────────► produces input commands (input.mx, passPressed, skillDir…)
   ├─ src/presentation ──► draws match state (never writes it)
   ├─ src/competitions ──► configures matches, owns progression
   │
   └─ src/gameplay (Match + players/ball/rules/tactics/abilities)
         ├─ src/ai       (decides; calls Match action methods only)
         ├─ src/physics  (pure maths; imports nothing above it)
         └─ src/data     (definitions + persistence API)
src/utilities, src/physics: no imports from higher layers.
```

## Plan (incremental, fingerprint checked after every step)

1. Guard rails: fingerprint + dependency checker in the suite.
2. Delete the dead facade modules (#4).
3. Split `match.lua` (#1, #2).
4. Split `player_ai.lua` (#3).
5. Physics: move ball physics, central maths helpers (#5, #6).
6. UI: components / screens / hud, cycle fixes, touch view split (#7, #8, #9).
7. `main.lua`: extract pre-match flow and screen drawing (#10).
8. Docs + agent files (#11).
