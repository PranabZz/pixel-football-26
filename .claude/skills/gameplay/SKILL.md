---
name: gameplay
description: Change football rules, ball physics, AI behaviour, difficulty, controls feel in PIXEL CUP 8. Scope-locked to game/match.lua.
---
# Gameplay skill  (MODE: gameplay)
**Allowed files:** `game/match.lua`, `tests/`, `docs/`.

## Map of game/match.lua
constants (W,H,GOAL_*, FORM) → `M.new` → helpers (passTo/shootBall/startSlide/tackle) → AI (`ai`, `aiKeeper`, `anchor`) →
`updatePlayer` (state machine: idle/run/kick/slide/dive/stun/cele/sad) → `updateBall` (physics, keeper saves, goals) →
`update` (phases: kickoff/play/goal/break/over, periods 1,2,3=golden goal).

## Rules of the file
- No `love.*` calls ever. Randomness via `math.random`.
- Team 1 = human, attacks +x. Mirror logic for team 2 using `atk = (team==1) and 1 or -1`.
- Frame-rate independent: always multiply by `dt`.
- Balance knobs: AI shoot rate (in `M:ai`), keeper catch thresholds (`updateBall`), pass/shot speeds, `spd = 84 + 4*rating`.
  Target ≈ 3–6 goals per 2-minute match; check with `lua5.4 tests/run.lua` (prints avg).
- New player state ⇒ also add its animation mapping in `render.lua` `animOf` — that file is OUT of scope: stop and ask, or tell the human the one line to add.

## Verify
`lua5.4 tests/run.lua` (PASS only), `tools/scope_check.sh gameplay`. Window-only things (feel, camera) are unverified — say so.
