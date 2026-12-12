#!/bin/bash
# Release build. This is not an IPA export; use export_ipa.sh for signing.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

command -v xcodebuild >/dev/null 2>&1 || { echo "ERROR: xcodebuild not found; macOS/Xcode is required." >&2; exit 2; }
[[ -d TGVisual.xcodeproj ]] || { echo "ERROR: TGVisual.xcodeproj missing." >&2; exit 3; }

DERIVED="${DERIVED_DATA:-$ROOT/Build/DerivedDataRelease}"
LOG="$ROOT/BuildLogs/build_release.log"
mkdir -p "$ROOT/BuildLogs" "$DERIVED"
if [[ -n "${TEAM_ID:-}" ]]; then
  echo "Signing with team $TEAM_ID"
else
  echo "WARNING: TEAM_ID is not set. The Release build may fail at signing."
  echo "Set TEAM_ID=YOUR_TEAM_ID, or use export_ipa.sh once a certificate/profile exists."
fi

set +e
if [[ -n "${TEAM_ID:-}" ]]; then
  xcodebuild \
    -project TGVisual.xcodeproj \
    -scheme TGVisual \
    -configuration Release \
    -destination 'generic/platform=iOS' \
    -derivedDataPath "$DERIVED" \
    -allowProvisioningUpdates \
    DEVELOPMENT_TEAM="$TEAM_ID" \
    CODE_SIGN_STYLE=Automatic \
    build 2>&1 | tee "$LOG"
else
  xcodebuild \
    -project TGVisual.xcodeproj \
    -scheme TGVisual \
    -configuration Release \
    -destination 'generic/platform=iOS' \
    -derivedDataPath "$DERIVED" \
    build 2>&1 | tee "$LOG"
fi
status=${PIPESTATUS[0]}
set -e
if [[ $status -ne 0 ]]; then
  echo "RELEASE BUILD FAILED. Log: $LOG" >&2
  exit $status
fi
echo "RELEASE BUILD SUCCEEDED. Log: $LOG"
