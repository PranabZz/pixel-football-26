#!/usr/bin/env python3
"""Generate & download the single-voice expressive ElevenLabs commentary MP3 pack.

Uses ONE primary commentator voice (Daniel - Steady Broadcaster, premade ElevenLabs voice)
with Eleven v3 expressive audio tags (never read aloud) across all match situations.
Reads ELEVENLABS_API_KEY from environment or .env (never prints it).
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "audio" / "commentary"

# Single primary commentator voice throughout pre-match, halftime, live play & post-match
VOICE_PRIMARY = "onwK4e9ZLuTAKqWW03F9"  # Daniel - Steady Broadcaster (official ElevenLabs premade voice)
MODEL_ID = "eleven_v3"
OUTPUT_FORMAT = "mp3_44100_96"

# (id, category, stability_v3, tts_text_with_v3_emotion_tags, plain_text)
# Eleven v3 stability must be 0.0 (Creative/Expressive), 0.5 (Natural), or 1.0 (Robust).
CLIPS = [
    # 1. Pre-Match Introductions (World Cup / World League / Friendly)
    ("prematch_wc", "prematch_wc", 0.5,
     "[warm] Good evening, everyone, and welcome to a huge night of international football! ... [excited] The atmosphere is building, the players are ready for World Cup action... let's get this match underway!",
     "Good evening, everyone, and welcome to a huge night of international football! The atmosphere is building, the players are ready for World Cup action... let's get this match underway!"),
    ("prematch_league", "prematch_league", 0.5,
     "[warm] Good evening, and welcome to World International League football! ... Crucial points are on the line tonight, and we are just moments away from kickoff!",
     "Good evening, and welcome to World International League football! Crucial points are on the line tonight, and we are just moments away from kickoff!"),
    ("prematch_friendly", "prematch_friendly", 0.5,
     "[warm] Welcome to today's international friendly! Both sides will be looking to put on a show... and we're almost ready for kickoff!",
     "Welcome to today's international friendly! Both sides will be looking to put on a show... and we're almost ready for kickoff!"),

    # 2. Kickoff & Second Half
    ("kickoff_1", "kickoff", 0.5,
     "[excited] And we're off! The referee blows the whistle, and this match is underway!",
     "And we're off! The referee blows the whistle, and this match is underway!"),
    ("kickoff_2", "kickoff", 0.5,
     "[excited] The whistle goes, and we are officially underway!",
     "The whistle goes, and we are officially underway!"),
    ("second_half_1", "second_half", 0.5,
     "[excited] Welcome back! The players are out, and we're ready for the second half! Forty-five more minutes of football!",
     "Welcome back! The players are out, and we're ready for the second half! Forty-five more minutes of football!"),

    # 3-5. Normal Gameplay, Attack & Dangerous Through Ball
    ("possession_1", "possession", 0.5,
     "[calm] Good movement here, keeping possession nicely through midfield.",
     "Good movement here, keeping possession nicely through midfield."),
    ("possession_2", "possession", 0.5,
     "[calm] A simple pass, controlling the tempo well.",
     "A simple pass, controlling the tempo well."),
    ("attack_1", "attack", 0.5,
     "[excited] Here they come, moving forward with pace! What an opportunity developing here!",
     "Here they come, moving forward with pace! What an opportunity developing here!"),
    ("dangerous_attack_1", "dangerous_attack", 0.0,
     "[excited] That's a beautiful ball through! In behind the defence... can he finish?!",
     "That's a beautiful ball through! In behind the defence... can he finish?!"),
    ("dangerous_attack_2", "dangerous_attack", 0.0,
     "[excited] Space opening up inside the penalty area! Huge chance here!",
     "Space opening up inside the penalty area! Huge chance here!"),

    # 6-7. Shots & Close Misses
    ("shot_1", "shot", 0.5,
     "[excited] He takes the shot! ... Ohhh, what an effort!",
     "He takes the shot! Ohhh, what an effort!"),
    ("shot_2", "shot", 0.5,
     "[excited] Lets fly from distance!",
     "Lets fly from distance!"),
    ("close_post_1", "close_post", 0.0,
     "[surprised] Oh, that's so close! Off the post! Just inches away from the back of the net!",
     "Oh, that's so close! Off the post! Just inches away from the back of the net!"),
    ("close_bar_1", "close_bar", 0.0,
     "[surprised] Off the crossbar! The goalkeeper was completely beaten there!",
     "Off the crossbar! The goalkeeper was completely beaten there!"),
    ("close_wide_1", "close_wide", 0.0,
     "[disappointed] Oh, so close! Just inches wide of the post!",
     "Oh, so close! Just inches wide of the post!"),

    # 8-10. Goals (Multiple Variations + Header + Bicycle + Late + World Cup)
    ("goal_1", "goal", 0.0,
     "[shouting] GOOOOOAL! ... [excited] WHAT A FINISH! WHAT A GOAL! An absolutely brilliant moment!",
     "GOOOOOAL! WHAT A FINISH! WHAT A GOAL! An absolutely brilliant moment!"),
    ("goal_2", "goal", 0.0,
     "[shouting] IT'S IN! ... [excited] Clinical finishing, right into the corner!",
     "IT'S IN! Clinical finishing, right into the corner!"),
    ("goal_3", "goal", 0.0,
     "[shouting] GOAL! ... [excited] Unstoppable strike! The stadium erupts!",
     "GOAL! Unstoppable strike! The stadium erupts!"),
    ("goal_4", "goal", 0.0,
     "[shouting] WHAT A GOAL! ... [excited] He's buried it! Pure class!",
     "WHAT A GOAL! He's buried it! Pure class!"),
    ("goal_header_1", "goal_header", 0.0,
     "[excited] The cross comes in... he gets his head to it! [shouting] GOAL! A FANTASTIC HEADER!",
     "The cross comes in... he gets his head to it! GOAL! A FANTASTIC HEADER!"),
    ("goal_bicycle_1", "goal_bicycle", 0.0,
     "[amazed] OH MY WORD! ... [shouting] WHAT A BICYCLE KICK! ARE YOU KIDDING ME?! THAT IS ABSOLUTELY INCREDIBLE!",
     "OH MY WORD! WHAT A BICYCLE KICK! ARE YOU KIDDING ME?! THAT IS ABSOLUTELY INCREDIBLE!"),
    ("goal_late_1", "goal_late", 0.0,
     "[shouting] LATE DRAMA! GOAL! ... [excited] A HUGE STRIKE IN THE DYING MINUTES!",
     "LATE DRAMA! GOAL! A HUGE STRIKE IN THE DYING MINUTES!"),
    ("goal_wc_1", "goal_wc", 0.0,
     "[shouting] WORLD CUP MAGIC! GOAL! ... [excited] WHAT A MOMENT ON THE BIGGEST STAGE!",
     "WORLD CUP MAGIC! GOAL! WHAT A MOMENT ON THE BIGGEST STAGE!"),
    ("goal_power_1", "goal_power", 0.0,
     "[shouting] OH, WHAT A STRIKE! ... THAT IS AN ABSOLUTE ROCKET! TOP CORNER!",
     "OH, WHAT A STRIKE! THAT IS AN ABSOLUTE ROCKET! TOP CORNER!"),
    ("goal_spinner_1", "goal_spinner", 0.0,
     "[amazed] LOOK AT THAT CURVE! ... [shouting] WHAT A RIDICULOUS GOAL! IT'S BENT INTO THE TOP CORNER!",
     "LOOK AT THAT CURVE! WHAT A RIDICULOUS GOAL! IT'S BENT INTO THE TOP CORNER!"),

    # 11-12. Goalkeeper Heroics & Defending
    ("save_1", "save", 0.0,
     "[amazed] What a save! Absolutely brilliant goalkeeping!",
     "What a save! Absolutely brilliant goalkeeping!"),
    ("save_2", "save", 0.0,
     "[excited] He's denied him! That looked certain to be a goal, somehow he's kept it out!",
     "He's denied him! That looked certain to be a goal, somehow he's kept it out!"),
    ("tackle_1", "tackle", 0.5,
     "[excited] Brilliant interception! Fantastic defending, they needed that!",
     "Brilliant interception! Fantastic defending, they needed that!"),
    ("clearance_1", "clearance", 0.5,
     "[excited] Cleared away from danger! Strong defending!",
     "Cleared away from danger! Strong defending!"),

    # 13-15. Fouls, Free Kicks, Corners & Penalties
    ("foul_1", "foul", 0.5,
     "[serious] The referee stops play. That's a foul.",
     "The referee stops play. That's a foul."),
    ("freekick_1", "freekick", 0.5,
     "[serious] Free kick in a promising position. They could make something happen from here.",
     "Free kick in a promising position. They could make something happen from here."),
    ("freekick_2", "freekick", 0.5,
     "[excited] Dangerous free kick awarded... can they bend this over the wall?",
     "Dangerous free kick awarded... can they bend this over the wall?"),
    ("corner_1", "corner", 0.5,
     "[excited] Corner kick coming in! Big players moving into the box.",
     "Corner kick coming in! Big players moving into the box."),
    ("penalty_1", "penalty", 0.0,
     "[shocked] OH! THE REFEREE POINTS TO THE SPOT! ... [serious] A penalty! A huge moment in this match!",
     "OH! THE REFEREE POINTS TO THE SPOT! A penalty! A huge moment in this match!"),
    ("penalty_kick_1", "penalty_kick", 0.5,
     "[whispers] All eyes on the penalty taker now... the pressure is enormous. ... He steps up... he takes it!",
     "All eyes on the penalty taker now... the pressure is enormous. He steps up... he takes it!"),
    ("penalty_scored_1", "penalty_scored", 0.0,
     "[shouting] GOAL! A PERFECT PENALTY!",
     "GOAL! A PERFECT PENALTY!"),
    ("penalty_saved_1", "penalty_saved", 0.0,
     "[amazed] SAVED! WHAT A SAVE FROM THE GOALKEEPER!",
     "SAVED! WHAT A SAVE FROM THE GOALKEEPER!"),
    ("penalty_missed_1", "penalty_missed", 0.0,
     "[disappointed] HE'S MISSED! HE'S PUT IT WIDE!",
     "HE'S MISSED! HE'S PUT IT WIDE!"),

    # 16-19. Cards, Substitutions & Late Match Tension
    ("yellow_1", "yellow_card", 0.5,
     "[serious] The referee reaches for his pocket. That's a yellow card.",
     "The referee reaches for his pocket. That's a yellow card."),
    ("red_1", "red_card", 0.0,
     "[shocked] OH! IT'S A RED CARD! ... [serious] He's been sent off! That changes everything!",
     "OH! IT'S A RED CARD! He's been sent off! That changes everything!"),
    ("sub_1", "substitution", 0.5,
     "[calm] A change is being made here. Let's see what impact the substitution has.",
     "A change is being made here. Let's see what impact the substitution has."),
    ("late_1", "late_match", 0.0,
     "[excited] We're into the closing stages now! Every second counts! They need something special here!",
     "We're into the closing stages now! Every second counts! They need something special here!"),

    # 20. Halftime
    ("halftime_1", "halftime", 0.5,
     "[calm] And that's the halftime whistle! ... It's been an interesting first half, and there's still plenty to play for after the break.",
     "And that's the halftime whistle! It's been an interesting first half, and there's still plenty to play for after the break."),

    # 22-28. Post-Match: Win, Draw, Defeat, World Cup Knockout, World Cup Final, Shootout Win, Sign-Off
    ("fulltime_win_1", "fulltime_win", 0.0,
     "[excited] AND THAT'S THE FINAL WHISTLE! ... What a performance! A fantastic victory today!",
     "AND THAT'S THE FINAL WHISTLE! What a performance! A fantastic victory today!"),
    ("fulltime_draw_1", "fulltime_draw", 0.5,
     "[calm] And that's the final whistle. Both teams gave it everything, but neither could find a winner. The points are shared.",
     "And that's the final whistle. Both teams gave it everything, but neither could find a winner. The points are shared."),
    ("fulltime_defeat_1", "fulltime_defeat", 0.5,
     "[disappointed] And that's the end of the match. A difficult result to take, and they'll have to regroup and move forward.",
     "And that's the end of the match. A difficult result to take, and they'll have to regroup and move forward."),
    ("wc_knockout_win_1", "wc_knockout_win", 0.0,
     "[shouting] THEY'RE THROUGH! ... [excited] They've booked their place in the next round! What a night! What a performance!",
     "THEY'RE THROUGH! They've booked their place in the next round! What a night! What a performance!"),
    ("wc_final_win_1", "wc_final_win", 0.0,
     "[shouting] IT'S ALL OVER! THEY'VE WON IT! ... CHAMPIONS OF THE WORLD! ... [excited] What an unforgettable moment! They will remember this night forever!",
     "IT'S ALL OVER! THEY'VE WON IT! CHAMPIONS OF THE WORLD! What an unforgettable moment! They will remember this night forever!"),
    ("shootout_win_1", "shootout_win", 0.0,
     "[shouting] THEY'VE DONE IT! THEY'VE WON THE PENALTY SHOOTOUT! ... [excited] WHAT A MOMENT! THE DREAM IS ALIVE!",
     "THEY'VE DONE IT! THEY'VE WON THE PENALTY SHOOTOUT! WHAT A MOMENT! THE DREAM IS ALIVE!"),
    ("signoff_1", "signoff", 0.5,
     "[warm] That's all from us today. Thank you for joining us for this fantastic match. Until next time, goodbye!",
     "That's all from us today. Thank you for joining us for this fantastic match. Until next time, goodbye!"),
]


def load_api_key() -> str:
    key = os.environ.get("ELEVENLABS_API_KEY", "").strip()
    if key:
        return key
    env_file = ROOT / ".env"
    if env_file.exists():
        for raw in env_file.read_text(encoding="utf-8").splitlines():
            line = raw.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            k = k.strip()
            if k.startswith("export "):
                k = k[7:].strip()
            if k == "ELEVENLABS_API_KEY":
                return v.strip().strip('"').strip("'")
    return ""


def synthesize(api_key: str, text: str, stability: float, out_path: Path) -> int:
    url = f"https://api.elevenlabs.io/v1/text-to-speech/{VOICE_PRIMARY}?output_format={OUTPUT_FORMAT}"
    payload = json.dumps({
        "text": text,
        "model_id": MODEL_ID,
        "voice_settings": {
            "stability": stability,
        },
    }).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=payload,
        method="POST",
        headers={
            "xi-api-key": api_key,
            "Content-Type": "application/json",
            "Accept": "audio/mpeg",
        },
    )
    with urllib.request.urlopen(req, timeout=35) as resp:
        audio = resp.read()
    if len(audio) < 512:
        raise RuntimeError(f"Audio too small ({len(audio)} bytes)")
    tmp = out_path.with_suffix(".mp3.tmp")
    tmp.write_bytes(audio)
    tmp.replace(out_path)
    return len(audio)


def write_manifest() -> None:
    lines = [
        "-- Auto-generated by tools/generate_commentary.py — single-voice ElevenLabs v3 commentary pack.",
        "-- Voice: Daniel - Steady Broadcaster (onwK4e9ZLuTAKqWW03F9), audio-only, NO co-commentator.",
        "return {",
    ]
    for clip_id, cat, _stab, _tts, plain in CLIPS:
        safe = plain.replace("\\", "\\\\").replace('"', '\\"')
        lines.append(
            f'  {{ id = "{clip_id}", cat = "{cat}", voice = "daniel", '
            f'file = "assets/audio/commentary/{clip_id}.mp3", text = "{safe}" }},'
        )
    lines.append("}")
    (OUT_DIR / "manifest.lua").write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--force", action="store_true", help="Regenerate existing MP3 files")
    ap.add_argument("--clean", action="store_true", help="Remove stale MP3s not in current manifest")
    args = ap.parse_args()

    api_key = load_api_key()
    if not api_key:
        print("ERROR: ELEVENLABS_API_KEY not found in environment or .env", file=sys.stderr)
        return 1

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    valid_names = {f"{c[0]}.mp3" for c in CLIPS}
    if args.clean:
        for old in OUT_DIR.glob("*.mp3"):
            if old.name not in valid_names:
                old.unlink()

    total_chars = sum(len(c[3]) for c in CLIPS)
    print(f"Generating {len(CLIPS)} single-voice ElevenLabs v3 MP3s ({total_chars} chars) into {OUT_DIR}...")

    done = 0
    skipped = 0
    total_bytes = 0
    for idx, (clip_id, cat, stability, tts_text, _plain) in enumerate(CLIPS, 1):
        out_path = OUT_DIR / f"{clip_id}.mp3"
        if out_path.exists() and out_path.stat().st_size > 512 and not args.force:
            skipped += 1
            total_bytes += out_path.stat().st_size
            continue
        for attempt in range(3):
            try:
                sz = synthesize(api_key, tts_text, stability, out_path)
                done += 1
                total_bytes += sz
                print(f"  [{idx:02d}/{len(CLIPS)}] OK {clip_id}.mp3 ({sz // 1024} KB)")
                break
            except urllib.error.HTTPError as e:
                body = e.read().decode("utf-8", errors="ignore")[:220]
                if e.code == 429 and attempt < 2:
                    time.sleep(2.5 * (attempt + 1))
                    continue
                print(f"  [{idx:02d}/{len(CLIPS)}] HTTP {e.code} on {clip_id}: {body}", file=sys.stderr)
                return 1
            except Exception as e:
                if attempt < 2:
                    time.sleep(1.5)
                    continue
                print(f"  [{idx:02d}/{len(CLIPS)}] ERR on {clip_id}: {e}", file=sys.stderr)
                return 1

    write_manifest()
    print(f"DONE: generated={done}, skipped={skipped}, total={len(CLIPS)} clips ({total_bytes / 1024:.1f} KB)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
