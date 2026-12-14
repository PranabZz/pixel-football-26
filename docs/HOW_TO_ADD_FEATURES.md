# How to Add Features

Follow these patterns to keep the codebase clean, modular, and testable.

## Adding a New Gameplay Mechanic
1. Implement pure-Lua logic inside `src/gameplay/` (never call `love.*` here).
2. Use shared helpers from `src/utilities/math_utils.lua` instead of duplicating math.
3. Wire any visual effects into `src/presentation/render.lua` and sound events into `src/audio/audio_manager.lua`.
4. Add a headless test case in `tests/run.lua` and run `lua5.4 tests/run.lua`.

## Adding a New Developer Mode Scenario
1. Add an entry to `DevScenarios.PRESETS` in `src/developer/dev_scenarios.lua`.
2. Handle its `presetId` inside `DevScenarios.startScenario(presetId, config)`.
3. It will automatically appear as a button in **Section 1: Match Testing**.

## Adding a New Team or Nation
- Club teams live in `src/data/teams.lua`.
- National teams (64 countries) live in `src/data/nations.lua`.
- Kit clash rules live in `src/data/kits.lua`.

## Adding a New Stadium or Weather
- Add data presets to `src/data/environment.lua`.
- Add visual rendering to `src/presentation/stadium.lua` or `src/presentation/stadium25d.lua`.
- Preview it immediately in **Developer Mode -> Section 7: Stadium & Presentation**.
