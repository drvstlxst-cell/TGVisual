#!/bin/bash
# TG VISUAL bootstrap. This script never installs certificates and never invents
# signing identities. It verifies the host and prepares local configuration.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "TG VISUAL bootstrap"
echo "Repository: $ROOT"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "ERROR: an iOS app must be built on macOS with Xcode."
  echo "This repository contains the complete source, but no build is claimed on $(uname -s)."
  exit 2
fi

missing=0
for tool in xcodebuild swift git cmake; do
  if command -v "$tool" >/dev/null 2>&1; then
    echo "  ok  $tool -> $(command -v "$tool")"
  else
    echo "  MISSING $tool"
    missing=1
  fi
done
if [[ "$missing" -ne 0 ]]; then
  echo "Install Xcode from the App Store, select it with xcode-select, and install"
  echo "the TDLib build prerequisites listed in BUILD.md (Homebrew, cmake, gperf, coreutils)."
  exit 3
fi

xcodebuild -version
swift --version

if [[ ! -f Config/Local.xcconfig ]]; then
  cp Config/Local.xcconfig.example Config/Local.xcconfig
  echo "Created Config/Local.xcconfig from the example."
  echo "Add your own TGVisualAPIID and TGVisualAPIHash from https://my.telegram.org/apps."
else
  echo "Config/Local.xcconfig already exists; leaving it untouched."
fi

mkdir -p BuildLogs
bash ./Scripts/validate_project.sh | tee BuildLogs/bootstrap-validation.log

cat <<'EOF'

Next steps
----------
1. Fill in Config/Local.xcconfig with your own application credentials.
2. Optional real Telegram transport:
     ./Scripts/build_tdlib.sh
   Then follow the printed integration steps and set TDLIB_ENABLED = 1 in Config/TDLib.xcconfig.
3. Open TGVisual.xcodeproj, choose your team, and build.
4. Run:
     ./Scripts/run_tests.sh
     ./Scripts/export_ipa.sh
EOF
