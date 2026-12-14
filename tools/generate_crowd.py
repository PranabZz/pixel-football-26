#!/usr/bin/env python3
"""Generate reusable stadium crowd vocalizations, chants & reactions via ElevenLabs Sound Generation.

Uses /v1/sound-generation (NOT TTS) so crowds sound like thousands of real spectators
in a reverberant football stadium rather than a single speaker.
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
OUT_DIR = ROOT / "assets" / "audio" / "crowd"

# (filename, duration_seconds, prompt)
CROWD_CLIPS = [
    ("el_crowd_gasp.mp3", 3.5,
     "Large football stadium crowd letting out a sudden collective gasp of shock and disappointment after a close missed shot, thousands of spectators, natural stadium reverb"),
    ("el_crowd_boo_intense.mp3", 5.0,
     "Thousands of football fans in a packed stadium loudly booing and whistling in unison at an opponent penalty kick, tense stadium atmosphere, natural reverb"),
    ("el_crowd_chant_rhythm.mp3", 6.5,
     "Thousands of football supporters in a packed stadium doing synchronized rhythmic clapping and distant wordless stadium chanting together, wide outdoor stadium acoustics"),
    ("el_crowd_chant_anthem.mp3", 7.0,
     "Large international football stadium crowd singing a warm atmospheric wordless stadium chant before kickoff, thousands of voices blended together with distant stadium reverb"),
    ("el_crowd_goal_erupt.mp3", 6.0,
     "Massive fifty thousand fan football stadium erupting into a deafening roar, cheering, shouting and thunderous applause when the home team scores a goal, broadcast crowd mic"),
    ("el_crowd_disappointed.mp3", 4.5,
     "Large home football stadium crowd letting out a collective deflated groan, sighs and subdued disappointed murmur after conceding an opponent goal, realistic stadium acoustics"),
    ("el_crowd_anticipation.mp3", 4.5,
     "Football stadium crowd gradually rising in excited anticipation, loud shouting and swelling noise as the home team attacks inside the penalty area, live broadcast ambience"),
    ("el_crowd_applause_save.mp3", 4.0,
     "Packed football stadium crowd bursting into loud appreciative applause and impressed cheering after a spectacular goalkeeper save, natural outdoor stadium acoustics"),
    ("el_crowd_celebration_chant.mp3", 6.0,
     "Euphoric football supporters in a huge stadium chanting rhythmically, clapping and cheering in sustained celebration after a goal, wide broadcast stadium crowd mix"),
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


def generate_sfx(api_key: str, prompt: str, duration: float, out_path: Path) -> int:
    url = "https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_96"
    payload = json.dumps({
        "text": prompt,
        "duration_seconds": duration,
        "prompt_influence": 0.45,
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
    with urllib.request.urlopen(req, timeout=45) as resp:
        audio = resp.read()
    if len(audio) < 1024:
        raise RuntimeError(f"Audio too small ({len(audio)} bytes)")
    tmp = out_path.with_suffix(".mp3.tmp")
    tmp.write_bytes(audio)
    tmp.replace(out_path)
    return len(audio)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--force", action="store_true")
    args = ap.parse_args()

    api_key = load_api_key()
    if not api_key:
        print("ERROR: ELEVENLABS_API_KEY not found in environment or .env", file=sys.stderr)
        return 1

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    print(f"Generating {len(CROWD_CLIPS)} ElevenLabs Sound Generation crowd assets into {OUT_DIR}...")
    done, skipped, total_bytes = 0, 0, 0
    for idx, (fname, dur, prompt) in enumerate(CROWD_CLIPS, 1):
        out_path = OUT_DIR / fname
        if out_path.exists() and out_path.stat().st_size > 1024 and not args.force:
            skipped += 1
            total_bytes += out_path.stat().st_size
            continue
        for attempt in range(3):
            try:
                sz = generate_sfx(api_key, prompt, dur, out_path)
                done += 1
                total_bytes += sz
                print(f"  [{idx:02d}/{len(CROWD_CLIPS)}] OK {fname} ({sz // 1024} KB)")
                break
            except urllib.error.HTTPError as e:
                body = e.read().decode("utf-8", errors="ignore")[:220]
                if e.code == 429 and attempt < 2:
                    time.sleep(2.5 * (attempt + 1))
                    continue
                print(f"  [{idx:02d}/{len(CROWD_CLIPS)}] HTTP {e.code} on {fname}: {body}", file=sys.stderr)
                return 1
            except Exception as e:
                if attempt < 2:
                    time.sleep(1.5)
                    continue
                print(f"  [{idx:02d}/{len(CROWD_CLIPS)}] ERR on {fname}: {e}", file=sys.stderr)
                return 1

    print(f"DONE: generated={done}, skipped={skipped}, total={len(CROWD_CLIPS)} ({total_bytes / 1024:.1f} KB)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
