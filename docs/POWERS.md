# Arcade powers — specialist system

Powers are used in the **World Cup** (once the saved tournament has more than 10 user goals, `WC:powersUnlocked`),
**Club Career** and **Kick-Off** (Kick-Off earns no power XP). World League, Training and LAN PvP never get powers.

## The idea

Every team has three **specialists**: one forward (ATTACK), one midfielder (MIDFIELD) and one defender (DEFENCE).
Each specialist has one power, its own level (the power's saved level) and its own charge bar. The bar fills only
from real match events. When it is full, the power is **READY** and only that player can use it, with that role's
input. Keepers are never specialists. The AI has exactly the same system.

| Role | Charge (catalog `SPECIALISTS`) | Input | Starter power | Other powers |
|---|---|---|---|---|
| Attack | 2 shots on target (goal or keeper save; one per struck shot; own goals and shootouts never count) | F · LT+B · ATK button | Power Shot | Phantom Curve (Power Shot lv 3) |
| Midfield | 5 completed passes in a row (the streak resets when the team loses the ball) | G · LT+Y · MID button | Thunder Pass | — |
| Defence | 2 clean tackles (counts only if the tackler's team owns the ball within 1.5 s, in play; fouls never count) | H · LT+X · DEF button | Freeze Field | — |

Progress is shared by the team in that role's category; it is not limited to the specialist's own actions.
A READY charge is kept while the specialist is on the bench, and also after a red card, but neither can use it.
A power never moves to another player.

## Where things live

| Responsibility | File |
|---|---|
| Every number: powers, specialist roles/thresholds/inputs, `roles` compatibility per power, AI tuning | `src/gameplay/abilities/powers/catalog.lua` |
| Who can be which specialist; repair of saved choices (`resolve`, `candidates`, `powersFor`) | `src/gameplay/abilities/powers/specialists.lua` (pure) |
| Levels, XP, unlocks, saved assignments (`specialists`, `setSpecialist`, `specialistLoadout`, `aiLoadout`) | `src/gameplay/abilities/powers/progression.lua` (pure) |
| In-match charge, readiness, event dedupe and the one activation path `match:usePower(team, role or id)` | `src/gameplay/abilities/powers/power_runtime.lua` (Match mixin) |
| Effects `blocked` / `activate` / `resolve` (actor = the specialist) | `src/gameplay/abilities/powers/effects/<id>.lua` |
| Event hooks | shots: `ball_update.lua` (`scored`, keeper save) · passes: `match:recordCompletedPass` · tackles: `player_movement.lua` / `tackling.lua` |
| AI (decision only, values per power) | `src/ai/decisions/powers.lua`, ticked by `M:aiPowers` |
| Power Lab (team picker, 3 specialist panels, power picker with Level 1 stats) | `src/ui/power_lab_ui.lua`, opened by `main.lua` `M.openPowerLab` |
| HUD strip + ready / activation callouts | `src/ui/hud.lua` `Hud.drawSpecialists` |
| Touch ATK / MID / DEF buttons | `src/input/mobile/touch.lua` |
| Match wiring + cinematic for shot powers | `main.lua` `M.careerPowers`, `M.specialistCine`, `M.SPEC_KEYS` |
| Save (`power_profile.lua`: `specialists[teamId][role] = {player, power}`, `lastTeam`) | `src/data/power_profile.lua` |
| Tests | `tests/powers.lua`, `tests/specialists.lua` |

## Rules

- **One execution path.** Human keys, touch, controller, the LAN joiner and AI all call `match:usePower`. It checks the phase, that the specialist is on the pitch and not sent off, READY, uses, cooldown and one live power per team, then the power's own conditions. A failed activation keeps the charge. A successful one uses the charge and resets **that role's** progress only.
- **Events count once.** Each counted event has a key (shot count, pass count, tackle count). Repeats and events that arrive while the power is already READY are rejected and logged.
- **Assignments are stored by stable player id** (`teamId * 100 + squadSlot` for nations; career clubs use their own ids), never by list index. Every match start runs `Spec.resolve`, so a changed squad, new season, transfer or bad save is repaired role by role. The other roles stay as they are.
- **Compatibility is explicit.** Each power lists `roles`; a power with none (Guardian Keeper) fits no specialist. Only `implemented = true` powers with an effect module can be picked (test-checked).
- **AI.** It uses the same specialists, thresholds and levels (from difficulty) and the same path. It acts only when the power's situation value beats its difficulty threshold: xG for shots, a crowded lane for Phantom Curve, a forward in space for Thunder Pass, danger and pressure for Freeze Field. Difficulty changes decision quality only.
- **Debug (F1).** The overlay lists each specialist, progress, cooldown, uses, why it is blocked, the last AI decision with its values, and the latest counted / rejected / ready / use / fail events (`match.specLog`).
- **Multiplayer.** LAN PvP has no powers. If enabled, the joiner's `input.specialist` is a one-shot edge and the host validates it (host-authoritative), so clients never create progress.

## Implemented powers

- **Power Shot** (attack): the specialist must have the ball within 420 px of goal. It is a real, saveable rising strike; level scales pace and accuracy. Outcomes: goal / onTarget / blocked / missed.
- **Phantom Curve** (attack): the specialist must have the ball within 380 px. It swings wide and bends back towards the far post. The swing is scripted, but the last 20 % is free flight, so keepers, the frame and blocks still apply. Uses the spinner cinematic.
- **Thunder Pass** (midfield): the specialist must have the ball and a team-mate ahead. A fast, low pass leads the receiver's run and can be intercepted. Outcomes: completed / intercepted.
- **Freeze Field** (defence): needs an opponent within the radius. Outfield opponents in range move slower for a few seconds (`p.slowT` / `p.slowMul`; they are never stopped). Outcomes: regain / slowed.

## Known gaps

- The other 16 powers are data only ("SOON" in the picker). There is still no midfield or defence alternative to pick.
- Curved / outside-the-box goals, skill moves, dribbles, aerial, physical and team-play stats are not recorded, so those unlocks can't complete yet.
- The legacy World Cup ability picker (Power Shot / Spinner / Freezer, before powers unlock) is unchanged and does not use specialists.
- Keeper blind band (pre-existing): a shot passing 7.5–14 px from a keeper who doesn't dive goes in.
