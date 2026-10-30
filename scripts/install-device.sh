#!/usr/bin/env bash
# Build Flux Keyboard and install it on a connected iPhone.
#
# Usage: scripts/install-device.sh [device-udid]
#   DEVELOPMENT_TEAM=XXXXXXXXXX  signing team (default: Personal Team below)
#   APP_GROUPS=1                 keep App Group entitlements (needs a paid team)
#
# Free Personal Teams can't use App Groups, so by default the entitlements are
# dropped: the keyboard works, but settings made in the app don't reach it.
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

ENTITLEMENTS=()
if [[ "${APP_GROUPS:-0}" != "1" ]]; then
  ENTITLEMENTS=(CODE_SIGN_ENTITLEMENTS=)
fi

echo "Building for $DEVICE (team $TEAM)..."
xcodebuild -project FluxKeyboard.xcodeproj -scheme FluxKeyboard \
  -destination "id=$DEVICE" -derivedDataPath build/Device \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM" ${ENTITLEMENTS[@]+"${ENTITLEMENTS[@]}"} \
  -quiet build

echo "Installing..."
xcrun devicectl device install app --device "$DEVICE" \
  build/Device/Build/Products/Debug-iphoneos/FluxKeyboard.app >/dev/null

xcrun devicectl device process launch --device "$DEVICE" com.ahmedsalama.flux >/dev/null
echo "Installed and launched Flux Keyboard."
