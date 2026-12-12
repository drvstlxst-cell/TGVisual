#!/bin/bash
# Runs the Swift-package tests and then the Xcode test action on a simulator.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
command -v xcodebuild >/dev/null 2>&1 || { echo "ERROR: macOS/Xcode is required." >&2; exit 2; }
mkdir -p BuildLogs Build/TestResults

echo "== Swift package tests =="
set +e
swift test --package-path "$ROOT" 2>&1 | tee BuildLogs/swift_test.log
swift_status=${PIPESTATUS[0]}
set -e

DESTINATION="${DESTINATION:-platform=iOS Simulator,name=iPhone 16 Pro}"
RESULT="$ROOT/Build/TestResults/TGVisual-$(date -u +%Y%m%dT%H%M%SZ).xcresult"
echo "== Xcode tests =="
echo "Destination: $DESTINATION"
set +e
xcodebuild test \
  -project TGVisual.xcodeproj \
  -scheme TGVisual \
  -destination "$DESTINATION" \
  -derivedDataPath "$ROOT/Build/DerivedDataTests" \
  -resultBundlePath "$RESULT" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO 2>&1 | tee BuildLogs/xcode_test.log
xcode_status=${PIPESTATUS[0]}
set -e

cat <<EOF

Test result bundle: $RESULT
Swift package tests exit status: $swift_status
Xcode tests exit status: $xcode_status

If the simulator name is unavailable, set DESTINATION, for example:
  DESTINATION='platform=iOS Simulator,id=<UDID>' ./Scripts/run_tests.sh
No test is marked passed here unless its process actually returned 0.
EOF

if [[ $swift_status -ne 0 ]]; then exit $swift_status; fi
if [[ $xcode_status -ne 0 ]]; then exit $xcode_status; fi
