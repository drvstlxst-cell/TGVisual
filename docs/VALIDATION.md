# Validation Record

This file records what was actually checked in the authoring environment. It is not a
build report and must not be read as one.

## Environment

- Host: Windows 10 (`Microsoft Windows NT 10.0.19045.0`).
- Xcode: not installed.
- Swift toolchain: not installed.
- iOS SDK / simulator: not available.
- TDLib: not built or linked.
- Signing identity / provisioning profile: not available.
- IPA: not produced.

## Checks that were actually run

| Check | Result |
|---|---|
| Static repository/schema validator (`Scripts/validate_project.py`) | Passed: 17 tables, 24 indexes, required files present, JSON/plist/scheme parsed, no placeholder TODO/FIXME, no signing material. |
| Swift syntax parse (tree-sitter Swift) | All Swift source files parsed without ERROR nodes. This is syntax only; it is not type checking. |
| SQLite schema execution | The embedded initial schema executed in an in-memory SQLite database; required tables and indexes were found. |
| Xcode project structure | `project.pbxproj` parsed as an OpenStep plist; four targets, one local package reference, six product dependencies and synchronized groups were present. |
| Info.plist / scheme XML | Parsed successfully. |
| Asset JSON | Parsed successfully. |
| Shell scripts | Not executed; hosts without `/bin/bash` cannot run them. `bash -n` was not available. |

## Checks that were **not** run

- `xcodebuild` Debug/Release.
- Swift type checking or compilation.
- TDLib build, linker integration, real authorization.
- XCTest/XCUITest execution.
- Simulator or device launch.
- Signed archive / IPA export / installation.
- App Store upload or TestFlight.

## Evidence policy

The absence of a failing build log is not evidence of a passing build. A claim of a
successful build, test, or IPA requires the corresponding macOS command to return 0
and the resulting log/`.xcresult`/signed product to be inspected. No such evidence
exists for this Windows-authored snapshot.

## Commands to reproduce the static checks

```bash
python3 Scripts/validate_project.py
```

On macOS, additionally:

```bash
chmod +x Scripts/*.sh
./Scripts/validate_project.sh
./Scripts/run_tests.sh
```
