# Telegram API credentials for the real client

TDLib cannot connect without an application `api_id` and `api_hash` issued by
Telegram. They identify the client application, not a user account and not a user
session. TG VISUAL never contains a working credential in source.

## 1. Create your own Telegram application

1. Open <https://my.telegram.org/apps>.
2. Sign in with your Telegram account.
3. Create an application (title/description can be anything accurate).
4. Copy:
   - `api_id` (a number)
   - `api_hash` (a hexadecimal string)
5. Do not share the `api_hash` publicly and do not commit it.

These credentials do **not** log you in. Login is still phone → code → optional
two-step password through TDLib.

## 2. Enter credentials in the app (recommended)

The Telegram-enabled IPA asks for `api_id` and `api_hash` on first launch when they
were not baked into the build. They are stored in the iOS Keychain and used only to
initialize TDLib.

Optional: add repository secrets so CI bakes them into the build:

**Settings → Secrets and variables → Actions → New repository secret**

| Secret | Value |
|---|---|
| `TGVISUAL_API_ID` | your numeric `api_id` |
| `TGVISUAL_API_HASH` | your `api_hash` |

Without the secrets, CI still builds a Telegram-enabled IPA; the onboarding screen
prompts for credentials at runtime. The workflow never prints the values.

## 3. Run the real Telegram build

1. The `Build TDLib IPA` workflow compiles TDLib v1.8.71 and uploads
   `tdlib-1.8.71-ios-device`.
2. When it completes, `Build Telegram IPA with credentials` starts automatically.
3. It injects the secrets if present, builds with `TDLIB_ENABLED=1`, verifies
   `Frameworks/libtdjson.dylib`, and uploads
   `TGVisual-Telegram-unsigned-ipa`.
4. Download the artifact and re-sign with Sideloadly/AltStore or an Apple
   Developer certificate.
5. On first launch, either the baked credentials or the onboarding prompt will
   configure TDLib; then sign in with phone → code → optional 2FA password.

The first TDLib build is long. Later app-only rebuilds do not compile TDLib again
as long as the workflow artifact is available.

## 4. If the app opens in Local Mode

Possible reasons:

- TDLib was not linked: build without `TDLIB_ENABLED=1`.
- The IPA artifact used was the old `TGVisual-unsigned-ipa`, not
  `TGVisual-Telegram-unsigned-ipa`.
- API credentials were missing when the app was built.
- The app was built, but the authorization session was not completed.

Diagnostics in **Settings → System report** should show:

```text
TDLib linked: Yes
Telegram configured: Yes
Authorization: Phone number / Ready
```

If it shows `TDLib linked: No`, that IPA is the local-only build.

## 5. Local development

On a Mac with your own TDLib build:

```bash
cp Config/Local.xcconfig.example Config/Local.xcconfig
# edit API ID/hash
TDLIB_ENABLED=1 xcodebuild ...
```

`Config/Local.xcconfig` is ignored by Git.

## Security

- API credentials are application-level secrets, not user passwords.
- Never commit `Config/Local.xcconfig`, phone numbers, login codes, two-step
  passwords, TDLib database keys, or session data.
- The app stores the TDLib database encryption key in Keychain.
- If an API hash leaks, revoke/recreate the Telegram application and rotate the
  repository secret.
