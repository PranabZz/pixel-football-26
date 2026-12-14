---
name: sprites-animation
description: Edit the procedural pixel-sprite engine — hair styles, kits drawing, new animations, views, frame size. Scope-locked to engine/.
---
# Sprites & animation skill  (MODE: sprites)
**Allowed files:** `engine/*`, `tests/`, `docs/`.

- `engine/character.lua` draws one frame: `render(cfg, pose, palette, view)` → Canvas + anchors. Views right/left/front/back; left = mirrored right.
- `engine/poses.lua` animations: `K(frames, {keyframes}, {fps,loop})`; joints are offsets (y down); author in SIDE view only; `wide` widens limbs in front/back.
- Add an animation = add an entry under `S.football` (or `common`), then (outside this mode) map it in `game/render.lua animOf`.
- **No balls / props in poses** (test enforces it). Hand/foot anchors are exported for attaching the ball entity.
- Frame is 48x48; keep every pose inside it (jump/dive tests: no pixels on the border).
- `E.bake(cfg, "football", onlyList)` — keep the `onlyList` filter; the game bakes ~10 actors per match and speed matters.

Verify: `lua5.4 tests/run.lua`; render a frame headless (see git history of tests for the ASCII helper) for any new pose in all 4 views; `tools/scope_check.sh sprites`.
