---
name: teams-kits
description: Edit the 64 national teams — names, kits, tactics, tier, player looks. Data-only. Scope-locked to src/data/nations.lua, src/data/kits.lua and engine/presets.lua.
---
# Teams & kits skill  (MODE: teams)
**Allowed files:** `src/data/nations.lua`, `src/data/kits.lua`, `engine/presets.lua`, `tests/`.

- The game has national teams only (64; the old domestic clubs were removed). Each row: name, 3-letter code, continent, tactic, formation, `tier` (spd, sht, def 1–5, seed input only), home + away kit, flag.
- Player attributes are NOT here: they live in the player database (`src/data/db`), seeded from `tier`. Team ratings are computed from players (`src/data/ratings.lua`).
- Kit = `{jersey, jersey2, shorts, socks, jerseyStyle}`; styles: plain, stripe, hoops, sleeves. Colours are `#rrggbb`.
- Home and away jerseys must contrast strongly (the game picks whichever contrasts most with the opponent). Keeper colours are chosen automatically (`src/data/kits.lua`).
- Presets (skin/hair colours, hair styles) live in `engine/presets.lua`; adding a style name there needs a drawing branch in `engine/character.lua` (MODE: sprites).

Verify: `luajit tests/run.lua`, `tools/scope_check.sh teams`.
