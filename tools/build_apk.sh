#!/usr/bin/env bash
# Build a signed Android APK for Pixel Football 26.
# Usage:
#   ./tools/build_apk.sh                  # build pixel-football-26.apk
#   ./tools/build_apk.sh --install        # build + install over USB via adb
#   ./tools/build_apk.sh --skip-tests     # skip headless lua tests
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

INSTALL=false
SKIP_TESTS=false
BASE_APK=""

for arg in "$@"; do
  case "$arg" in
    --install)    INSTALL=true ;;
    --skip-tests) SKIP_TESTS=true ;;
    *.apk)        BASE_APK="$arg" ;;
    *)            echo "Unknown option: $arg"; exit 1 ;;
  esac
done

# 1. Locate base LÖVE Android embed APK
if [ -z "$BASE_APK" ]; then
  for cand in \
    "$ROOT/tools/love-11.5-android-embed-norecording.apk" \
    "$ROOT/tools/love-11.5-android-embed.apk" \
    "$HOME/Downloads/love-11.5-android-embed-norecording.apk" \
    "$HOME/Downloads/love-11.5-android-embed.apk"; do
    if [ -f "$cand" ]; then BASE_APK="$cand"; break; fi
  done
fi
if [ -z "$BASE_APK" ] || [ ! -f "$BASE_APK" ]; then
  echo "ERROR: Could not find love-11.5-android-embed*.apk in tools/ or ~/Downloads/."
  echo "Download from https://github.com/love2d/love-android/releases or pass path as argument."
  exit 1
fi

# 2. Locate Android build-tools
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
BT="$(ls -d "$SDK"/build-tools/* 2>/dev/null | sort -V | tail -n 1 || true)"
if [ -z "$BT" ] || [ ! -x "$BT/apksigner" ]; then
  echo "ERROR: Android build-tools not found in $SDK/build-tools"
  exit 1
fi
command -v apktool >/dev/null || { echo "ERROR: apktool not found (brew install apktool)"; exit 1; }

# 3. Optional headless test check
if [ "$SKIP_TESTS" = false ] && command -v luajit >/dev/null; then
  echo "==> Running headless tests..."
  luajit tests/run.lua
fi

# 4. Bundle fresh pixelcup.love
echo "==> Bundling pixelcup.love..."
rm -f "$ROOT/pixelcup.love"
zip -9 -r "$ROOT/pixelcup.love" conf.lua main.lua engine src assets -x "*.DS_Store" >/dev/null

# 5. Decode, embed game.love, set app label, rebuild, align, sign
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "==> Decoding $(basename "$BASE_APK")..."
apktool d -s -o "$TMP/decoded" "$BASE_APK" >/dev/null
mkdir -p "$TMP/decoded/assets"
cp "$ROOT/pixelcup.love" "$TMP/decoded/assets/game.love"
sed -i '' 's/android:label="LÖVE for Android"/android:label="Pixel Football 26"/g' "$TMP/decoded/AndroidManifest.xml"

# Replace Android launcher icons with custom Pixel Football 26 crest (assets/icon.png)
if [ -f "$ROOT/assets/icon.png" ] && command -v ffmpeg >/dev/null; then
  echo "==> Embedding custom app icon (assets/icon.png)..."
  for pair in "mdpi:48" "hdpi:72" "xhdpi:96" "xxhdpi:144" "xxxhdpi:192"; do
    dpi="${pair%%:*}"
    sz="${pair##*:}"
    for dir in "$TMP/decoded/res/drawable-$dpi" "$TMP/decoded/res/drawable-${dpi}-v4"; do
      if [ -f "$dir/love.png" ]; then
        ffmpeg -y -v error -i "$ROOT/assets/icon.png" -vf "scale=${sz}:${sz}:flags=neighbor" "$dir/love.png"
      fi
    done
  done
fi

echo "==> Rebuilding APK..."
apktool b -o "$TMP/unsigned.apk" "$TMP/decoded" >/dev/null
"$BT/zipalign" -f -p 4 "$TMP/unsigned.apk" "$TMP/aligned.apk"

# Persistent keystore so repeat installs update smoothly on Android without uninstalling
KEYSTORE="$HOME/.pixelcup_debug.keystore"
if [ ! -f "$KEYSTORE" ]; then
  echo "==> Creating persistent signing keystore at $KEYSTORE..."
  keytool -genkey -v -keystore "$KEYSTORE" -alias pixelcup \
    -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass android -keypass android -dname "CN=Pixel Football 26" >/dev/null 2>&1
fi

OUT="$ROOT/pixel-football-26.apk"
echo "==> Signing $OUT..."
"$BT/apksigner" sign --ks "$KEYSTORE" --ks-pass pass:android --out "$OUT" "$TMP/aligned.apk"
"$BT/apksigner" verify "$OUT"

echo "==> DONE: $OUT ($(du -h "$OUT" | cut -f1))"

if [ "$INSTALL" = true ]; then
  echo "==> Installing via adb..."
  adb install -r "$OUT"
fi
