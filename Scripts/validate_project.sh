#!/bin/bash
# Static validation only. It never claims compilation or test success.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
STATUS=0

section() { printf '\n== %s ==\n' "$1"; }

section "Shell syntax"
for script in Scripts/*.sh; do
  if bash -n "$script"; then
    echo "  ok  $script"
  else
    echo "  FAIL $script"
    STATUS=1
  fi
done

section "Repository and schema"
PYTHON="${PYTHON:-python3}"
if ! command -v "$PYTHON" >/dev/null 2>&1; then
  PYTHON=python
fi
if command -v "$PYTHON" >/dev/null 2>&1; then
  "$PYTHON" Scripts/validate_project.py || STATUS=1
else
  echo "  WARN python3/python not found; schema/JSON checks skipped"
fi

section "Plist syntax"
if command -v plutil >/dev/null 2>&1; then
  while IFS= read -r -d '' file; do
    if plutil -lint "$file" >/dev/null; then echo "  ok  $file"; else echo "  FAIL $file"; STATUS=1; fi
  done < <(find Config -name '*.plist' -print0)
else
  echo "  WARN plutil not available (not macOS); XML was checked by validate_project.py"
fi

section "Swift package manifest"
if command -v swift >/dev/null 2>&1; then
  if swift package dump-package >/dev/null 2>&1; then
    echo "  ok  Package.swift parses"
  else
    echo "  FAIL Package.swift"
    STATUS=1
  fi
else
  echo "  WARN swift toolchain not available; package manifest not compiled"
fi

section "Xcode project"
if command -v xcodebuild >/dev/null 2>&1; then
  if xcodebuild -list -project TGVisual.xcodeproj >/dev/null 2>&1; then
    echo "  ok  xcodebuild can read the project"
  else
    echo "  FAIL xcodebuild cannot read the project"
    STATUS=1
  fi
else
  echo "  WARN xcodebuild not available; iOS compilation not attempted"
fi

section "Secret hygiene"
if find . -type f \( -name '*.p12' -o -name '*.mobileprovision' -o -name '*.cer' -o -name '*.key' \) -print -quit | grep -q .; then
  echo "  FAIL signing material found in repository"
  STATUS=1
else
  echo "  ok  no signing material found"
fi
if grep -RInE --include='*.swift' --include='*.xcconfig' 'TGVISUAL_API_HASH[[:space:]]*=[[:space:]]*["'"']?[0-9a-fA-F]{32}' . >/dev/null 2>&1; then
  echo "  FAIL a literal API hash appears in source/config"
  STATUS=1
else
  echo "  ok  no literal API hash found"
fi

echo
if [[ $STATUS -eq 0 ]]; then
  echo "VALIDATION PASSED (static only)."
  echo "This says nothing about compilation, TDLib linkage, UI tests, or IPA signing."
else
  echo "VALIDATION FAILED." >&2
fi
exit $STATUS
