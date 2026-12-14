# PIXEL CUP 8 — agent rules  (also saved as CLAUDE.md)

Arcade pixel football, Lua + LÖVE 11.x. 8 fictional teams, knockout cup, 5-a-side futsal style.
Sprites are generated in code by `engine/` (no art files). Read this file fully before editing.

## Architecture map (who owns what)
| Area | Files | Rule |
|---|---|---|
| Sprite generator | `engine/*` | Pure Lua. Poses are authored once in SIDE view; front/back/left are derived. Frame = 48x48, origin = feet centre. |
| Gameplay | `game/match.lua` | NO `love.*` calls. Must stay headless-testable. Team 1 attacks right (x=W), team 2 left. |
| Live drawing | `game/render.lua` | Players, ball, markers. Draws inside the 426x240 pixel canvas. |
| Stadium | `game/stadium.lua` | Static look only (grass, crowd, boards, goals, lights). Themes = data table. Zero gameplay. |
| Teams / kits | `game/teams.lua`, `engine/presets.lua` | Data only. |
| Cup | `game/bracket.lua` | Pure logic, no love.*. |
| Screens / input / HUD / DEV MODE | `main.lua` | Scenes: boot, title, select, bracket, loading, match, out, champion. |

## Invariants — never break these
1. **The ball is its own entity.** Never bake a ball (or any held prop) into player sprites/animations. Ball = `match.ball` + `drawBall`.
2. Keep the pixel look: draw the world to the low-res canvas, scale by integers, `nearest` filtering, no anti-aliased art.
3. `game/match.lua` and `game/bracket.lua` never call `love.*` (tests run them without LÖVE).
4. 8 teams, 5 players each (GK, 2 DEF, MID, FWD), 4 sprite views (right/left/front/back), football only.
5. Don't rename public APIs (`E.bake`, `actor:draw`, `Match.new`, `Stadium.build`, `Render.drawWorld`) without updating every caller + README.
6. Keep dependencies at zero (pure LÖVE). No binary assets unless asked.

## Verify every change
`lua5.4 tests/run.lua`  → must print only PASS. (Also `luac5.4 -p <file>` for syntax.)
You cannot run the LÖVE window in a headless sandbox: say so, and list what the human should eyeball.

## SCOPE-LOCK MODES  (the human's control lever)
The human starts a task with `MODE: <name>`. Allowed files are in `scopes.conf`.
- Touch **only** the files listed for that mode (+ `tests/`, `docs/`, `README.md`).
- If the request needs an out-of-scope file: STOP, explain which file and why, and ask. Do not "just fix it".
- Before finishing run `tools/scope_check.sh <mode>` and `lua5.4 tests/run.lua`; report both results.
- `MODE: free` (explicitly stated by the human) lifts the lock; invariants still apply.
Modes: stadium, gameplay, teams, sprites, ui, devtools, bracket. Matching skill: `.claude/skills/<mode>/SKILL.md` — read it first.

## DEV MODE (in-game, F1)
Lives in `main.lua` (`devKey`, overlay in `drawHUD`) + `match.devFreezeAI/devDebug`. Must never affect normal play when off.
When adding a debug feature: register it in the F-key table, add a line to the overlay help, document it in the devtools skill.

## Working style
Small diffs. One concern per change. Explain what changed in 3-6 lines, list files touched, list how it was verified, list what's unverified.
