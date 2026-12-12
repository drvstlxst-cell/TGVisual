# Installation

## What can be installed

An iOS application must be signed. This repository does not include a certificate,
provisioning profile, or IPA. Therefore there are three honest installation paths:

1. **Build and run from Xcode** with your own Apple ID/team and a registered device
   or simulator. This is the recommended path for development.
2. **Ad Hoc / development IPA** signed with your certificate and a profile containing
   the target device UDID. Install via Apple Configurator, Xcode Devices and
   Simulators, or a compatible MDM.
3. **TestFlight / App Store** after a distribution archive and App Store Connect
   processing. This requires an Apple Developer Program account and review.

There is no way to install one IPA on every iPhone. A signed IPA is tied to its
provisioning profile, entitlements and (for development/Ad Hoc) registered devices.

## Option A: Xcode on a registered device

Requirements: macOS, Xcode, an Apple ID added to Xcode, an iPhone connected and
trusted.

1. Open `TGVisual.xcodeproj`.
2. Select the `TGVisual` target → Signing & Capabilities.
3. Choose your Team. Change the bundle identifier if needed.
4. Connect the iPhone and select it as the run destination.
5. Build and Run.
6. On the iPhone, trust the developer certificate under Settings → General → VPN &
   Device Management if prompted.

A free personal team signature normally expires after 7 days. A paid developer team
uses the expiry of its provisioning profile.

## Option B: Ad Hoc / development IPA

1. Register the device UDID in the Apple Developer portal.
2. Create or refresh a development/Ad Hoc provisioning profile containing the device.
3. Install the matching signing certificate and private key in the login keychain.
4. Run:

```bash
TEAM_ID=YOURTEAMID METHOD=development ./Scripts/export_ipa.sh
```

`METHOD` may be `development`, `ad-hoc`, or `app-store` (the exact accepted value
depends on your Xcode version). The script exports only when a real identity exists.

Install the resulting IPA with one of:

- Xcode → Window → Devices and Simulators → install the app.
- Apple Configurator → Add → Apps.
- A supported MDM.
- `xcrun devicectl device install app --device <UDID> <path>` on recent Xcode
  versions, subject to signing validity.

## Option C: TestFlight / App Store

1. Create an App Store Connect record for the bundle id.
2. Archive with a distribution certificate and App Store provisioning.
3. Export with `METHOD=app-store` (or the method accepted by your Xcode).
4. Upload with Xcode Organizer or `xcrun altool`/`notarytool` as appropriate for your
   Xcode version.
5. Complete export compliance. The app uses standard AES-GCM for local backups and
   HTTPS for Telegram; consult Apple's current encryption documentation. This
   repository does not make a legal export determination for you.
6. Provide App Privacy answers. TG VISUAL has no analytics/backend and does not
   upload message content; it does connect directly to Telegram.

## First launch

- The onboarding screen explains the separation between real Telegram data and the
  local visual layer.
- **Connect Telegram** requires TDLib to be linked and `Config/Local.xcconfig`
  credentials to be present. Otherwise, use local studio.
- **Explore local studio** opens Chats/Contacts/Gifts/Profile/Settings without a
  Telegram session. The local-mode ribbon is visible; all demo assets are marked
  DEMO.
- Telegram login uses phone → code → optional two-step password. TG VISUAL does not
  implement account registration or accept Telegram's terms for you.

## Updating

- Local visual data is migrated by `DatabaseMigrator` using `PRAGMA user_version`.
- Back up before installing a new build. A backup from a newer schema is rejected,
  never silently truncated.
- If a migration fails, the app reports the error; it does not auto-delete the
  database.

## Uninstalling and deleting data

Uninstalling the app removes its container. To delete data without uninstalling:

- Settings → Local data → Reset all local data removes visual objects, demos,
  archive, media, custom themes and presets.
- Sign out of Telegram in Profile/Settings to remove the TDLib session and account
  access. A full TDLib data wipe additionally requires deleting the app container
  or the TDLib database; the UI does not claim secure erasure on flash storage.

## Troubleshooting installation

| Problem | Explanation |
|---|---|
| "Unable to Install" | IPA not signed for this device/profile; UDID missing; certificate revoked. |
| App launches then closes | Inspect the device console/Xcode log. A missing TDLib dylib or a failed database migration can cause this; the app is designed to show an error instead. |
| Telegram login unavailable | TDLib not linked and/or API credentials absent. This is expected in the default build. |
| "Untrusted Developer" | Trust the developer certificate in Settings. |
| Free-team build expires | Rebuild/reinstall with Xcode; this is an Apple limitation. |
| Backup restore refuses a file | Wrong passphrase, checksum mismatch, unsupported schema, or a file not produced by TG VISUAL. |

Do not install IPA files from unknown sources. This project never provides signing
material or a pre-signed universal IPA.
