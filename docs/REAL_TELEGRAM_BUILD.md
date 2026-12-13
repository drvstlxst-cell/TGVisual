# Real Telegram build status

## Verified in GitHub Actions

| Item | Result |
|---|---|
| TDLib source | official `tdlib/td` **v1.8.71** |
| TDLib iOS device build | **success** |
| TDLib artifact | `tdlib-1.8.71-ios-device`, 10,931,735 bytes |
| App build with `TDLIB_ENABLED=1` | **success** |
| Link/embed verification | `Frameworks/libtdjson.dylib` present; `otool -L` contains `libtdjson` |
| IPA artifact | `TGVisual-Telegram-unsigned-ipa`, 12,309,656 bytes |
| IPA signing | **none** — unsigned |
| Real iPhone install | not performed here |
| Real authorization | not performed here |

Successful runs:

- TDLib build: https://github.com/drvstlxst-cell/TGVisual/actions/runs/49074107555
- Telegram app build: https://github.com/drvstlxst-cell/TGVisual/actions/runs/49078360437

Download from **Actions → the run above → Artifacts →
`TGVisual-Telegram-unsigned-ipa`**.

## What this proves

- The project compiles against TDLib's C JSON API.
- The official TDLib device dylib links into the app.
- The dylib is embedded in the app bundle.
- The resulting archive has the correct `Payload/TGVisual.app` structure.

## What this does **not** prove

- That the unsigned IPA installs on a stock iPhone without re-signing.
- That Sideloadly preserves/signs the nested `Frameworks/libtdjson.dylib`.
- That Telegram authorization succeeds with a real phone/code/password.
- That real chats, message delivery, media, or session restore work at runtime.

Do not describe the Telegram integration as runtime-tested until those steps are
performed on a device.

## Install and first launch

1. Download and extract the artifact; it contains
   `TGVisual-Telegram-unsigned.ipa`.
2. Re-sign it with Sideloadly/AltStore using your Apple ID, or with an Apple
   Developer certificate/provisioning profile.
3. Install on the iPhone and trust the developer certificate.
4. Launch. Because no API credentials were baked into CI, onboarding asks for:
   - `api_id`
   - `api_hash`
   from <https://my.telegram.org/apps>.
   They are stored in Keychain, not sent anywhere except Telegram.
5. Sign in with your real phone number, the Telegram code, and the two-step
   password if enabled.
6. If onboarding was already completed in an earlier local-only install, open
   **Settings → Telegram API credentials** and save the credentials, then press
   **Connect Telegram**.

## If installation fails

- If iOS rejects the app, the re-sign did not include the embedded dylib. A signed
  build via Xcode with a real Development/Ad Hoc profile is the reliable route.
- If the app says `TDLib linked: No`, the wrong artifact was installed; use
  `TGVisual-Telegram-unsigned-ipa`, not `TGVisual-unsigned-ipa`.
- If Telegram returns `api_id`/`api_hash` errors, recreate the application at
  my.telegram.org and re-enter both values.
- If Keychain save fails after re-signing, bake credentials through the repository
  secrets path (`docs/TELEGRAM_CREDENTIALS.md`) and rebuild.
