# Input System (Desktop Keyboard & Mobile Touch)

Both desktop keyboard controls and mobile touch controls feed into a **single unified `input` table** consumed by `match:update(dt, input)` and `Training.update(session, dt, input)`.

## Shared `input` Contract
```lua
input = {
  mx, my,            -- Movement / aim vector in [-1..1]
  sprint,            -- Boolean: sprint (on-ball) / dash & press (off-ball)
  ctrl,              -- Boolean: desktop modifier (Ctrl+S lob pass, Ctrl+A lob shot)
  passDown, passPressed, passUp, pass,
  throughDown, throughUp, through,
  lob,               -- Direct lob / slide tackle
  shootDown, shootPressed, shootUp,
  shootMode,         -- Mobile contextual shot: "normal" | "chip" | "low" | "curve"
  tacklePressed,     -- Off-ball standing tackle
  gkRush,            -- Off-ball goalkeeper rush out
  switch,            -- Switch controlled defender
  ability, power,    -- Power-up / special shot activation
}
```

## Desktop Controls
- **Move / Aim**: Arrow keys
- **Sprint**: `Shift`
- **Switch Player**: `Q` or `C`
- **Pause**: `P` or `Esc`
- **On Ball**: `S` Pass (`Ctrl+S` Lob Pass), `X` Hold/Release Through Ball, `D` Chip/Lob, `A` Shoot (single-tap normal power shot, double-tap within 1s low driven shot, `Ctrl+A` chip)
- **Off Ball**: `S` Press, `A` Standing Tackle, `D` Slide Tackle, `X` GK Rush
- **Dev Mode**: `F1` (desktop) or 5 taps on top-right broadcast badge (mobile)

## Mobile Touch Controls (`game/touch.lua`)
Responsive eFootball-style ergonomic layout adapting to 16:9, 19.5:9, 21:9, and 4:3 safe areas:
- **Left Half**: Floating virtual thumbstick with deadzone (`0.14`) and smooth directional response.
- **Right Half (4-button arc)**:
  - **On Ball**: `PASS`, `THROUGH`, `SHOOT`, `SPRINT`
  - **Off Ball**: `PRESS` (top-right), `GK RUSH` (simple tap/hold button — no swipe required), `TACKLE`, `DASH & PRESS`

### 5-Way Contextual Shoot Gestures (Mobile On-Ball)
Detected reliably on release with a minimum swipe threshold so finger jitter never misfires and a swipe never triggers a duplicate normal shot:
| Gesture on `SHOOT` | Shot Type |
|---|---|
| Tap / Hold & Release | Normal power-scaled shot |
| Swipe Up | Chip shot |
| Swipe Left or Right | Low driven shot |
| Swipe Down | Curved shot (Magnus sidespin) |

## Mobile-First Menus (`game/menu_ui.lua`)
All menus register explicit touch buttons (`MenuUI.button`, `MenuUI.navBar`) with generous hit targets, visible selection states, and zero keyboard dependency on mobile.
