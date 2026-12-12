# Security

## Scope and honesty

TG VISUAL handles account authorization, private messages, local visual data and
backups. This document describes the protections implemented in source. It is **not**
a security audit, and the code has not been run in this Windows environment. Do not
claim production security certification from this document.

## Threat model

Protected assets:

- Telegram session/authorization state and API credentials.
- Telegram message contents, contacts, phone numbers, chat titles.
- Local visual overrides, demo scenes, archived messages and imported media.
- Backup passphrases and encryption keys.
- The integrity of the local database and backup files.

Relevant adversaries:

- Someone with brief physical access to an unlocked device.
- A malicious or corrupted media/backup file.
- Accidental secret leakage through logs, backups, screenshots or Git.
- A compromised app container on a jailbroken device (outside the iOS security model).

Not defended against:

- A jailbroken device with kernel-level access.
- A malicious keyboard or system-level screen recorder.
- Telegram server-side compromise.
- Legal coercion to unlock the device.
- Side channels in UIKit/SwiftUI/system libraries.

## Telegram credentials and sessions

- `TGVisualAPIID` and `TGVisualAPIHash` are supplied through
  `Config/Local.xcconfig` and substituted into `Info.plist` at build time. No real
  value is in source control.
- The TDLib `database_encryption_key` is generated with `SecRandomCopyBytes`, encoded
  as base64, and stored in the Keychain under
  `telegram.database.key.v1`.
- TDLib stores its own session/database under Application Support. It is not copied
  into local backups.
- Phone numbers, login codes and two-step passwords are passed directly to TDLib.
  They are never persisted by the app and never logged.
- The app does not implement registration or accept Telegram's terms on the user's
  behalf.

## Keychain

`KeychainManager` uses `kSecClassGenericPassword` with
`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` by default and disables
synchronization. This keeps secrets out of iCloud Keychain and other devices.

The Keychain is available only while the device is unlocked after first unlock. A
full device restore may require re-authorization. Keychain behavior is enforced by
iOS, not by this app.

## Local database

- SQLite uses foreign keys, WAL, `synchronous=NORMAL`, `busy_timeout`, and
  `secure_delete=ON`.
- The database file is marked with iOS Data Protection
  `completeUntilFirstUserAuthentication` and lives in Application Support.
- The app does **not** claim whole-database encryption beyond iOS Data Protection.
  SQLite pages can remain in the filesystem after deletion; flash wear-leveling means
  "secure erase" cannot be absolutely guaranteed.
- TDLib's own local database is separately encrypted with the Keychain-held key.
- Schema changes use savepoint transactions and `PRAGMA user_version`. Integrity and
  foreign-key checks run after migration.
- A corrupt database produces an error; it is not silently wiped.

## Backups

- A backup is a single custom container: magic header, version, optional encrypted
  body, `manifest.json`, `data.json`, and media entries.
- Media files are stored separately from JSON inside the container and listed in the
  manifest with size and SHA-256.
- Password-based encryption uses PBKDF2-HMAC-SHA256 (120,000 rounds, random 16-byte
  salt) and AES-GCM with a random nonce. The passphrase is never stored.
- The manifest is verified before any write. Path traversal (`..`, absolute paths),
  duplicate paths, oversized entries, truncation, trailing data and checksum
  mismatches are rejected.
- The backup excludes Telegram sessions, Keychain values, API credentials, phone
  numbers and local account records.
- The archive option is explicit. The encrypted container still has a visible magic
  header and version; message contents are not visible without the passphrase.
- Passphrases are held in memory only for the operation. They are not logged.

PBKDF2 iteration count is a tradeoff; 120,000 may be slow on old devices. A future
release should benchmark and potentially move to a memory-hard KDF while preserving
the versioned envelope.

## Logs and diagnostics

`AppLogger` is the only logging facade. `DefaultLogRedactor` masks:

- phone-like strings,
- email addresses,
- `api_hash`, `token`, `password`, `passcode`, `secret` assignments,
- 5–6 digit codes.

Messages and metadata are redacted even in debug builds. The Diagnostics screen shows
build, schema, counts and TDLib linkage but no message content, phone numbers, API
hash or session key.

Third-party crash reporters/analytics are not included. The app does not send content
to a custom backend.

## Media import

- Imported files are limited to 25 MiB by default (configurable in `Info.plist`).
- Allowed types are images/animations/video/audio; HTML, PDF and SVG are rejected.
- Magic bytes are checked for PNG, JPEG, GIF, WebP, HEIF/AVIF-like `ftyp`, MP4/MOV
  `ftyp`, and Matroska.
- The stored filename is a generated UUID plus a sanitized extension.
- Destination paths are checked against the media root to prevent traversal.
- Imported files are copied atomically where possible and marked with Data Protection.
- A failed database insert deletes the copied file.
- Backup media is checksum-verified before installation.

A file that passes these checks can still be malicious to a decoder. iOS/ImageIO/AVKit
sandboxing remains relevant.

## Archive restrictions

The local archive is user-initiated. `TelegramMessage.isArchiveEligible` requires all
of:

- `can_be_saved == true` from TDLib,
- no `has_protected_content`,
- not a secret chat.

Messages with self-destructing content are expected to have `can_be_saved == false`;
the archive refuses them. The app does not attempt to recover messages it never
received, bypass restrictions, or preserve disappearing content.

Retention and size limits are enforced after archive operations. Deleting an archived
message removes its row; media cleanup is best-effort and may leave unreferenced
files until a full media reset.

## App lock and screenshots

- Optional Face ID/device-passcode lock (`PrivacyManager`).
- On background/inactive, a privacy shield is shown. If app lock is enabled, unlocking
  requires LocalAuthentication and the shield remains until successful.
- iOS may still capture the last frame in the app switcher before the shield renders;
  iOS does not provide a guaranteed screenshot-prevention API for normal apps.
- The app does not prevent screenshots or screen recording; it does not claim to.

## Network

- The app talks to Telegram through TDLib only. There is no custom backend, proxy, or
  analytics endpoint.
- TDLib performs its own encrypted transport to Telegram.
- API credentials are application identifiers, not user passwords, but they are still
  kept out of source control and backups.
- No certificate pinning is implemented; TDLib/Telegram transport security is used.
  Adding pinning would require maintaining Telegram certificate material and is not
  appropriate without a reviewed threat model.

## Export compliance

The app uses standard encryption (HTTPS through TDLib, AES-GCM for local backups).
Whether an export exemption applies depends on your distribution and jurisdiction.
This repository does not make that legal determination. Answer App Store Connect's
export-compliance questions accurately for your build.

## Known security gaps

1. No independent audit or penetration test.
2. Visual SQLite database is protected by iOS Data Protection, not app-level
   encryption.
3. "Secure deletion" cannot be guaranteed on flash storage.
4. PBKDF2 parameters are versioned but not yet benchmarked on all supported devices.
5. Media decoders can have unknown vulnerabilities; imports are limited but not
   malware-scanned.
6. The app does not prevent screenshots.
7. UI tests and runtime permission flows have not been executed here.
8. A full local reset does not erase TDLib's session; sign out separately.

## Reporting a vulnerability

Do not open a public issue containing phone numbers, codes, session keys, API hashes,
private messages or signing material. Provide a minimal reproduction with synthetic
data to the repository owner through a private channel. Rotate any exposed Telegram
API credentials and terminate active sessions if a real secret is leaked.
