# Arcade powers — design and status

Powers are **World Cup only** (decided 2026-12-15). They appear once the saved tournament has more than 10 user goals (`WC:powersUnlocked`).
Kick-Off, World League and Training never get powers.

## Where things live

| Responsibility | File |
|---|---|
| Definitions: names, categories, unlocks, cooldowns, uses, level curves, XP rules, AI tuning | `src/gameplay/abilities/powers/catalog.lua` |
| Account level, power XP and levels 1–10, unlocks, loadout validation, AI loadouts | `src/gameplay/abilities/powers/progression.lua` (pure, no I/O) |
| In-match state and the single activation path `match:usePower(team, id)` | `src/gameplay/abilities/powers/power_runtime.lua` (Match mixin) |
| One effect per power: `blocked` / `activate` / `resolve` | `src/gameplay/abilities/powers/effects/<id>.lua` |
| AI: which power and when (decision only) | `src/ai/decisions/powers.lua`, ticked by `M:aiPowers` in `src/ai/controllers/match_ai.lua` |
| Save file (`power_profile.lua`, keeps a `.bak`, sandboxed load) | `src/data/power_profile.lua`, `src/data/save_file.lua` |
| World Cup wiring (loadouts in, progression out) | `main.lua` `M.wcPowers`, `M.recordWorldCupPowers` |
| Tests | `tests/powers.lua` |

## Rules

- **One execution path.** Human input and AI both call `match:usePower`, so both get the same checks: phase, cooldown, uses, the power's own conditions and "one live power per team". AI never applies an effect itself.
- **Data, not code.** Every tunable number lives in `catalog.lua`, and unlock requirements are data (`starter`, `powerLevel`, `accountLevel`, `stat`).
- **No fake powers.** A power can be equipped only if it has `implemented = true` and an effect module; a test checks the two lists match. The other 19 powers are listed as "in development".
- **XP comes from outcomes.** Activating a power alone earns 0 XP, and each power's XP is capped per match (`POWER_XP_MATCH_CAP`). Each World Cup fixture counts once (key = user, stage, group day and both team ids).
- **Difficulty means better decisions, not stronger powers.** It changes how often the AI thinks, its chance threshold, its mistake rate and whether it saves its last use. AI levels come from difficulty (easy 1–3, normal 3–5, pro 5–7, world class 7–10) and are seeded per opponent, so they are fixed for the match. Personality (from the nation's tactic) only changes preference weights.
- **Normalisation.** `progression.matchLoadout(profile, true)` and `aiLoadout(..., true)` put every power at `NORMALISED_LEVEL` without touching the save. No UI exposes this yet.

## Power Shot (complete vertical slice)

- **Needs:** possession by an outfield player, 5 team passes since the team last used a power, and the goal within 420 px. It has 2 uses and a 45 s cooldown.
- **Effect:** a real ball, aimed just inside the far post away from the keeper. Level scales pace (420→640 px/s) and narrows aim spread (0.07→0.04 rad). The arc is capped near bar height, so it is a driven shot, never a dipping lob.
- **Normal rules still apply:** it uses the goal frame, defender blocks and keeper saves. Unlike the old one-use Power Shot, it never forces a goal.
- **Outcome logged:** `goal` (30 XP), `onTarget` = keeper stopped it (12 XP), `blocked` (4 XP), `missed` (0 XP).
- **Measured** (`tests/powers.lua`, 60 shots each, 320 px, keeper set): level 1 scores about 50%, level 10 about 72%. In AI-vs-AI soak matches the AI uses it about once per match.
- **Human controls:** pick POWER SHOT in the World Cup power picker. The existing ability button (F / touch power button) and its cinematic then go through `usePower`.

## Known gaps

- **Remaining powers:** the other 19 have data only (no effects). Spinner Shot and Freezer remain the old one-use picker abilities until they are rebuilt as Phantom Curve and Freeze Field. Freezer still freezes the keeper.
- **Missing stat sources:** progression counts matches, wins, goals, completed passes, saves, tackles, 3-goal matches and comeback wins. Curved or outside-the-box goals, skill moves, dribbles, aerial, physical and team-play stats are not recorded yet, so those unlocks can't complete yet. That only matters once those powers exist.
- **UI:** there is no Power Lab, Progression or Profile screen yet. There is no three-slot loadout screen or three-button HUD, no pre-match view of the AI loadout, and no level-up notification (`comp.powerReport` holds the last report).
- **Keeper blind band (pre-existing):** a shot passing 7.5–14 px from a keeper who doesn't dive goes in. This affects all shots. It is not fixed here, because fixing it would change gameplay everywhere.
