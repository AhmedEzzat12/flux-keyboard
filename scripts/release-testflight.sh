#!/usr/bin/env bash
# Builds the App Store version of Flux Keyboard (app + keyboard extension) and, with UPLOAD=1, sends it to
# App Store Connect, where it appears in TestFlight after processing.
#   scripts/release-testflight.sh             # archive + export build/appstore/export/FluxKeyboard.ipa
#   UPLOAD=1 scripts/release-testflight.sh    # archive + upload to App Store Connect (TestFlight)
# Needs the paid team (DEVELOPMENT_TEAM, default TY4UW6A985) and the app record for com.zod.flux in App Store
# Connect. Signing uses the Apple ID in Xcode → Settings → Accounts, or an App Store Connect API key:
#   ASC_KEY_ID=… ASC_ISSUER_ID=… ASC_KEY_PATH=~/…/AuthKey_….p8
# Version: the VERSION file; build number: the commit count (must be higher than every earlier upload).
# Uses the full entitlements (App Group + Keychain sharing), unlike the free-account install script.
set -euo pipefail
cd "$(dirname "$0")/.."

# Untracked files don't go into the build, so only tracked changes block a release.
if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  echo "The working tree has uncommitted changes: commit first, so the build number matches a commit." >&2
  exit 1
fi

TEAM="${DEVELOPMENT_TEAM:-TY4UW6A985}"
VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD="$(git rev-list --count HEAD)"
OUT="build/appstore"
ARCHIVE="$OUT/FluxKeyboard.xcarchive"
AUTH=()
if [[ -n "${ASC_KEY_ID:-}" ]]; then
  AUTH=(-authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID" -authenticationKeyPath "$ASC_KEY_PATH")
fi

EXPORT_DIR="$(mktemp -d)"
EXPORT_OPTIONS="$EXPORT_DIR/ExportOptions.plist"
trap 'rm -rf "$EXPORT_DIR"' EXIT

xcodegen generate --quiet
rm -rf "$ARCHIVE" "$OUT/export"
echo "Archiving Flux Keyboard $VERSION ($BUILD), team $TEAM"
xcodebuild -project FluxKeyboard.xcodeproj -scheme FluxKeyboard -configuration Release \
  -destination "generic/platform=iOS" -archivePath "$ARCHIVE" -derivedDataPath build/AppStore \
  -allowProvisioningUpdates ${AUTH[@]+"${AUTH[@]}"} \
  DEVELOPMENT_TEAM="$TEAM" FLUX_ENT_SUFFIX="" MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" \
  archive -quiet

DESTINATION=export
[[ "${UPLOAD:-0}" == 1 ]] && DESTINATION=upload
cat > "$EXPORT_OPTIONS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$DESTINATION</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>$TEAM</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>uploadSymbols</key><true/>
</dict>
</plist>
PLIST
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT/export" -exportOptionsPlist "$EXPORT_OPTIONS" \
  -allowProvisioningUpdates ${AUTH[@]+"${AUTH[@]}"}

if [[ "$DESTINATION" == upload ]]; then
  echo "Uploaded Flux Keyboard $VERSION ($BUILD). It appears in App Store Connect → TestFlight after processing (10–30 min)."
else
  echo "Exported $OUT/export/FluxKeyboard.ipa. Upload with UPLOAD=1, or drag it into Apple's Transporter app."
fi
