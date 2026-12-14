---
name: teams-kits
description: Edit the 8 teams — names, kits, ratings, player looks. Data-only. Scope-locked to game/teams.lua and engine/presets.lua.
---
# Teams & kits skill  (MODE: teams)
**Allowed files:** `game/teams.lua`, `engine/presets.lua`, `tests/`.

- Exactly 8 teams; each needs `id` (1..8 unique), `name`, `short` (3 letters), `rating={spd,sht,def}` (1–5), `home` + `away` kit.
- Kit = `{jersey, jersey2, shorts, socks, jerseyStyle}`; styles: plain, stripe, hoops, sleeves. Colours are `#rrggbb`.
- Home and away jerseys must contrast strongly (the game picks whichever contrasts most with the opponent). Keeper colours are chosen automatically.
- Ratings sum should stay within 9–12 so no team is hopeless/unbeatable.
- Player faces/hair/numbers are generated in `main.lua playerCfg` from team id — changing that is MODE: ui.
- Presets (skin/hair colours, hair styles) live in `engine/presets.lua`; adding a style name there needs a drawing branch in `engine/character.lua` (MODE: sprites).

Verify: `lua5.4 tests/run.lua`, `tools/scope_check.sh teams`.
