# UI design system and redesign plan

## Audit (before this redesign)
| Screen | Problems found |
|---|---|
| All menus | Same saturated dithered teal background everywhere; every panel has a bright cyan border, so nothing stands out. Colours hand-typed per screen (dozens of slightly different blues/golds). |
| Main menu | PLAY hero duplicated Kick-Off; 6 equal small cards; key-binding cheat sheet in the footer; Settings/Developer Mode as prominent as game modes. |
| Team select | Dense 4x3 grid, ratings strip cramped into the bottom bar; no search; **match length / difficulty / draw rule only reachable by hidden hotkeys (H/D/R) — impossible on touch.** |
| Squad / profile | Plain text list on the dither background; selection is a gold box; no pitch/position context. |
| Stadium / weather | Four numbered sections stacked in one column; reads like a form. |
| Footer | Desktop footers are long hotkey strings; mobile footer is fine (big buttons) but styled differently from in-screen buttons. |

## Design language
- **Resolution / pixel rules unchanged:** menus draw on the 426x240 UI canvas, integer-scaled, 5x7 pixel font. Scale 1 = body, scale 2 = titles and big numbers. The arcade gold title is reserved for the logo and hero moments.
- **Tokens live in `src/ui/theme.lua`** (colours, spacing, type). Screens never type colours directly in new code.
  - Base `#0A0E15`, surface `#121925`, raised `#1A2331`, line `#273246`.
  - Text `#EEF2F7` / secondary `#97A4B8` / muted `#5C687C`.
  - **Gold = focus/selection** (one meaning only). **Pitch green = primary action** (Start, Confirm). Red = back/destructive.
  - Spacing on a 4px grid (4/8/12/16); screen margin 12.
- **Components in `src/ui/kit.lua`** (built on the existing `MenuUI` touch registry so mouse, keyboard and touch share hit rects):
  `background`, `header` (eyebrow + title + right context), `panel` (flat, 1px line, optional label), `button` (default / focused / pressed / disabled / primary / back), `tabs`, `stepper` (label + `< value >` with tappable arrows), `ratingBadge`, `statBar`, `footer` (desktop: key caps for 3-4 actions max; mobile: bottom action bar).
- **States:** focused = gold 1px outline + raised fill; pressed = brighter fill for 140ms; disabled = muted text, no outline; selected (in lists) = gold left bar.
- **Motion:** only a short (≤150ms) focus slide/fade; no glow, no gradients on controls.

## Desktop vs mobile
Same components, different layout decisions made per screen via `Kit.mobile()`:
- Desktop: side panels (list left, detail right), keyboard focus always visible, key-cap hints in the footer.
- Mobile: no key hints, bottom action bar (Back / main action), touch targets ≥ 22px canvas height (≈ 66px on a 720p phone), fewer items per page, settings reachable by tapping (no hidden hotkeys).

## Increment 1 (this change)
1. Theme + kit components; global background replaced (every old screen picks it up).
2. Main menu.
3. Team selection (search, continent filter, compare panel, ratings).
4. Squad list + player profile.
5. Match setup (stadium, weather, pitch, light, match length, difficulty, draw rule, team comparison, Start).

## Next increments (after review)
World Cup / League hubs, pause, post-match, settings, training screens; then Developer Mode rebuild.
