# Testing

## Status

The XCTest and XCUITest sources exist, but **no test has been executed** in the
Windows environment where this repository was authored. There is no Xcode, iOS
simulator, or Swift toolchain here. No test is marked passed in this document.

Run the commands on macOS and retain the `.xcresult` evidence:

```bash
DESTINATION='platform=iOS Simulator,name=iPhone 16 Pro' \
  ./Scripts/run_tests.sh
```

The script runs:

1. `swift test` for the SwiftPM modules.
2. `xcodebuild test` with the shared `TGVisual` scheme, including unit, integration
   and UI test bundles.

It prints both exit statuses. A non-zero status is a failure, even if individual log
lines look successful.

## Unit tests (`Tests/UnitTests`)

| File | Coverage |
|---|---|
| `VisualRepositoryTests` | profile/gift CRUD, ordering, atomic demo credits/debits, no overdraw, reset isolation, persisted history. |
| `DatabaseSchemaTests` | all 17 tables, indexes, idempotent migration, transaction rollback, foreign-key rejection, integrity check. |
| `ThemeManagerTests` | four built-in themes, hex validation, selection persistence, custom save/delete, rejection of invalid themes. |
| `SecurityTests` | AES-GCM roundtrip, password envelope + wrong passphrase, deterministic PBKDF2, log redaction, path traversal, stable UUID, phone normalization. |
| `BackupArchiveCodecTests` | encrypted/unencrypted container roundtrip, wrong password, unsafe/duplicate paths, truncation, manifest JSON. |
| `TelegramMapperTests` | chat/message fixtures, attachments, protected/secret archive rejection, authorization/connection states. |
| `ArchiveRepositoryTests` | idempotent message save, sender/attachment filters, LIKE escaping, retention, size limit, account isolation. |
| `TestSupport` | in-memory database and fixture loader. |

The unit tests use synthetic data. They do not sign in to Telegram.

## Integration tests (`Tests/IntegrationTests`)

| File | Coverage |
|---|---|
| `BackupRestoreIntegrationTests` | create encrypted backup, reset visual/demo stores, restore, verify profile/gifts/balance/chats; wrong passphrase leaves data untouched. |
| `TDLibIntegrationTests` | credentials validation, explicit unavailable error when TDLib is not linked, manager state, error mapping. TDLib is skipped when linked because no personal account is used. |

These tests do not require a real Telegram account. A TDLib initialization test that
can run without credentials is included; it verifies failure behavior, not a session.

## UI tests (`Tests/UITests`)

The app recognizes debug-only launch arguments:

- `-UITestOnboarding` forces the onboarding screen.
- `-UITestLocalMode` forces local mode and skips Telegram.

`TGVisualUITests` covers onboarding visibility, main tab navigation, theme gallery
selection, creating a demo gift, Demo Studio starter scene, and opening Visual Editor.
They are deterministic and do not use Telegram.

The UI tests were not run here. They may require accessibility identifier or
navigation timing adjustments on a real simulator; do not pretend otherwise.

## What must be tested manually on macOS/device

1. `xcodebuild` Debug and Release builds, including the app target with all Features.
2. TDLib build for device + simulator; module import and dynamic linking.
3. Real authorization: phone → code → optional password → `getMe`.
4. Session restore after force-quit; logout; re-login.
5. Real chat list, pagination/history, send/edit/delete/forward/reaction.
6. Media download, cancellation, protected/secret chat rejection.
7. Reconnect after network loss and duplicate-message handling.
8. Archive with text only/media; protected and self-destruct content skipped.
9. Theme switching live across the entire app, Dynamic Type, VoiceOver.
10. Backup export, encryption, restore, wrong password, corrupt checksum.
11. Face ID/app lock and background privacy shield.
12. Memory/performance with large chat lists and message histories.
13. Signed archive → IPA export → installation on a registered device.
14. App Store privacy/export compliance answers.

## Test design constraints

- No real personal Telegram accounts in automated tests.
- No production API hash in fixtures or logs.
- Fixtures contain synthetic IDs and text only.
- A fake "passed" placeholder is not acceptable; tests must exercise the real code or
  skip explicitly with `XCTSkip` and a reason.
- The default build has TDLib disabled. Integration tests must not pretend that TDLib
  was initialized.

## Commands

```bash
# Package tests only
swift test

# One test
swift test --filter ThemeManagerTests

# Xcode test action
xcodebuild test \
  -project TGVisual.xcodeproj \
  -scheme TGVisual \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  -resultBundlePath Build/TestResults/TGVisual.xcresult

# Inspect results
xcrun xcresulttool get --path Build/TestResults/TGVisual.xcresult --format json
```

## Evidence policy

A pass requires:

- exit status 0 from the actual command;
- the `.xcresult` bundle showing the test ran;
- a build log with no ignored compilation errors;
- for IPA, a signed product whose profile/team/device match, not just a file named
  `*.ipa`.

If a test cannot run because TDLib, a simulator, a signing identity, or macOS is
missing, report it as **not run**. Do not convert absence of evidence into success.
