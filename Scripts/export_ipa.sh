#!/bin/bash
# Export a signed IPA only when a real Apple signing identity and provisioning
# setup exist. With no certificate this script performs the builds it can and exits
# non-zero, explaining exactly what the Apple Developer account owner must provide.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

METHOD="${METHOD:-development}"
TEAM_ID="${TEAM_ID:-}"
SCHEME="${SCHEME:-TGVisual}"
BUNDLE_ID="${BUNDLE_ID:-com.tgvisual.app}"
LOG_DIR="$ROOT/BuildLogs"
ARCHIVE="$ROOT/Build/TGVisual.xcarchive"
EXPORT_DIR="$ROOT/Build/IPA-$METHOD"
REPORT="$LOG_DIR/export_report.txt"
mkdir -p "$LOG_DIR" "$ROOT/Build"
: > "$REPORT"

log() { echo "$*" | tee -a "$REPORT"; }
fail() { log "ERROR: $*"; exit 1; }

log "TG VISUAL IPA export"
log "Timestamp: $(date -u +%FT%TZ)"
log "Host: $(uname -s) $(uname -r)"

[[ "$(uname -s)" == "Darwin" ]] || fail "iOS IPA export requires macOS with Xcode."
command -v xcodebuild >/dev/null 2>&1 || fail "xcodebuild not found. Install Xcode and run xcode-select."
command -v security >/dev/null 2>&1 || fail "security tool not found."
[[ -d TGVisual.xcodeproj ]] || fail "TGVisual.xcodeproj is missing."
[[ -f TGVisual.xcodeproj/xcshareddata/xcschemes/$SCHEME.xcscheme ]] || fail "Shared scheme $SCHEME is missing."
[[ -f Config/Info.plist ]] || fail "Config/Info.plist is missing."
xcodebuild -version | tee -a "$REPORT"

if ! xcodebuild -list -project TGVisual.xcodeproj 2>/dev/null | grep -q "$SCHEME"; then
  fail "Scheme $SCHEME is not visible to xcodebuild."
fi
log "Scheme: $SCHEME"
log "Method: $METHOD"

if grep -qE '^TDLIB_ENABLED[[:space:]]*=[[:space:]]*1' Config/TDLib.xcconfig 2>/dev/null; then
  [[ -d Vendor/tdlib/libtdjson.xcframework ]] || fail "TDLIB_ENABLED=1 but Vendor/tdlib/libtdjson.xcframework is missing."
  log "TDLib: enabled and framework present"
else
  log "TDLib: not enabled. The IPA will run in local mode; Telegram login will be unavailable."
fi

if [[ ! -f Config/Local.xcconfig ]] || ! grep -qE '^TGVISUAL_API_ID[[:space:]]*=[[:space:]]*[0-9]+' Config/Local.xcconfig; then
  log "WARNING: Telegram API credentials are not configured. The app still builds; real Telegram login is unavailable."
fi

IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null || true)"
if ! echo "$IDENTITIES" | grep -qE '[0-9A-F]{40}'; then
  log "No code-signing identity found in the current keychain."
  log "Performing an unsigned Release archive to validate the project; no IPA can be produced."
  set +e
  xcodebuild archive \
    -project TGVisual.xcodeproj \
    -scheme "$SCHEME" \
    -configuration Release \
    -destination 'generic/platform=iOS' \
    -archivePath "$ARCHIVE" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO 2>&1 | tee "$LOG_DIR/archive_unsigned.log"
  status=${PIPESTATUS[0]}
  set -e
  if [[ $status -ne 0 ]]; then
    fail "The unsigned archive failed. See BuildLogs/archive_unsigned.log."
  fi
  log "Unsigned archive: $ARCHIVE"
  log "NO IPA WAS PRODUCED."
  log "Required from the Apple Developer account owner:"
  log "  - a valid Apple Development or Apple Distribution certificate in the login keychain"
  log "  - a provisioning profile containing the target device UDIDs (development/ad hoc)"
  log "  - DEVELOPMENT_TEAM, usually set with TEAM_ID=XXXXXXXXXX"
  log "Then rerun: TEAM_ID=XXXXXXXXXX METHOD=development ./Scripts/export_ipa.sh"
  exit 10
fi

[[ -n "$TEAM_ID" ]] || fail "A signing identity exists, but TEAM_ID is empty. Export requires an explicit Apple team id."
log "Signing identities available:"
echo "$IDENTITIES" | tee -a "$REPORT"

rm -rf "$ARCHIVE" "$EXPORT_DIR"
mkdir -p "$EXPORT_DIR"
EXPORT_OPTIONS="$LOG_DIR/ExportOptions.plist"
cat > "$EXPORT_OPTIONS" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>$METHOD</string>
    <key>destination</key>
    <string>export</string>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>teamID</key>
    <string>$TEAM_ID</string>
    <key>stripSwiftSymbols</key>
    <true/>
    <key>compileBitcode</key>
    <false/>
    <key>manageAppVersionAndBuildNumber</key>
    <false/>
</dict>
</plist>
EOF

log "Archiving..."
set +e
xcodebuild archive \
  -project TGVisual.xcodeproj \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  CODE_SIGN_STYLE=Automatic \
  PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" 2>&1 | tee "$LOG_DIR/archive.log"
status=${PIPESTATUS[0]}
set -e
[[ $status -eq 0 ]] || fail "Archive failed. See BuildLogs/archive.log. This usually means the certificate, profile, bundle id, or team is incorrect."
[[ -d "$ARCHIVE" ]] || fail "xcodebuild reported success but $ARCHIVE is missing."

log "Exporting IPA..."
set +e
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportPath "$EXPORT_DIR" \
  -exportOptionsPlist "$EXPORT_OPTIONS" \
  -allowProvisioningUpdates 2>&1 | tee "$LOG_DIR/export_ipa.log"
status=${PIPESTATUS[0]}
set -e
[[ $status -eq 0 ]] || fail "IPA export failed. See BuildLogs/export_ipa.log."

IPA="$(find "$EXPORT_DIR" -maxdepth 2 -name '*.ipa' -type f -print -quit)"
[[ -n "$IPA" && -f "$IPA" ]] || fail "Export completed without an IPA file."

SIZE="$(stat -f%z "$IPA" 2>/dev/null || echo unknown)"
log "IPA: $IPA"
log "Size: $SIZE bytes"
log "Signed with team: $TEAM_ID"
log "This IPA is signed for the provisioning profile used above; it is not installable on arbitrary iPhones."
log "Installation requires a registered device and a matching profile, via Xcode, Apple Configurator, or MDM."
exit 0
