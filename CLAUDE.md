# PIXEL CUP 8 — agent rules  (identical copy kept in AGENTS.md)

Arcade pixel football, Lua + LÖVE 11.x. 64 national teams (no domestic clubs/leagues), 16-player squads,
11-a-side matches (3 substitutions). Modes: Kick-Off (friendlies), World Cup, World League, Training Ground.
Sprites are generated in code by `engine/` (no sprite art files). Read this file fully before editing.

## Architecture map (who owns what)
| Area | Files | Rule |
|---|---|---|
| Sprite generator | `engine/*` | Pure Lua. Poses authored once in SIDE view; front/back/left derived. Frame = 48x48, origin = feet centre. |
| Match simulation | `src/gameplay/match/match.lua` | NO `love.*`. Headless-testable. Team 1 attacks right (x=W), team 2 left. |
| Ball / shooting / rules | `src/gameplay/ball/**`, `src/gameplay/rules/**`, `src/physics/**` | Pure Lua, shared by human + AI. |
| Attribute formulas | `src/gameplay/players/attributes/attributes.lua` | The ONLY place attributes become gameplay numbers (shot/pass error, tackle reach, keeper reactions, headers, movement). |
| Attribute list & profiles | `src/gameplay/players/attributes/catalog.lua` | Attribute keys/labels/groups, overall rating, strengths/weaknesses, playing style. |
| Seed generator | `src/gameplay/players/attributes/archetypes.lua` | Player archetypes; used only when seeding the database. |
| Player database | `src/data/db/store.lua` (API), `lua_backend.lua` (file format), `seed.lua` | Pure Lua, no `love.*` (file access is injected). |
| Team ratings | `src/data/ratings.lua` | Computed from players; never typed in. |
| Team identity / kits | `src/data/nations.lua`, `src/data/kits.lua`, `engine/presets.lua` | Data only: names, shirt numbers, kits, flags, tactic, `tier` (seed input). No attributes. |
| AI | `src/ai/core/player_ai.lua`, `src/ai/core/strengths.lua`, `src/ai/scenarios/**` | Reads `p.attrs`, never the database. Uses the same execution functions as human players. |
| Competitions | `src/competitions/*.lua` | Pure logic, no `love.*`. |
| Power-up unlock | `src/competitions/worldcup.lua` (`WC:userGoals`, `WC:powersUnlocked`) | Powers exist in the World Cup (once the saved tournament shows > 10 user goals, counted from fixtures), Club Career and Kick-Off (no power XP); each team has 3 specialists (attack/midfield/defence, Power Lab). Regional PvP not built yet. World League never offers them. |
| Club Career | `src/career/` (`config.lua` = every career number + fictional AI clubs, `clubs.lua` club record -> match team, `career.lua` seasons, 2 divisions, promotion/relegation, save), `src/ui/career_ui.lua`, `src/ui/club_badge.lua` | Pure Lua, no `love.*`. Clubs are fictional (ids 2001+), never nations; a club team has the nation team shape so `Match.new` is unchanged. Divisions are `League`s with `tiebreak = "goals"`. Saves to `career_save.lua` via `save_file.lua`, never the player DB. |
| Power system (specialists, levels, AI) | `src/gameplay/abilities/powers/` (`catalog.lua` = every power number + `SPECIALISTS` thresholds/inputs + per-power `roles`, `specialists.lua` = assignment rules, `progression.lua`, `power_runtime.lua`, `effects/<id>.lua`), `src/data/power_profile.lua` + `src/data/save_file.lua`, `src/ai/decisions/powers.lua`; design in `docs/POWERS.md` | World Cup, Club Career, Kick-Off. One specialist per role carries one power, charged only by real events (shots on target / pass streak / clean tackles, each counted once); only that player can use it. Human and AI both go through `match:usePower(team, role)` (one validation + execution path); AI only decides. Assignments save by stable player id. A power is equippable only with `implemented = true` AND an effect module (test-checked). Progression saves to `power_profile.lua`, never the player DB. |
| Power-up cinematics | `src/presentation/cinematics/power_cinematic.lua` | Presentation only: holds the sim (no `match:update`) until the strike, then calls the real `match:activateAbility()`. `match:abilityBlocked()` decides if it may start. |
| Broadcast pacing / camera director | `src/gameplay/match/pacing.lua` (every dead-ball window + presentation duration), `src/presentation/broadcast/director.lua` (camera states: foul reaction, referee beat, shot anticipation, ball tracking, keeper action, outcome holds; power-shot live slow motion) | Director only reads the match and returns a camera target + time scale; never changes ball, players or outcome. Fouls go through the out-of-play window (`cause = "foul"`): reaction -> referee/card -> replay -> set piece. PvP and manager mode run at time scale 1. |
| Live drawing / stadium | `src/presentation/rendering/render.lua`, `src/presentation/stadium/*` (`stadium_art.lua` = layered art), `tools/generate_stadium_art.py` → `assets/stadiums/` | Stadium = look only, never gameplay; lighting/crowd detail = presentation settings in `environment.lua`. |
| Training Ground | `src/gameplay/training/*` (`training.lua` session, `lessons.lua`, `skill_games.lua`, `drills.lua`, `scene.lua`, `evaluator.lua`, `progress.lua`), `src/ui/training_ui.lua` | Pure Lua, no `love.*` (progress file access guarded). Drives the real `match:update` with player input; lessons pass only on detected events (`evaluator.lua`). Never touches the player DB, attributes or competitions; progress lives in `training_progress.lua`. |
| Pre-match setup | `src/ui/team_selection.lua` (pure pick/confirm rules), `src/ui/team_select_ui.lua`, `src/ui/kit_select_ui.lua` + `src/data/kits.lua` (`K.third`, `K.conflicts`), `src/ui/env_ui.lua`, `src/competitions/match_format.lua` | One tap picks a team for the active side; CONFIRM only with both. Kit previews use the match's own sprite bake. Setup preview = the real `Stadium.build` (or the layered art). Match rules per mode come only from `match_format.lua`. |
| Menu presentation | `src/ui/scene.lua` (one animated pixel world per mode: static layer baked once to a canvas + cheap animated layers), `src/ui/transition.lua` (pixel-block wipe on every screen change), `src/ui/components.lua` (staggered entrance, angled title banner, glass panels, ball cursor), `src/ui/title_ui.lua` | Presentation only; never reads or changes gameplay. Screens pick a scene with `UI.background(kind, accent)`. Body text is sentence case (lowercase glyphs in `pixfont.lua`); titles/labels stay upper case. |
| UI screens | `main.lua` (scenes, input), `src/ui/*` | Menus, HUD, squad + player profile (`src/ui/squad_ui.lua`). |
| Pause menu / subs / red cards | `src/ui/pause/*` (`pause_menu.lua` + one panel per section), `src/presentation/cinematics/match_moments.lua`, `src/ai/core/subs_ai.lua` | Panels only call match APIs (`applyFormation`, `setShapePos`/`resetShape`, `setTacticMod`, `requestSubstitution`, `swapSlots`). Subs/red cards change the match at once; `match_moments` only presents them (holds the sim like the power cinematic). Dismissed players: filter with `not p.dismissed` or loop `match:onPitch()`. |
| Skill moves | `src/gameplay/players/skills/skill_moves.lua` (moves, validation, ball anchor, defender wrong-footing), `src/input/skill_input.lua` (double-tap / flick / direction detection, settings in `skill_input.lua`), `Attr.skillMove` / `Attr.readSkill`, poses `skill_*` in `engine/poses.lua` | Every device sends `input.skillDir = {x, y}`; only `match.lua` turns it into a move (`Skills.choose` = direction-weighted random pick filtered by space/skill/repeat, then `Skills.start`). Moves steer velocity + the owned-ball anchor; never set positions. |
| Touch controls | `src/input/mobile/touch.lua` (input + settings, `touch_settings.lua` in the save folder), `touch_preview.lua` (settings screen + inspector) | Desktop keys never go through here. |
| Developer Mode | `main.lua` (F1 overlay), `src/developer/**` (F10 lab) | Must never affect normal play when off. |

## Player database (source of truth for players)
- Stored as `players_db.lua` in LÖVE's save folder (pure-Lua backend, not SQLite). Format lives only in `lua_backend.lua`; a SQLite backend could replace it behind the same `store.lua` API.
- `main.lua` calls `Roster.boot(loveFs)` at startup; tests call `Roster.boot()` (in memory). `store:attach(teams)` gives every team `team.squad` (cached copies) and `team.ratings` / `team.rating`.
- Player id = `teamId * 100 + squadSlot` (stable; reseeding never duplicates). Schema changes = add a migration in `store.lua`, never edit a shipped one. New attribute = add it to `catalog.lua` (missing columns are filled with 50).
- Developer edits go to `players_db_dev.lua` (`Store.DEV_FILE`), never the main file.
- No SQL/store calls from gameplay, AI, physics or rendering. Change attributes through `store:updateAttr`, not by editing team tables.

## Invariants — never break these
1. **The ball is its own entity.** Never bake a ball (or any held prop) into player sprites/animations. Ball = `match.ball` + `drawBall`.
2. Keep the pixel look: draw to the low-res canvas, scale by integers, `nearest` filtering, no anti-aliased art.
3. `match.lua`, `src/competitions/*`, `src/data/db/*` and attribute/AI modules never call `love.*` (tests run them without LÖVE).
4. 64 nations (no real domestic clubs or leagues; the only clubs are the fictional Club Career clubs in `src/career/`), 16-player squads (XI + 5 subs), individual attributes for every player, 4 sprite views (right/left/front/back), football only.
5. Attributes are numbers 1..99 (weakFoot 1..5). Team strength must come from player data, never from a hidden multiplier.
6. Don't rename public APIs (`E.bake`, `actor:draw`, `Match.new`, `Stadium.build`, `Render.drawWorld`, `Store.open`, `store:getSquad/getPlayer/updateAttr`) without updating every caller + docs.
7. Zero dependencies (pure LÖVE). No new binary assets unless asked.

## Verify every change
`luajit tests/run.lua` → must print only PASS (exit 0). Lua 5.4 is not installed on this machine; the suite also runs under `lua5.4` where available. Syntax only: `luajit -bl <file> >/dev/null`.
Behaviour tests for attributes live in `tests/attributes_db.lua` and compare players over many trials.
You cannot see the LÖVE window from a headless run: say so, and list what the human should eyeball.

## SCOPE-LOCK MODES  (the human's control lever)
The human starts a task with `MODE: <name>`. Allowed files are in `scopes.conf`.
- Touch **only** the files listed for that mode (+ `tests/`, `docs/`, `README.md`).
- If the request needs an out-of-scope file: STOP, explain which file and why, and ask. Do not "just fix it".
- Before finishing run `tools/scope_check.sh <mode>` and `luajit tests/run.lua`; report both results.
- `MODE: free` (explicitly stated by the human) lifts the lock; invariants still apply.
Modes: stadium, gameplay, ai, teams, players, sprites, ui, devtools, bracket, free. Matching skill (where one exists): `.claude/skills/<mode>/SKILL.md` — read it first.

## DEV MODE (in-game F1 overlay, F10 developer lab)
F1 lives in `main.lua` (`devKey`, overlay in `drawHUD`) + `match.devFreezeAI/devDebug`; F10 opens `src/developer/dashboard/dev_mode.lua`. Must never affect normal play when off.
When adding a debug feature: register it in the F-key table, add a line to the overlay help, document it in the devtools skill.

## Working style
Small diffs. One concern per change. Explain what changed in 3-6 lines, list files touched, list how it was verified, list what's unverified.
