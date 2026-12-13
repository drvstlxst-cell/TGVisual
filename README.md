# TG VISUAL

**An independent Telegram client for iPhone with a separate, local-only visual layer.**

TG VISUAL is not a Telegram theme and not a Figma prototype. It is a Swift 6 / SwiftUI
application that talks to Telegram through TDLib and stores every visual modification
in its own SQLite database. Real Telegram data and demonstration data never share a
model.

> ## Build status — read this first
>
> The project has been compiled by **GitHub Actions macOS runners**. The CI built
> official TDLib v1.8.71 for iOS, linked it with `TDLIB_ENABLED=1`, verified that
> `Frameworks/libtdjson.dylib` is embedded, and produced an **unsigned** IPA artifact:
>
> - TDLib build: run **#9**, artifact `tdlib-1.8.71-ios-device` (10.9 MB)
> - Telegram app build: run **#15**, artifact
>   `TGVisual-Telegram-unsigned-ipa` (12.3 MB)
> - Details: [`docs/REAL_TELEGRAM_BUILD.md`](docs/REAL_TELEGRAM_BUILD.md)
>
> It has **not** been installed or authorized on a real iPhone in this environment,
> and it is **not signed**. Runtime Telegram authorization, chat loading, and message
> delivery are therefore still unverified. Do not treat a successful compile as a
> runtime test.
>
> TDLib is intentionally **not vendored** as an opaque binary; `Scripts/build_tdlib.sh`
> builds the official `tdlib/td` v1.8.71 source on macOS. The default Xcode build still
> has TDLib disabled; CI sets `TDLIB_ENABLED=1` explicitly.

---

## What TG VISUAL is

- A **real Telegram client** built on TDLib's JSON C interface: phone/code/password
  authorization, chats, messages, media, contacts and the current profile.
- A **local Visual Engine**: display-only profile overrides, demonstration gifts,
  demonstration Stars, visual Premium, levels and badges.
- A **Demo Studio**: fictitious profiles, chats and messages with permanent `DEMO`
  markings, watermarked PNG export, and no path to Telegram.
- A **Message Archive**: explicitly user-initiated local copies of ordinary messages
  that Telegram permits to be saved; secret and protected content is rejected.
- A **theme engine** with Dark Purple, Pure Black, Minimal Light, Graphite and a
  custom-theme builder, applied without restarting.
- **Encrypted backup/restore** with a manifest and SHA-256 checksums.

## What this repository is not

- It is not a way to change real Telegram gifts, Stars, Premium, levels, badges or
  another user's profile. No such API is called.
- It does not spoof read receipts, presence, secret chats, or self-destructing content.
- It does not ship certificates, provisioning profiles, API credentials, or a
  prebuilt IPA.
- It is not a UI-only mock. The Telegram path uses documented TDLib requests, but it
  has not been runtime-verified in this environment.

---

## Requirements

| Component | Requirement |
|---|---|
| Host | macOS with a full Xcode installation (Xcode 16 or later recommended) |
| Language | Swift 6, strict concurrency |
| Deployment | iOS 16.0+ (TDLib 1.8.71 supports it; see `BUILD.md`) |
| UI | SwiftUI, UIKit where media/activity controllers require it |
| Telegram | TDLib v1.8.71, official source, built for iOS |
| Local data | SQLite 3 (system) |
| Secrets | Keychain, CryptoKit |
| Tests | XCTest, XCUITest |
| Build dependencies for TDLib | CMake, gperf, coreutils, git, rsync, Xcode |

No third-party runtime package is required. SwiftData was evaluated but not used:
SQLite is already the transactional source of truth for visual data, and adding a
second persistence stack would duplicate stores. See `ARCHITECTURE.md`.

---

## Quick start

```bash
git clone <this-repository> TGVisual
cd TGVisual
chmod +x Scripts/*.sh

# macOS: verifies tools, creates Config/Local.xcconfig, runs static validation.
./Scripts/bootstrap.sh

# Put your own Telegram application credentials in Config/Local.xcconfig:
# TGVISUAL_API_ID = 12345678
# TGVISUAL_API_HASH = 0123456789abcdef0123456789abcdef

open TGVisual.xcodeproj
```

The default build has **no TDLib**. It is useful for working on the UI, themes,
Visual Engine, Demo Studio, archive, and backup. Telegram login is explicitly
unavailable. To enable it:

```bash
./Scripts/build_tdlib.sh
```

Then follow the printed Xcode steps and set `TDLIB_ENABLED = 1` in
`Config/TDLib.xcconfig`. TDLib compilation is a long operation and is not performed
by this repository's default build.

### Telegram API credentials

1. Sign in at <https://my.telegram.org/apps> with your own Telegram account.
2. Create an application and copy its `api_id` and `api_hash`.
3. Put them in `Config/Local.xcconfig` (ignored by Git), never in source.
4. These credentials identify your application. They are not a user session and
   must not be confused with a phone number, login code, or two-step password.

The app never logs in automatically, never accepts Telegram's terms on your behalf,
and does not implement account registration. If Telegram asks for registration, use
an official client first.

---

## Build

```bash
./Scripts/build_debug.sh                 # simulator, no signing by default
DESTINATION='generic/platform=iOS' \
  TEAM_ID=YOURTEAMID ./Scripts/build_release.sh

./Scripts/run_tests.sh                   # SwiftPM + Xcode tests, simulator
TEAM_ID=YOURTEAMID METHOD=development \
  ./Scripts/export_ipa.sh                # only with a real identity/profile
```

`export_ipa.sh` checks the toolchain, project, scheme, TDLib configuration, signing
identities and team. If no certificate exists, it performs an unsigned archive,
**does not invent an IPA**, and exits with the exact list of items the Apple
Developer account owner must provide.

A signed IPA is bound to its provisioning profile and registered devices. It cannot
be installed on arbitrary iPhones. See `INSTALLATION.md`. For building from Windows
10 through a macOS CI runner and re-signing with Sideloadly, see
[`docs/WINDOWS_IPA.md`](docs/WINDOWS_IPA.md).

## Test

The test sources are real XCTest/XCUITest targets, but **they were not executed in
this Windows environment**. Do not claim a pass until `./Scripts/run_tests.sh`
returns 0 and the `.xcresult` bundle is inspected. Tests include:

- SQLite schema, migrations, transactions, foreign keys, integrity check.
- Visual repository, history undo/redo, demo data, archive filters and limits.
- Theme selection, custom themes, validation, backup codec and encryption.
- TDLib mapping from fixture JSON; explicit failure when TDLib is not linked.
- Full encrypted backup → reset → restore integration.
- UI: onboarding, tab navigation, themes, gift creation, Demo Studio, Visual Editor.

No personal Telegram account is used in automated tests.

---

## Demonstration vs real data

| Capability | Source | Telegram API? |
|---|---|---|
| Chats, messages, contacts, profile | TDLib | Read/write where Telegram permits |
| Send/edit/delete/reply/forward/reaction | TDLib | Yes, within account permissions |
| Local display name, bio, avatar, Premium badge, level, badges | SQLite `visual_*` tables | **Never** |
| Demonstration gifts and Stars | SQLite, source `.demoObject` | **Never** |
| Demo Studio profiles/chats/messages | SQLite, source `.demoObject` | **Never** |
| Message archive | SQLite after explicit user action | Read only; eligibility enforced |
| Themes/presets/backups | SQLite + files | **Never** |

Every demonstration object carries `isDemo = true`, a visible `DEMO` badge, and a
disclosure. Demo exports burn `DEMO · TG VISUAL` into the rendered PNG; there is no
API to remove it.

---

## Architecture at a glance

```
TDLib ──► Telegram repositories ──► domain models ──┐
                                                    ├──► Presentation mapping ──► SwiftUI
SQLite ─► VisualRepository ───────► visual models ──┘
```

- `Config/` — branding, build channel, feature flags, theme defaults.
- `Core/` — domain protocols, errors, logging, design system, utilities.
- `Data/` — SQLite, migrations, repositories, media storage.
- `Telegram/` — TDLib C bridge, auth, updates, chats/messages/users/media.
- `VisualEngine/` — visual repository, overrides, history, demo data, backup.
- `Security/` — Keychain, AES-GCM/PBKDF2, privacy, file inspection, redaction.
- `Features/` — screens and view models.
- `Tests/` — unit, integration, UI, fixtures.
- `Scripts/` — bootstrap, TDLib build, build, test, IPA export, validation.

Real data → Telegram Repository → domain models → UI.  
Local visual data → Visual Repository → visual models → UI.  
They are merged only by presentation mapping, never mutated into one another.

Detailed: [ARCHITECTURE.md](ARCHITECTURE.md),
[TELEGRAM_INTEGRATION.md](TELEGRAM_INTEGRATION.md),
[DATABASE.md](DATABASE.md), [SECURITY.md](SECURITY.md).

---

## Real Telegram status

Implemented in source against documented TDLib methods:

- Authorization state machine: phone, code, cloud password, logout, session restore.
- `getChats` / `loadChats` / `getChat` / `searchChats`.
- `getChatHistory`, `sendMessage`, `editMessageText`, `deleteMessages`,
  `forwardMessages`, `addMessageReaction`, `viewMessages`.
- `getMe`, `getUser`, `getUserFullInfo`, `getContacts`.
- `downloadFile` / `getFile` / `cancelDownloadFile` on demand.
- Update handling and reconnect-safe state mapping.

Not claimed as verified:

- Real login, real account data, real message delivery, or session restore on a device.
- Installation of the unsigned artifact after Sideloadly re-signing.
- Real Telegram Gifts (the Gifts tab is still the local demonstration editor).
- Voice/video calls (feature flag off; no fake call UI).
- Multiple simultaneous TDLib sessions (one active session per app process).
- Secret chats are deliberately not archived or manipulated.

See `TELEGRAM_INTEGRATION.md` for exact method mapping and limitations.

---

## Security posture

- Telegram API credentials come from a local build setting or runtime Keychain entry, not source.
- TDLib database encryption key and app secrets live in Keychain.
- Backup passphrase uses PBKDF2-HMAC-SHA256 then AES-GCM; the passphrase is not stored.
- Logs are redacted for phones, codes, emails, tokens, passwords and API hashes.
- Imported media is size-limited, type-filtered, signature-checked and stored under
  a generated filename.
- Archive rejects protected/secret/self-destructing content and honors retention/size.
- No analytics, no custom backend, no message content upload.
- Backup excludes Telegram sessions, Keychain material, phone numbers and API hashes.

Security is not a proof of absolute safety. See [SECURITY.md](SECURITY.md).

---

## Project layout

```
TGVisual/
├── TGVisual.xcodeproj
├── Package.swift
├── README.md / ARCHITECTURE.md / BUILD.md / INSTALLATION.md
├── SECURITY.md / TELEGRAM_INTEGRATION.md / DATABASE.md / TESTING.md
├── CHANGELOG.md / LICENSES.md
├── Config/ App/ Core/ Data/ Telegram/ VisualEngine/ Features/
├── Security/ Resources/ Tests/ Scripts/ docs/
```

`Config/`, `Core/`, `Data/`, `Telegram/`, `VisualEngine/`, `Security/` are SwiftPM
modules. The iOS app target is built by `TGVisual.xcodeproj` and links those modules.
`Features/` and `App/` are compiled into the app target.

---

## Known limitations

1. **No build/IPA was produced here.** The host is Windows; Xcode and iOS SDKs are
   unavailable. This is a hard environmental limitation, not a skipped step.
2. **TDLib is not vendored.** It must be built from official source on macOS.
3. **TDLib requests are unverified at runtime.** Method names and payload shapes follow
   TDLib 1.8.71 documentation, but no live account was used in this environment.
4. **Calls are not implemented.** Feature flag is off. No fictitious call screen.
5. **One Telegram session at a time.** Accounts are stored separately, but switching
   means signing out and authorizing another account; simultaneous clients are not wired.
6. **Archive media import from TDLib** depends on TDLib providing a usable local file
   extension; media failures are reported and text is still archived.
7. **Encrypted archive format is custom**, not ZIP. It is a single file containing
   `manifest.json`, `data.json`, and separate media entries with checksums.
8. **UI tests were not run**; their launch arguments force local mode/onboarding for
   deterministic navigation but cannot substitute for a device run.

---

## License

The TG VISUAL source is MIT licensed. TDLib is Boost Software License 1.0, and
OpenSSL (built as a TDLib dependency) is Apache License 2.0. If you distribute a
binary linked with TDLib, retain its copyright and license notices and comply with
the Boost and OpenSSL terms. See [LICENSES.md](LICENSES.md).

Telegram is a trademark of Telegram Messenger LLP. TG VISUAL is an independent
client, not affiliated with or endorsed by Telegram. You are responsible for
complying with Telegram's API Terms of Service and applicable law.
