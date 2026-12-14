# Competitions & Game Modes

## 1. World Cup (`game/worldcup.lua`, `game/world_ui.lua`)
- **Sizes**: 32-team (8 groups of 4 → Round of 16 → QF → SF → 3rd Place → Final) or 48-team (12 groups of 4 → Round of 32 → R16 → QF → SF → 3rd Place → Final).
- **Group Stage Rules**: Draws stay draws (+1 point each; Win = 3, Loss = 0). Standings use **FIFA tie-breaking**: Points → Goal Difference → Goals Scored → Head-to-Head Points → H2H GD → H2H GF → Alphabetical.
- **Knockout Rules**: Tied matches automatically play two 15-minute Extra Time halves (`etHalf = half / 3`), followed by a 5-kick alternating **Penalty Shootout** (early termination on unbeatable lead, sudden death if still tied).
- **Non-Blocking Simulation**: Non-user matches simulate via the real `Match` engine in an incremental queue (`prepareSimQueue` / `stepSimQueue`) during post-match celebrations so the game never freezes.
- **Awards & Persistence**: Tracks Golden Boot, Top Assists, full match stats, trophy ceremony (`game/trophy_ui.lua`), and local save/resume.

## 2. World League (`game/league.lua`, `game/league_ui.lua`)
- **Sizes**: Configurable 8, 16, or 20 national teams.
- **Schedule**: Balanced double round-robin (every team plays every opponent once Home and once Away).
- **Play Styles** (selected after kit confirmation):
  - **Player Mode**: User plays every match directly.
  - **Manager Mode**: Both teams are AI-controlled; user watches live with `<< SLOW` / `FWD >>` speed controls (`1X` / `2X` / `4X`) or skips via the same simulation engine.

## 3. Kick-Off (`main.lua`)
- Pick any national team (by continent or random) or club for Home and Away — **mirror matches** (same team vs same team) are supported with automatic Home/Away kit contrast.
- Configurable half length (`2 / 4 / 6` real minutes), difficulty (`Easy / Normal / Pro / World Class`), and draw rule (`Draw Allowed`, `Extra Time + Penalties`, `Direct Penalties`).
- Automatic randomized weather, venue, and stadium per match.

## 4. Training Ground (`game/training.lua`, `game/training_ui.lua`)
- **Tutorial (7 Interactive Lessons)**:
  1. Passing · 2. Shooting · 3. Chip Shot (Swipe Up) · 4. Through Ball · 5. Defending · 6. Free Kicks · 7. Corners.
  - Uses the real `Match` engine, practice cones, pulsing target zones, highlighted touch buttons, genuine action detection, Retry/Skip, replayable lesson list, and local persistence (`training_progress.lua`).
- **Free Roam**: Open practice pitch with frozen match clock, zero tournament/stat side-effects, `RESET BALL` / `RESET POS`, and 7 instant drill presets (`Center Pitch`, `Outside Box`, `Left/Right Free Kick`, `Left/Right Corner`, `Defend Drill`).
