#!/usr/bin/env bash
# ViPER4Mac — build and install script
#
# Usage:
#   ./installer.sh          # remove old install, build Release, install
#   ./installer.sh --no-open  # install without launching the app
#
# Requires: Xcode CLI tools, sudo for install steps

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

CONFIG="${CONFIG:-Release}"
ARCH="${ARCH:-x86_64}"
VERSION="${VERSION:-1.0.0}"
DRIVER_VERSION="${DRIVER_VERSION:-1.0.0}"

APP_NAME="ViPER4Mac.app"
DRIVER_NAME="ViPER4Mac.driver"

BUILD_DIR="$ROOT/build/$CONFIG"
APP_SRC="$BUILD_DIR/$APP_NAME"
DRIVER_SRC="$BUILD_DIR/$DRIVER_NAME"

APP_DST="/Applications/$APP_NAME"
DRIVER_DST="/Library/Audio/Plug-Ins/HAL/$DRIVER_NAME"

LIBASPL_A="$ROOT/Vendor/libASPL/build/Release/install/lib/libASPL.a"

OPEN_APP=1

usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

Remove any existing ViPER4Mac app/driver, build Release binaries, and install them.

Options:
  --no-open     Install without launching the app
  -h, --help    Show this help

Environment:
  CONFIG=$CONFIG
  ARCH=$ARCH
EOF
}

msg()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!>\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

need_cmd() {
    command -v "$1" >/dev/null 2>&1 || die "Missing required command: $1"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --no-open) OPEN_APP=0; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "Unknown option: $1 (try --help)" ;;
    esac
done

need_cmd xcodebuild
need_cmd codesign
need_cmd sudo

# ── 1. Stop running instance ──────────────────────────────────────
msg "Quitting ViPER4Mac if running..."
osascript -e 'tell application "ViPER4Mac" to quit' 2>/dev/null || true
sleep 1

# ── 2. Remove old install ─────────────────────────────────────────
msg "Removing previous app and driver..."
sudo rm -rf "$APP_DST" "$DRIVER_DST"

msg "Cleaning stale runtime files..."
sudo rm -f /tmp/viper4mac_ring.bin /tmp/viper4mac.pid 2>/dev/null || true

# ── 3. Build ──────────────────────────────────────────────────────
if [[ ! -f "$LIBASPL_A" ]]; then
    msg "libASPL not found — building dependency..."
    need_cmd make
    make -C "$ROOT/Vendor/libASPL" release_build
    if [[ -d "$ROOT/Vendor/libASPL/build/Release" ]]; then
        cmake --install "$ROOT/Vendor/libASPL/build/Release" \
            --prefix "$ROOT/Vendor/libASPL/build/Release/install" 2>/dev/null \
            || warn "cmake --install skipped (lib may already be usable)"
    fi
    [[ -f "$LIBASPL_A" ]] || die "libASPL build failed: $LIBASPL_A not found"
fi

msg "Building ViPER4Mac ($CONFIG, $ARCH)..."
make CONFIG="$CONFIG" ARCH="$ARCH" VERSION="$VERSION" DRIVER_VERSION="$DRIVER_VERSION" build

[[ -d "$APP_SRC" ]]    || die "App build missing: $APP_SRC"
[[ -d "$DRIVER_SRC" ]] || die "Driver build missing: $DRIVER_SRC"

# ── 4. Install ────────────────────────────────────────────────────
msg "Installing driver to $DRIVER_DST ..."
sudo cp -R "$DRIVER_SRC" "$DRIVER_DST"
sudo chown -R root:wheel "$DRIVER_DST"
sudo chmod -R 755 "$DRIVER_DST"
sudo xattr -cr "$DRIVER_DST"
sudo codesign -f -s - "$DRIVER_DST"

msg "Installing app to $APP_DST ..."
sudo rm -rf "$APP_DST"
sudo cp -R "$APP_SRC" "$APP_DST"

msg "Restarting coreaudiod..."
sudo killall coreaudiod 2>/dev/null || true
sleep 3
# Ensure SHM is accessible to the user-space app (driver runs as root).
sudo chmod 666 /tmp/viper4mac_ring.bin 2>/dev/null || true

if system_profiler SPAudioDataType 2>/dev/null | grep -q "ViPER4Mac"; then
    msg "Driver loaded successfully."
else
    warn "ViPER4Mac driver not visible yet — check /Library/Logs/ViPER4Mac/driver.log"
fi

if [[ "$OPEN_APP" -eq 1 ]]; then
    msg "Launching ViPER4Mac..."
    open "$APP_DST"
fi

msg "Installation complete."
