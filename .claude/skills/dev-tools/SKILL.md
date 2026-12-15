---
name: dev-tools
description: Extend the in-game DEV MODE (F1) — debug overlay, cheats, live tuning — without affecting normal play. Scope-locked to main.lua and game/render.lua.
---
# Dev tools skill  (MODE: devtools)
**Allowed files:** `main.lua`, `game/render.lua`, `tests/`, `docs/`.

Current dev mode (toggle **F1**, only while a match is running):
F2 slow-mo · F3 goal for you · F4 goal for them · F5 jump to end of period · F6 freeze AI · F7 hitboxes/direction lines ·
F8 cycle stadium theme live · F9 reset ball. Overlay shows fps, phase, clock, ball owner, stadium name.

Other dev entry points: **F10** developer lab (`src/developer/dashboard/dev_mode.lua`, 13 sections; **12. Rules & Curve Lab** =
`src/developer/labs/rules_lab.lua`: direct red / second yellow / keeper red / AI red, request sub, AI sub plan, next formation,
plus real curve-shot paths from `src/developer/labs/curve_lab.lua`; **13. Setup & Skills** =
`src/developer/inspectors/setup_inspector.lua`: team-selection sandbox, kit clash tester, match-format rule check, World Cup
power unlock on an in-memory cup (real save is read-only), skill-move tester / random distribution / rejection log). **F12** (outside a match) = Touch Controls screen /
Mobile Controls Inspector (`src/input/mobile/touch_preview.lua`: live stick input, dead zone, swipe direction, tune + move).
The F1 overlay also shows the skill-move input visualiser (`src/developer/inspectors/skill_inspector.lua`): device,
double-tap gap, pad stick magnitude, raw direction, zone, chosen move, accepted/rejected + reason, live move state.

Rules
- Everything dev-only is gated by `dev.on` (keys) or a `match.dev*` flag (render). With dev off the game must behave identically.
- Flags that gameplay must read (like `devFreezeAI`) are set from `main.lua` on the match object; the one-line read in `match.lua` is already in place — adding more reads means MODE: gameplay.
- Never persist dev state; never ship cheats on a default key without F1 on.
- Add each new key to `devKey`, the overlay help list, and this file.
Ideas: tweak sliders (player speed, ball friction), spawn/teleport players, force team kit, show AI target lines, record/replay seed, screenshot key.

Verify: `luac5.4 -p main.lua`, `lua5.4 tests/run.lua`, `tools/scope_check.sh devtools`.
