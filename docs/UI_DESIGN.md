# PIXEL FOOTBALL 26 — Complete UI Overhaul & Design System

## Phase 1 — Visual Audit (Every Screen)

### Systemic Problems Found Across the Existing UI
1. **426×240 canvas bottleneck**: Every menu renders into a tiny 426×240 `uiCanvas` with a 5×7 bitmap font (`pixfont.lua`), then scales up 3× with nearest filtering. Even the 1280×720 stadium key art (`assets/brand/bg_*.jpg`) and vector-exported transparent logos (`assets/brand/logo/*.png`) are downsampled to 426×240 and nearest-upscaled, destroying visual richness and making every screen feel cramped and dated.
2. **No breathing room**: 6 mode cards squeezed horizontally across 426px (≈60px each); labels truncated; dense text tables with 1–2px padding; headers, tabs, content, and footers jammed together.
3. **Static & lifeless**: Only a 3px card-lift lerp exists on the main menu. No screen transitions, no entrance stagger, no button hover/press scaling, no animated stadium floodlights/atmosphere, no XP bar fill animations, no tab slide indicators.
4. **Inconsistent visual language**: Half the screens (`world_ui`, `league_ui`, `career_ui`, `lan_ui`, `settings`, `powerpicker`, `kickoff_result`) still use the old cyan-bordered `Pix.ditherBg` + `Pix.box` style with hardcoded RGB triples, while the other half (`title_ui`, `team_select_ui`, `kit_select_ui`, `env_ui`, `training_ui`) use `kit.lua`.
5. **No reusable pixel icon system**: Only 6 crude inline rectangle icons exist in `title_ui.lua`. Power categories, tactics, squad, settings, fixtures, standings, stats, achievements, facilities, recruitment, audio/graphics, and controls have zero icons.
6. **Missing dedicated hubs for existing systems**: `PowerProfile` (`src/data/power_profile.lua`) and `PowerCatalog` (`src/gameplay/abilities/powers/catalog.lua` — 20 powers, 4 categories, levels 1–10, account level 1–50, XP, unlock milestones, match stats) already exist in the backend, yet there is no dedicated **Power Lab**, **Progression**, or **Profile** screen reachable from the Main Menu.
7. **Pause menu erases gameplay**: `drawHUD()` calls `drawUiCanvas()` which clears the full window (`love.graphics.clear`) instead of dimming the live match frame behind a translucent overlay.
8. **Mobile layouts are squeezed desktop layouts**: Touch screens still run on 426×240 with tight grids, small tap zones on legacy screens (`world_ui`, `league_ui`, `career_ui`, `settings`), and inconsistent button heights.

### Screen-by-Screen Audit Table
| Screen | File(s) | Core Visual / UX Issues |
|---|---|---|
| Main Menu | `src/ui/title_ui.lua` | 6 tiny equal-width cards crammed at bottom; no featured hero mode; no Power Lab / Progression / Profile entry; static backdrop downscaled to 426×240; no atmosphere or entrance motion. |
| Kick-Off Team Select | `src/ui/team_select_ui.lua` | Cramped 426×240 grid; tiny flags; dense comparison text; no stadium atmosphere backdrop. |
| Kit Selection | `src/ui/kit_select_ui.lua` | Good live player sprite previews, but squeezed into small boxes with flat rectangles and plain text status. |
| Match Setup (Stadium/Weather) | `src/ui/env_ui.lua` | Steppers stacked tightly on left; tiny stadium preview on right; reads like a config form. |
| World Cup Setup & Hub | `src/ui/world_ui.lua` | Old `Pix.ditherBg` + hardcoded cyan/gold boxes; cramped group table & knockout list; no tournament backdrop or visual identity. |
| World League Setup & Hub | `src/ui/league_ui.lua` | Old `Pix.ditherBg` + hardcoded boxes; cramped standings table; flat text tabs; no league backdrop. |
| Club Career Create & Hub | `src/ui/career_ui.lua` | Old `Pix.ditherBg`; dense text rows; no clear visual hierarchy for club crest, squad, standings, results, and progression. |
| Regional / Local PvP | `src/ui/lan_ui.lua` | Old `Pix.ditherBg`; flat instructional text wall; weak connection status visualization. |
| Training Ground | `src/ui/training_ui.lua` | Better structure via `kit.lua`, but plain 426×240 boxes with no icons, medals, or atmosphere. |
| Squad & Player Profile | `src/ui/squad_ui.lua` | Mixes legacy `Pix.box` helpers with `kit.lua`; cramped 9px rows on desktop; small mini-pitch. |
| Settings & Power Picker | `main.lua` (inline!) | Hardcoded directly inside `main.lua` with `Pix.ditherBg` and raw `love.graphics.rectangle` sliders. |
| Post-Match Result | `main.lua` + `src/ui/hud.lua` | Kickoff result uses bare `Pix.ditherBg` + 4 lines of text; lacks celebratory presentation. |
| Pause Menu | `src/ui/pause/*` | Clears the match canvas behind it instead of dimming gameplay; plain flat buttons; no icons or panel transitions. |
| In-Match Notifications | `src/presentation/cinematics/match_moments.lua`, `src/ui/hud.lua` | Functional red card & sub strips, can be elevated with crisp broadcast accents and iconography. |

---

## Phase 2 — Modern Arcade Football Design Foundation

### Rendering Architecture (Best of Both Worlds)
- **Match gameplay (`canvas` 640×360)**: 100% untouched crisp integer-scaled pixel art with `nearest` filtering.
- **HD Responsive UI Layer (`src/ui/layout.lua` + `src/ui/theme.lua` + `src/ui/typography.lua`)**:
  - Menus & overlays render in a crisp **1280×720 logical viewport** (automatically adapting aspect ratio & safe-area margins on wide/narrow/mobile displays) using LÖVE native rendering + full-res stadium photography (`assets/brand/bg_*.jpg`) + full-res transparent vector logos (`assets/brand/logo/*.png`).
  - **Pixel-Art Icon Library (`src/ui/icons.lua`)**: 24+ bespoke 16×16 pixel-art icons authored in pure Lua, baked once to cached `Image` textures with `nearest` filtering, drawn at clean integer scales (2× = 32px, 3× = 48px) so pixel icons look razor-sharp inside modern spacious UI.
  - **Animation Engine (`src/ui/anim.lua`)**: Smooth spring/ease damping, staggered entrances, screen transitions, hover/press responses, animated XP/stat bars, sliding tab indicators, and subtle living stadium atmosphere (floodlight beams, drifting dust/confetti motes, subtle vignette pulse).
  - **Shared Modern Components (`src/ui/components.lua`)**: Glass/slate cards, sport buttons with hover/press/focus states, animated pill/underline tabs, visual steppers, stat bars, XP progression bars, modal dialogs, toast notifications, and responsive desktop/mobile footers — all wired through `MenuUI` so mouse, keyboard, gamepad, and touch share one hit-test path.
  - **Legacy Compatibility Bridge**: Any screen still on 426×240 continues to work cleanly until migrated, and all pure-Lua tests (`luajit tests/run.lua`) remain headless-testable without LÖVE.
