# Audio Asset & Voice Licensing Record

This document records the source, license, permitted use, and attribution requirements for every audio asset bundled in **Pixel Football 26**.

---

## 1. AI Football Commentary (`assets/audio/commentary/*.mp3`)

| Field | Detail |
|---|---|
| **Provider** | ElevenLabs (`https://elevenlabs.io`) |
| **Voice** | `Daniel - Steady Broadcaster` (`voice_id: onwK4e9ZLuTAKqWW03F9`) |
| **Voice Category** | Official ElevenLabs **premade** voice (NOT a cloned real sports commentator, celebrity, or identifiable third party) |
| **Model** | `eleven_v3` (expressive speech with supported audio tags) |
| **Files** | 49 single-voice MP3 clips listed in `assets/audio/commentary/manifest.lua` |
| **Generated Under Plan** | ElevenLabs **Free Tier** |
| **Permitted Use (Current Free Tier)** | **Non-commercial / personal / evaluation use only.** Requires attribution (`Audio generated with ElevenLabs`). |
| **Commercial Distribution Notice** | **IMPORTANT:** ElevenLabs' Free Tier does **not** grant a commercial distribution license. Before releasing or distributing this game commercially (e.g. paid/monetized store release), you MUST either: (1) upgrade to an ElevenLabs paid plan (Starter or higher, which grants commercial rights under ElevenLabs Terms of Service) and regenerate the pack with `python3 tools/generate_commentary.py --force --clean`, **or** (2) replace `assets/audio/commentary/*.mp3` with a CC0 / commercially licensed voice pack. |
| **API Key Security** | Keys are read strictly from desktop environment variables or gitignored `.env`. No API key is ever committed to source code, logged, or bundled into Android APKs (`tools/build_apk.sh` excludes `.env`). |

---

## 2. Stadium Crowd Vocalizations & Chants (`assets/audio/crowd/el_crowd_*.mp3`)

| Field | Detail |
|---|---|
| **Provider** | ElevenLabs Sound Generation (`/v1/sound-generation`) |
| **Files (9)** | `el_crowd_gasp.mp3`, `el_crowd_boo_intense.mp3`, `el_crowd_chant_rhythm.mp3`, `el_crowd_chant_anthem.mp3`, `el_crowd_goal_erupt.mp3`, `el_crowd_disappointed.mp3`, `el_crowd_anticipation.mp3`, `el_crowd_applause_save.mp3`, `el_crowd_celebration_chant.mp3` |
| **Originality** | 100% original generated stadium acoustics & wordless chants (NO copyrighted club songs, NO commercial broadcast recordings) |
| **Generated Under Plan** | ElevenLabs **Free Tier** (non-commercial / evaluation use; requires paid ElevenLabs plan for commercial release, or fallback to the commercial-licensed Mixkit crowd files below) |

---

## 3. Stadium Ambience, Whistles, Ball, Goalkeeper & Match SFX

All 21 match sound effects in `assets/audio/{crowd,ball,referee,players,goalkeeper,goals,presentation}/` are sourced from **Mixkit** under the **Mixkit Sound Effects Free License** (`https://mixkit.co/license/#sfxFree`):
- **Permitted use**: Commercial and non-commercial embedded game audio.
- **Restrictions**: Audio is embedded as game content and not redistributed as a standalone sound-effect download.
- **Full per-file catalog**: See [`assets/audio/SOURCES.md`](../assets/audio/SOURCES.md).

---

## 3. Music Loops (`assets/audio/music/`)

| File | Creator / Source | License | Permitted Use | Attribution |
|---|---|---|---|---|
| `freesound_simple_game_loop_cc0.mp3` | Seth_Makes_Sounds (Freesound #684511) | **CC0 1.0 Public Domain** | Commercial & non-commercial | Not required (credited in `SOURCES.md`) |
| `pixabay_football_stadium_loop.ogg` | BFCMUSIC (Pixabay #560007) | **Pixabay Content License** | Commercial & non-commercial embedded game audio | Not required (credited in `SOURCES.md`) |

---

## 4. Prohibited Assets Policy
- Zero copyrighted broadcast recordings or television audio clips.
- Zero unauthorized voice clones of real commentators, athletes, or celebrities.
- Zero unlicensed third-party audio assets.
