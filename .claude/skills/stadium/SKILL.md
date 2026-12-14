---
name: stadium
description: Improve the stadium look of PIXEL CUP 8 — grass, crowd, ad boards, goals, floodlights, new stadium themes. Use for any request about how the arena looks. Scope-locked to game/stadium.lua and game/render.lua.
---
# Stadium skill  (MODE: stadium)
**Allowed files:** `game/stadium.lua`, `game/render.lua`, `tests/`, `docs/`. Nothing else.

## How it works
`Stadium.build(match, themeIndex)` paints ONE static canvas (world origin at OX,OY=150,150) once per match;
`Render.drawWorld` just blits it, then draws players/ball on top. The home team (side 1) picks the theme via `Stadium.themeFor`.
A theme is a table in `Stadium.themes`: bg, grassA/grassB, stripe width, line colour, crowd palette, boards palette, lights flag.

## Do
- New stadium = append a theme table (+ optional new draw helpers like `floodlights()`).
- Ideas that fit: roof shadow over stands, tunnel, dugouts, corner flags, banners/flags in crowd, rain/snow overlay (keep it a cheap static or tiny particle layer), pitch wear marks, team-coloured boards for the home club, different goal-net styles.
- Everything static goes in `S.build`. Anything animated must be drawn in `Render.drawWorld` and be cheap (<200 draw calls).
- Keep pixel rules: integer coordinates, no smoothing, `love.graphics.setLineStyle("rough")`, 1px lines.
- Lines/goals must match physics: pitch is W=720 x H=420, goal mouth = ±44 around y=210, depth 20 (`Match.W/H/GOAL_HALF/GOAL_D`). Never change those numbers here — that is gameplay.
- Crowd must use seeded randomness (already `math.randomseed(team ids)`) so a stadium looks the same every match.

## Don't
Touch `match.lua`, `main.lua`, `engine/`, or teams. If a feature needs gameplay (e.g. bigger goals) stop and ask.

## Verify
`lua5.4 tests/run.lua`, `luac5.4 -p game/stadium.lua game/render.lua`, `tools/scope_check.sh stadium`.
Human eyeball check: run the game, press F1 then F8 to cycle stadium themes live in a match.
