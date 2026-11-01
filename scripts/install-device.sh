#!/usr/bin/env bash
# Build Flux Keyboard and install it on a connected iPhone.
#
# Usage: scripts/install-device.sh [device-udid]
#   DEVELOPMENT_TEAM=XXXXXXXXXX  signing team (default: Personal Team below)
#   APP_GROUPS=1                 keep App Group entitlements (needs a paid team)
#   CONFIGURATION=Debug          debug build (default: Release)
#
# Free Personal Teams can't use App Groups, so by default the "-free" entitlements
# (Keychain sharing only) are used; settings sync through a private pasteboard instead.
# Free-team installs expire after 7 days; run this again to renew.
set -euo pipefail

cd "$(dirname "$0")/.."

TEAM="${DEVELOPMENT_TEAM:-TY4UW6A985}"
DEVICE="${1:-}"

if [[ -z "$DEVICE" ]]; then
  # First paired physical iPhone.
  DEVICE=$(xcrun devicectl list devices 2>/dev/null \
    | awk '/iPhone/ && /physical/ { for (i = 1; i <= NF; i++) if ($i ~ /^[0-9A-F]{8}-[0-9A-F]+$/) { print $i; exit } }')
fi
if [[ -z "$DEVICE" ]]; then
  echo "No paired iPhone found. Connect it and unlock it, or pass its UDID." >&2
  exit 1
fi

if [[ -n "$(command -v xcodegen)" ]]; then
  xcodegen generate --quiet
fi

# Free accounts can't use App Groups, but can share a Keychain group (used for saved cards).
SUFFIX="-free"
if [[ "${APP_GROUPS:-0}" == "1" ]]; then
  SUFFIX=""
fi

# Release: optimized Swift is several times faster than Debug, which matters for a keyboard on every key press.
CONFIG="${CONFIGURATION:-Release}"

echo "Building $CONFIG for $DEVICE (team $TEAM)..."
xcodebuild -project FluxKeyboard.xcodeproj -scheme FluxKeyboard -configuration "$CONFIG" \
  -destination "id=$DEVICE" -derivedDataPath build/Device \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM" FLUX_ENT_SUFFIX="$SUFFIX" \
  -quiet build

echo "Installing..."
xcrun devicectl device install app --device "$DEVICE" \
  "build/Device/Build/Products/$CONFIG-iphoneos/FluxKeyboard.app" >/dev/null

xcrun devicectl device process launch --device "$DEVICE" com.ahmedsalama.flux >/dev/null
echo "Installed and launched Flux Keyboard."
