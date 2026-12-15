---
name: stadium
description: Improve the stadium look of PIXEL CUP 8 — layered stadium art, crowd, ad boards, video screens, lighting, weather, new stadiums. Use for any request about how the arena looks. Scope-locked to src/presentation/stadium/, render.lua, the art generator and assets/stadiums/.
---
# Stadium skill  (MODE: stadium)
**Allowed files:** `src/presentation/stadium/*`, `src/presentation/rendering/render.lua`, `tools/generate_stadium_art.py`,
`assets/stadiums/**`, `assets/venues/*`, plus `tests/`, `docs/`. Nothing else.

## How it works (two paths)
1. **Layered art (pro venues: packed/empty stadium + a stadium with `assets/stadiums/<id>/layout.lua`)**
   - `tools/generate_stadium_art.py <id>` (Python 3 + Pillow, dev-time only) writes per stadium:
     `north/south/west/east.png` (static stands, world coords offset by OX=OY=150), `north_glow.png` (emissive: lamps/windows),
     `snow.png`, `preview_{day,evening,night}.png` (426x240 establishing view) and `layout.lua` (crowd rows + clear zones).
     It also writes the shared `assets/stadiums/crowd_atlas.{png,lua}` (S/M/L fans x poses x 30 variants, body + white tint mask).
   - `stadium_art.lua`: `bakeStatic` bakes layers into `match.static`; `build` turns seats into SpriteBatches
     (side x ~128px section x mood set x frame); `drawBack` draws visible crowd sections + LED boards + video screens;
     `drawFront` applies lighting (multiply) and floodlight glow (additive). Pure helpers (`seats`, `pose`, `setForMood`,
     `allegiance`, `layout`, `applies`) are tested headless in `tests/stadium_art.lua`.
2. **Procedural fallback** (`stadium.lua` + `stadium25d.lua`): every other venue/stadium. Keep it working.

Lighting (day/evening/night) and crowd detail (auto/high/medium/low; low = simplified crowd) come from
`src/data/environment.lua` and are presentation-only.

## Rules
- Camera reach: stands are only visible ~84px past the touchlines and ~96px past the goal lines; don't paint detail beyond.
- Never move lines/goals: `Match.W/H/GOAL_HALF/GOAL_D` are gameplay. Stadium code reads `match`, writes only `match.static`/`match.stadiumArt`.
- No text or logos baked into generated images (boards/screens text is drawn live with the pixel font, generic words only).
- Original fictional stadiums only; no real venue likeness, no national/religious symbols in generic venues.
- Crowd must stay deterministic (seeded hash) and batched; cull by camera.

## Verify
`luajit tests/run.lua`, `luajit -bl <file> >/dev/null`, `tools/scope_check.sh stadium`.
Eyeball in game: both attacking directions, goal (crowd reaction + board "GOAL!"), replay, corner, free kick, goal kick,
penalty; day/evening/night; sunny/rain/snow; desktop + mobile landscape; Settings > CROWD DETAIL = LOW.
