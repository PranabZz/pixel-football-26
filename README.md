# PIXEL FOOTBALL 26

<p align="center">
  <img src="assets/icon.png" alt="Pixel Football 26 Crest" width="120" />
</p>

<p align="center">
  <strong>16-Bit International Arcade Football built with Pure Lua + LÖVE 11.x</strong><br/>
  11v11 Gameplay · 64+ National Teams · World Cup &amp; World League · Dynamic Weather &amp; Venues · Expressive AI Commentary · Desktop (Linux / macOS) &amp; Android APK
</p>

<p align="center">
  <img src="assets/home_bg.png" alt="Pixel Football 26 Title Screen" width="760" />
</p>

---

## Screenshots &amp; Venues

| World Cup Broadcast | World League Broadcast |
|---|---|
| ![World Cup Broadcast](assets/broadcast/worldcup_bg.png) | ![World League Broadcast](assets/broadcast/league_bg.png) |

| Packed Stadium | Mountain Ground | Basantapur Street |
|---|---|---|
| ![Packed Stadium](assets/venues/packed_stadium.png) | ![Mountain Ground](assets/venues/mountain.png) | ![Basantapur Street](assets/venues/basantapur.png) |

---

## Features

- **11v11 Football Engine (`game/match.lua`, `game/ai.lua`)**: Context-aware tactical AI, 12 selectable formations, 5 team tactical styles (Counter, Park the Bus, Tiki-Taka, Gegenpress, Long Ball), 19 position-calibrated player attributes (DEF / MID / FWD / GK), stamina, offside, fouls & cards, headers & bicycle kicks, 3D goal-post & net physics, and ≥ 2s broadcast out-of-play reaction pacing.
- **Global Competitions**:
  - **World Cup** (32-team & 48-team group stage + knockout bracket + extra time & playable penalty shootouts + non-blocking matchday simulation).
  - **World International League** (8 / 16 / 20 teams, home & away fixtures, H2H tie-breakers, Player Mode & Manager Mode).
  - **Kick-Off & Knockout Cup** with configurable match duration, draw rules, random team pick, and animated **Post-Match & Championship Trophy Celebrations**.
- **Special Power-Ups**: **Power Shot** (anime close-up top-corner rocket), **Spinner Shot** (extreme banana-curve top-corner strike), and **Freezer** (15s opponent freeze).
- **Dynamic Weather, Venues & Global Stadiums**: 6 weathers (Sunny, Cloudy, Light/Heavy Rain, Light/Heavy Snow), 6 venues, and 7 global arenas — auto-randomized before every match (with manual override & re-roll).
- **Broadcast Audio & Stadium Atmosphere**:
  - **51 bundled single-voice ElevenLabs v3 commentary MP3s** covering pre-match, kickoff, live play, bicycle kicks, penalty shootouts, halftime, and post-match (audio-only, zero subtitles, offline-ready).
  - **3-bus dynamic stadium crowd engine** (overlapping spectator ambience beds, chants, and event-driven reactions with smooth commentary ducking).
- **Procedural 16-Bit Sprites (`engine/`)**: All player sprites, kits, and animations generated in pure Lua code (4 directional views, zero external sprite sheets).
- **Desktop & Mobile Ready**: Full keyboard controls on Linux/macOS + responsive eFootball-style virtual touch controls & Android APK builder (`tools/build_apk.sh`).

---

## Quick Setup (Linux &amp; macOS)

Shifting to a new Linux or macOS laptop? Clone the repo and run one command:

```bash
git clone https://github.com/PranabZz/pixel-football-26.git
cd pixel-football-26
./setup.sh
```

`setup.sh` automatically detects **Linux** (`apt`, `dnf`, `pacman`, `zypper`) or **macOS** (`brew`), installs **LÖVE 11.x**, **LuaJIT**, **Python 3**, and **curl**, verifies all bundled assets, and runs the 139-test headless verification suite.

Launch the game:
```bash
love .
```

Optional Dev Lab mode (practice free kicks, aerials, animations, FK position tester):
```bash
love . --dev
```

---

## Controls (Desktop)

| Context | Key | Action |
|---|---|---|
| Movement | `Arrow Keys` | Move / Aim (360° set pieces) |
| Movement | `Shift` | Sprint |
| On Ball | `S` (hold) | Pass (power-charged) |
| On Ball | `A` (hold / double-tap) | Shoot (power-charged / low driven) |
| On Ball | `X` (hold) | Through Ball |
| On Ball | `D` / `Ctrl+S` | Lob Pass / Cross |
| On Ball | `Ctrl+A` | Lob Shot |
| Off Ball | `S` | Press opponent |
| Off Ball | `A` | Standing Tackle |
| Off Ball | `D` | Slide Tackle |
| Off Ball | `X` | Goalkeeper Rush |
| Special | `F` | Activate Power-Up (Power Shot / Spinner Shot / Freezer) |
| Menus | `R` / `X` | Random Team / Random Weather & Stadium |
| Match | `P` / `Esc` | Pause & Game Plan |

---

## Optional: ElevenLabs Live TTS / Regenerating Audio Packs

All **51 commentary MP3s** and **9 stadium crowd SFX** are already bundled in `assets/audio/`, so **no API key is required to play**.

If you want live desktop TTS synthesis or to regenerate the audio packs:
1. Copy `.env.example` to `.env` (gitignored — **never commit `.env`**):
   ```bash
   cp .env.example .env
   ```
2. Add your `ELEVENLABS_API_KEY` inside `.env`.
3. Optionally regenerate packs:
   ```bash
   ./setup.sh --regen-audio
   ```

---

## Building the Android APK

Install Android build tools (`./setup.sh --android`) and run:
```bash
./tools/build_apk.sh            # builds pixel-football-26.apk
./tools/build_apk.sh --install  # builds & installs over USB via adb
```
> `.env` and API keys are strictly excluded from `pixelcup.love` and `pixel-football-26.apk`.

---

## Verification &amp; Licensing

- Run headless tests anytime: `luajit tests/run.lua` (139 checks covering physics, AI, set pieces, competitions, audio, commentary, and crowd atmosphere).
- Full audio & voice asset licensing record: [`docs/AUDIO_LICENSING.md`](docs/AUDIO_LICENSING.md) and [`assets/audio/SOURCES.md`](assets/audio/SOURCES.md).
