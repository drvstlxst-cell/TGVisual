#!/bin/bash
# Build TDLib 1.8.71 for iOS device and simulator, following the official
# tdlib/td example. This is intentionally a long-running, explicit step.
#
# Requirements on macOS:
#   Xcode (full install), Xcode command line tools
#   Homebrew: brew install cmake gperf coreutils
#   git, rsync, make
#
# The repository does not ship a prebuilt third-party binary. It also does not
# enable TDLib in the default Xcode build; see Config/TDLib.xcconfig.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

TD_REF="${TD_REF:-v1.8.71}"
VENDOR="$ROOT/Vendor"
TD_SRC="$VENDOR/td"
TD_OUT="$VENDOR/tdlib"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "ERROR: TDLib iOS build requires macOS with Xcode." >&2
  exit 2
fi
if [[ "$ROOT" == *" "* ]]; then
  echo "ERROR: the TDLib OpenSSL helper does not support spaces in the repository path." >&2
  echo "Move the project to a path without spaces and retry." >&2
  exit 3
fi
for tool in xcodebuild git cmake make rsync grealpath gperf; do
  command -v "$tool" >/dev/null 2>&1 || { echo "ERROR: missing $tool. See BUILD.md." >&2; exit 4; }
done
xcode-select -p >/dev/null

mkdir -p "$VENDOR" BuildLogs
LOG="$ROOT/BuildLogs/build_tdlib.log"
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1
echo "TDLib build started at $(date -u +%FT%TZ)"
echo "Ref: $TD_REF"

if [[ ! -d "$TD_SRC/.git" ]]; then
  git clone --depth 1 --branch "$TD_REF" https://github.com/tdlib/td.git "$TD_SRC"
else
  echo "Using existing checkout at $TD_SRC"
fi

if [[ ! -f "$TD_SRC/native-build/td/generate/auto/td/telegram/td_api.h" ]]; then
  mkdir -p "$TD_SRC/native-build"
  (
    cd "$TD_SRC/native-build"
    cmake -DTD_GENERATE_SOURCE_FILES=ON ..
    cmake --build .
  )
fi

# The official example builds Apple platforms in addition to iOS. Limit both helper
# scripts to iOS so this step does not compile watchOS/tvOS/visionOS unnecessarily.
/usr/bin/sed -i '' 's/^platforms="macOS iOS watchOS tvOS visionOS"/platforms="iOS"/' "$TD_SRC/example/ios/build.sh"
/usr/bin/sed -i '' 's/^platforms="macOS iOS watchOS tvOS visionOS"/platforms="iOS"/' "$TD_SRC/example/ios/build-openssl.sh"

if [[ "${TD_IOS_DEVICE_ONLY:-0}" == "1" ]]; then
  echo "Building iOS device slice only (IPA mode)."
  /usr/bin/sed -i '' 's/simulators="0 1"/simulators="0"/g' "$TD_SRC/example/ios/build.sh"
  /usr/bin/sed -i '' 's/simulators="0 1"/simulators="0"/g' "$TD_SRC/example/ios/build-openssl.sh"
fi

(
  cd "$TD_SRC/example/ios"
  ./build-openssl.sh
  ./build.sh
)

FRAMEWORK="$TD_SRC/example/ios/tdjson/libtdjson.xcframework"
HEADERS="$TD_SRC/example/ios/tdjson/iOS/include"
if [[ ! -d "$FRAMEWORK" ]]; then
  echo "ERROR: build finished without $FRAMEWORK" >&2
  exit 5
fi
if [[ ! -d "$HEADERS" ]]; then
  echo "ERROR: build finished without iOS headers at $HEADERS" >&2
  exit 6
fi

rm -rf "$TD_OUT"
mkdir -p "$TD_OUT"
cp -R "$FRAMEWORK" "$TD_OUT/"
mkdir -p "$TD_OUT/include"
rsync -a "$HEADERS/" "$TD_OUT/include/"
echo "$TD_REF" > "$TD_OUT/VERSION"
echo "Built at $(date -u +%FT%TZ)" > "$TD_OUT/BUILD_INFO.txt"

if [[ ! -d "$TD_OUT/libtdjson.xcframework" ]]; then
  echo "ERROR: libtdjson.xcframework was not copied." >&2
  exit 7
fi

# XCFrameworks produced by the official dylib example can contain only metadata
# when the device install directory is not copied. Preserve the raw device dylib
# explicitly; the app links and embeds this file directly.
DEVICE_DYLIB="$TD_SRC/example/ios/install-iOS/lib/libtdjson.dylib"
if [[ ! -f "$DEVICE_DYLIB" ]]; then
  DEVICE_DYLIB="$(find "$TD_SRC/example/ios" -path '*/install-iOS/lib/libtdjson.dylib' -print -quit)"
fi
if [[ -z "${DEVICE_DYLIB:-}" || ! -f "$DEVICE_DYLIB" ]]; then
  echo "ERROR: device libtdjson.dylib was not produced." >&2
  find "$TD_SRC/example/ios" -maxdepth 3 -name 'libtdjson.dylib' -print >&2 || true
  exit 8
fi
mkdir -p "$TD_OUT/ios-arm64"
cp "$DEVICE_DYLIB" "$TD_OUT/ios-arm64/libtdjson.dylib"
install_name_tool -id @rpath/libtdjson.dylib "$TD_OUT/ios-arm64/libtdjson.dylib"
echo "Raw device dylib: $TD_OUT/ios-arm64/libtdjson.dylib"

cat <<'EOF'

TDLib build completed.
------------------------
Next, in Xcode:
  1. Open TGVisual.xcodeproj → TGVisual target → General.
  2. Add Vendor/tdlib/libtdjson.xcframework under "Frameworks, Libraries, and Embedded Content".
  3. Set the framework to "Embed & Sign".
  4. Edit Config/TDLib.xcconfig and set TDLIB_ENABLED = 1.
  5. Clean Build Folder and rebuild.
  6. Add your own Telegram application credentials in Config/Local.xcconfig.

The app will report "TDLib is not linked" until these steps are completed. That is
an explicit failure, not a simulated Telegram session.
EOF
