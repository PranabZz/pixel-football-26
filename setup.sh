#!/usr/bin/env bash
# Pixel Football 26 — One-Command Cross-Platform Setup Script (Linux & macOS)
# Usage:
#   ./setup.sh                # install LÖVE 11.x, LuaJIT, Python3, verify assets & run tests
#   ./setup.sh --android      # also install apktool/ffmpeg & download LÖVE 11.5 Android embed APK
#   ./setup.sh --regen-audio  # regenerate ElevenLabs commentary & crowd MP3s (requires .env key)
#   ./setup.sh --skip-tests   # skip headless test verification
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

INSTALL_ANDROID=false
REGEN_AUDIO=false
SKIP_TESTS=false

for arg in "$@"; do
  case "$arg" in
    --android)     INSTALL_ANDROID=true ;;
    --regen-audio) REGEN_AUDIO=true ;;
    --skip-tests)  SKIP_TESTS=true ;;
    -h|--help)
      echo "Usage: ./setup.sh [--android] [--regen-audio] [--skip-tests]"
      exit 0 ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1 ;;
  esac
done

OS="$(uname -s)"
echo "==> Detected OS: $OS"

install_macos() {
  if ! command -v brew >/dev/null 2>&1; then
    echo "Homebrew not found. Install it from https://brew.sh and re-run ./setup.sh" >&2
    exit 1
  fi
  echo "==> Installing LÖVE, LuaJIT & tools via Homebrew..."
  brew list --cask love >/dev/null 2>&1 || brew install --cask love
  for pkg in luajit python3 curl; do
    command -v "$pkg" >/dev/null 2>&1 || brew install "$pkg"
  done
  if [ "$INSTALL_ANDROID" = true ]; then
    for pkg in apktool ffmpeg; do
      command -v "$pkg" >/dev/null 2>&1 || brew install "$pkg"
    done
  fi
  if ! command -v love >/dev/null 2>&1 && [ -x "/Applications/love.app/Contents/MacOS/love" ]; then
    echo "Tip: add LÖVE to PATH with:"
    echo '  export PATH="/Applications/love.app/Contents/MacOS:$PATH"'
  fi
}

install_linux() {
  local pkgs=(love luajit python3 curl zip unzip)
  if [ "$INSTALL_ANDROID" = true ]; then
    pkgs+=(ffmpeg)
  fi
  if command -v apt-get >/dev/null 2>&1; then
    echo "==> Installing dependencies via apt-get..."
    sudo apt-get update
    sudo apt-get install -y "${pkgs[@]}"
    if [ "$INSTALL_ANDROID" = true ]; then
      sudo apt-get install -y apktool android-tools-adb || true
    fi
  elif command -v dnf >/dev/null 2>&1; then
    echo "==> Installing dependencies via dnf..."
    sudo dnf install -y "${pkgs[@]}"
    if [ "$INSTALL_ANDROID" = true ]; then
      sudo dnf install -y android-tools || true
    fi
  elif command -v pacman >/dev/null 2>&1; then
    echo "==> Installing dependencies via pacman..."
    sudo pacman -Sy --needed --noconfirm "${pkgs[@]}"
    if [ "$INSTALL_ANDROID" = true ]; then
      sudo pacman -Sy --needed --noconfirm android-tools || true
    fi
  elif command -v zypper >/dev/null 2>&1; then
    echo "==> Installing dependencies via zypper..."
    sudo zypper install -y "${pkgs[@]}"
  else
    echo "Unsupported Linux package manager. Please install manually: love (11.x), luajit, python3, curl." >&2
    exit 1
  fi
}

case "$OS" in
  Darwin) install_macos ;;
  Linux)  install_linux ;;
  *)      echo "Unsupported OS: $OS (install LÖVE 11.x & LuaJIT manually)" >&2; exit 1 ;;
esac

# Optional Android base APK download (for ./tools/build_apk.sh)
if [ "$INSTALL_ANDROID" = true ]; then
  LOVE_APK="$ROOT/tools/love-11.5-android-embed-norecording.apk"
  if [ ! -f "$LOVE_APK" ]; then
    echo "==> Downloading LÖVE 11.5 Android embed APK..."
    curl -fL "https://github.com/love2d/love-android/releases/download/11.5a/love-11.5-android-embed-norecording.apk" \
      -o "$LOVE_APK" || echo "Warning: could not download base APK automatically; grab it from love-android releases."
  fi
fi

# Create local .env template if absent (never overwrites existing secrets!)
if [ ! -f "$ROOT/.env" ] && [ -f "$ROOT/.env.example" ]; then
  cp "$ROOT/.env.example" "$ROOT/.env"
  echo "==> Created .env from .env.example (optional: add ELEVENLABS_API_KEY for live TTS)."
fi

# Optional ElevenLabs commentary & crowd regeneration
if [ "$REGEN_AUDIO" = true ]; then
  echo "==> Regenerating ElevenLabs commentary & stadium crowd MP3 packs..."
  python3 "$ROOT/tools/generate_commentary.py"
  python3 "$ROOT/tools/generate_crowd.py"
fi

# Verify bundled assets are present
echo "==> Checking bundled assets..."
COMM_COUNT="$(find "$ROOT/assets/audio/commentary" -maxdepth 1 -name '*.mp3' 2>/dev/null | wc -l | tr -d ' ')"
CROWD_COUNT="$(find "$ROOT/assets/audio/crowd" -maxdepth 1 -name '*.mp3' 2>/dev/null | wc -l | tr -d ' ')"
VENUE_COUNT="$(find "$ROOT/assets/venues" -maxdepth 1 -name '*.png' 2>/dev/null | wc -l | tr -d ' ')"
BC_COUNT="$(find "$ROOT/assets/broadcast" -maxdepth 1 -name '*.png' 2>/dev/null | wc -l | tr -d ' ')"
echo "    Commentary MP3s: $COMM_COUNT | Crowd MP3s: $CROWD_COUNT | Venues: $VENUE_COUNT | Broadcast BGs: $BC_COUNT"

# Run headless verification test suite
if [ "$SKIP_TESTS" = false ] && command -v luajit >/dev/null 2>&1; then
  echo "==> Running headless verification tests..."
  luajit "$ROOT/tests/run.lua" | tail -n 10
fi

echo ""
echo "==> Setup complete! Launch the game with:"
if [ "$OS" = "Darwin" ] && ! command -v love >/dev/null 2>&1; then
  echo "    /Applications/love.app/Contents/MacOS/love ."
else
  echo "    love ."
fi
