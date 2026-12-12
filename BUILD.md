# Build Guide

## Honest status

This repository was created on Windows. No Xcode build, Swift compile, TDLib link,
simulator run, or IPA signing has been performed in that environment. The commands
below are the intended macOS workflow and have not been executed here. A shell script
or static validator returning 0 is **not** evidence of a successful iOS build.

## 1. Host requirements

- macOS 14 or later recommended.
- A full Xcode installation (not only Command Line Tools). Xcode 16 or later is
  recommended because the project uses Swift 6 and Xcode 16 synchronized groups.
- `xcode-select -p` must point into Xcode.
- Homebrew packages for TDLib: `cmake`, `gperf`, `coreutils`.
- `git`, `rsync`, `make`.

Verify:

```bash
xcodebuild -version
swift --version
xcode-select -p
cmake --version
gperf --version
```

## 2. Why iOS 16.0

The deployment target is iOS 16.0. It covers `NavigationStack`, `ImageRenderer`,
`PhotosPicker`/file import APIs, modern SwiftUI layout, and the concurrency features
used by the app. TDLib 1.8.71 itself supports older iOS versions, so the floor is set
by the application and SwiftUI APIs, not by TDLib. If a future dependency raises its
minimum, update `IPHONEOS_DEPLOYMENT_TARGET`, `Package.swift`, and the README
together and document the reason.

## 3. Build without TDLib (local studio)

This is the default and the only build that can be attempted before TDLib is compiled.

```bash
chmod +x Scripts/*.sh
./Scripts/bootstrap.sh
open TGVisual.xcodeproj
```

The app launches into onboarding/local mode. Telegram authorization returns an
explicit "TDLib is not linked" error. Themes, Visual Engine, Demo Studio, archive
settings and backup are available. No Telegram request is simulated.

`Config/TDLib.xcconfig` defaults to:

```
TDLIB_ENABLED = 0
```

The local Swift package builds independently:

```bash
swift build
swift test
```

`swift test` does not compile the app target's SwiftUI Features; it compiles the
SwiftPM modules and their tests on macOS.

## 4. Build TDLib (optional real Telegram)

Pinned version: **TDLib v1.8.71**. The build script clones the official repository
and uses its iOS example scripts. TDLib is not vendored as a binary.

```bash
brew install cmake gperf coreutils
./Scripts/build_tdlib.sh
```

The script:

1. Verifies macOS, Xcode, CMake, gperf, rsync and `grealpath`.
2. Clones `https://github.com/tdlib/td` at `v1.8.71` (override with `TD_REF`).
3. Generates TDLib source files with CMake.
4. Builds OpenSSL for iOS using the official Python-Apple-support helper.
5. Limits the official example to iOS device + simulator.
6. Copies `libtdjson.xcframework` and headers into `Vendor/tdlib/`.

This can take a long time and lots of disk space. The repository path must not
contain spaces; the official OpenSSL helper is known to fail in such paths.

### Link the XCFramework

In Xcode:

1. Select the `TGVisual` target → General.
2. Add `Vendor/tdlib/libtdjson.xcframework` to **Frameworks, Libraries, and Embedded
   Content**.
3. Set it to **Embed & Sign**.
4. In `Config/TDLib.xcconfig`, change `TDLIB_ENABLED = 0` to `TDLIB_ENABLED = 1`.
5. `Package.swift` automatically adds `TDLIB_AVAILABLE` and the CTDLib/header search
   paths to the `TGVisualTelegram` package target **when
   `Vendor/tdlib/libtdjson.xcframework` exists**. Reopen the project or reset package
   caches after building TDLib so Xcode re-evaluates the manifest.
6. Clean Build Folder, rebuild.

`TDLIB_ENABLED=1` activates the `TDLIB_AVAILABLE` Swift compilation condition and
`-ltdjson`. Without the framework, the link must fail; that is better than silently
claiming Telegram works.

### If the XCFramework is static

TDLib's official iOS example produces a dynamic `libtdjson.xcframework`. If you
build a static variant yourself, do not set Embed & Sign; link it instead and ensure
all transitive static dependencies (OpenSSL, zlib) are also linked. Do not add
unknown prebuilt binaries to this repository.

## 5. Telegram credentials

Create an application at <https://my.telegram.org/apps>. Then:

```bash
cp Config/Local.xcconfig.example Config/Local.xcconfig
$EDITOR Config/Local.xcconfig
```

```ini
TGVISUAL_API_ID = 12345678
TGVISUAL_API_HASH = 0123456789abcdef0123456789abcdef
```

`Config/Local.xcconfig` is ignored by Git. `Config/Info.plist` references the values
through build settings. The app never falls back to a built-in credential. Do not put
a phone number, login code, two-step password, or session key in this file.

## 6. Build commands

```bash
# Simulator debug, unsigned
./Scripts/build_debug.sh

# Device Release with a real team
TEAM_ID=YOURTEAMID ./Scripts/build_release.sh

# Tests
DESTINATION='platform=iOS Simulator,name=iPhone 16 Pro' ./Scripts/run_tests.sh

# Signed IPA
TEAM_ID=YOURTEAMID METHOD=development ./Scripts/export_ipa.sh
```

Alternatively:

```bash
xcodebuild -project TGVisual.xcodeproj \
  -scheme TGVisual \
  -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

## 7. Signing requirements

The repository contains **no** certificate, private key, provisioning profile, or
team identifier. Signing is performed only with the account owner's Apple Developer
materials:

- Apple Development certificate for development/device builds.
- Apple Distribution certificate for Ad Hoc/App Store.
- A provisioning profile that includes the target device UDIDs for development and
  Ad Hoc.
- The correct `DEVELOPMENT_TEAM`.
- A unique bundle identifier if `com.tgvisual.app` is already taken.

`Scripts/export_ipa.sh` checks `security find-identity -v -p codesigning`. If no
identity exists, it performs an unsigned archive and exits with status 10, listing
what is required. It never fabricates an IPA.

## 8. Common problems

| Symptom | Cause / action |
|---|---|
| `xcodebuild: error: SDK "iphoneos" cannot be located` | Xcode is not selected. `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`. |
| `No such module 'CTDLib'` with TDLIB_ENABLED=1 | Headers not present or `SWIFT_INCLUDE_PATHS` incorrect. Re-run `build_tdlib.sh` and verify `Vendor/tdlib/include/td/telegram/td_json_client.h`. |
| Linker cannot find `-ltdjson` | XCFramework not embedded/linked, or `Vendor/tdlib` missing. |
| App says TDLib is not linked | `TDLIB_ENABLED` is still 0, or the build cache predates the change. Clean Build Folder. |
| Telegram says "credentials are not configured" | `Config/Local.xcconfig` missing/empty, or build settings were not refreshed. |
| Code signing fails | No certificate/profile/team, bundle id conflict, or device not registered. This cannot be fixed in source. |
| UI test cannot find a simulator | Set `DESTINATION` to an installed simulator name/UDID. |
| `AppIcon` warning | The single 1024px icon is intentionally minimal; add all required marketing sizes before App Store submission. |
| `libtdjson` architecture mismatch | Build both device and simulator slices; do not copy a macOS dylib into an iOS target. |

## 9. Reproducibility

- `TD_REF` defaults to the reviewed tag `v1.8.71`.
- `Scripts/build_tdlib.sh` records the ref and build timestamp under
  `Vendor/tdlib/BUILD_INFO.txt`.
- `Package.resolved` is not needed because there are no remote Swift packages.
- All build products and logs are ignored by Git.

## 10. Build evidence policy

A build is considered successful only when the exact `xcodebuild` invocation exits
0 on macOS and its log is retained. A test is considered passed only when XCTest
reports it as passed in an `.xcresult` bundle. This repository does not claim either
from a Windows host.
