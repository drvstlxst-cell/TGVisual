#!/bin/bash
# Debug build for the simulator (default) or a device destination.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

command -v xcodebuild >/dev/null 2>&1 || { echo "ERROR: xcodebuild not found; macOS/Xcode is required." >&2; exit 2; }
[[ -d TGVisual.xcodeproj ]] || { echo "ERROR: TGVisual.xcodeproj missing." >&2; exit 3; }

DESTINATION="${DESTINATION:-generic/platform=iOS Simulator}"
DERIVED="${DERIVED_DATA:-$ROOT/Build/DerivedData}"
LOG="$ROOT/BuildLogs/build_debug.log"
mkdir -p "$ROOT/BuildLogs" "$DERIVED"

echo "Debug build"
echo "Destination: $DESTINATION"
set +e
xcodebuild \
  -project TGVisual.xcodeproj \
  -scheme TGVisual \
  -configuration Debug \
  -destination "$DESTINATION" \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  build 2>&1 | tee "$LOG"
status=${PIPESTATUS[0]}
set -e
if [[ $status -ne 0 ]]; then
  echo "BUILD FAILED. Log: $LOG" >&2
  exit $status
fi
echo "BUILD SUCCEEDED. Log: $LOG"
