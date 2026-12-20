#!/usr/bin/env bash
# Runs the logic tests on an installed simulator (pass a UDID to choose one; default: the booted one).
set -euo pipefail
cd "$(dirname "$0")/.."
SIM="${1:-$(xcrun simctl list devices booted | grep -oE '[0-9A-F-]{36}' | head -1 || true)}"
[[ -n "$SIM" ]] || { echo "Boot a simulator first, or pass its UDID." >&2; exit 1; }
xcodegen generate --quiet
# Without "never", a failing test makes xcodebuild collect simulator diagnostics for ~10 minutes.
xcodebuild test -project FluxKeyboard.xcodeproj -scheme FluxKeyboardTests \
  -collect-test-diagnostics never -configuration "${CONFIGURATION:-Release}" ENABLE_TESTABILITY=YES \
  -destination "id=$SIM" -derivedDataPath build/Tests 2>&1 \
  | grep -E "error:|PERF|GLIDE|Test Case .*(passed|failed)|Executed|\*\* TEST" | grep -vE "exit code 0|UAFAssetProvider"
