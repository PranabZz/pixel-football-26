# Troubleshooting

## `module 'game.xxx' not found`
All modules were moved from `game/` into `src/`. Update any old `require("game.xxx")` to the new path:
- `src.gameplay.*` (match, ball_physics, shooting, offside, attributes, training)
- `src.ai.player_ai`
- `src.competitions.*` (bracket, league, worldcup)
- `src.data.*` (teams, nations, kits, environment)
- `src.input.*` (touch, touch_preview)
- `src.ui.*` (hud, menu_ui, league_ui, world_ui, env_ui, training_ui, trophy_ui, broadcast, brand, pixfont)
- `src.presentation.*` (render, stadium, stadium25d, replay)
- `src.audio.*` (audio_manager, crowd_audio, commentary, commentary_worker)
- `src.developer.*` (dev_mode, dev_state, dev_scenarios, dev_inspectors, dev_labs, fk_tester, legacy_lab)
- `src.utilities.*` (math_utils, formatting)

## Developer Mode Won't Open
- Check that `DevState.releaseBuild` is `false` in `src/developer/dev_state.lua`.
- Press `F10` in-game or launch with `love . --dev`.

## Headless Tests Fail with `attempt to index global 'love'`
- A gameplay, AI, or competition module accidentally called a `love.*` API without guarding `if love then ... end`.
- Keep `src/gameplay/`, `src/ai/`, `src/competitions/`, and `src/utilities/` 100% pure Lua.

## Syntax Errors After Editing
Run a quick syntax check across the entire project:
```bash
find main.lua src engine tests -name '*.lua' -exec luac5.4 -p {} +
```
