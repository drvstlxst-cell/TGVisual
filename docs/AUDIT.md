# Audit: is this a Telegram client or a separate messenger?

## Conclusion

The existing app is **not** a separate messenger with its own registration or server.
It is a Telegram client UI built on a TDLib integration layer, plus a deliberately
separate local visual/demo layer. The previous IPA was built with TDLib disabled, so
it could only show the local layer; that is why it looked like a standalone app.

## Real Telegram path

| Area | Implementation | Status |
|---|---|---|
| Transport | `Telegram/TDLibClient.swift` wraps TDLib C JSON API | source complete |
| Auth | phone, code, password, logout, session restore | source complete |
| Chats | `loadChats`, `getChats`, `getChat`, `searchChats` | source complete |
| Messages | history, send, edit, delete, forward, reactions, read | source complete |
| Users/contacts | `getMe`, `getUser`, `getUserFullInfo`, `getContacts` | source complete |
| Media | `downloadFile`, `getFile`, file updates | on-demand source |
| Events | `updateNewMessage`, chat/user/file updates | source complete |
| Session storage | TDLib encrypted database, Keychain-held key | source complete |

No custom user registration, no custom message server, no fake send success, and no
calls to a private backend exist.

## Local-only path

- Visual profile overrides, demo gifts, demo Stars, badges/levels, themes, presets.
- Demo Studio profiles/chats/messages, permanently marked `DEMO`.
- Message Archive, explicitly user-initiated.
- Backups and imported media.

These objects live in SQLite and are never sent to Telegram. They are not used as a
substitute for real chats. The main **Chats** tab now lists only real Telegram chats;
demo conversations were removed from it and remain reachable only through
**Demo Studio**.

## What was wrong with the first IPA

`Config/TDLib.xcconfig` defaults to `TDLIB_ENABLED = 0`. The successful unsigned IPA
was compiled with that default. It therefore had no TDLib binary and could not
authorize. The repository had the TDLib source layer, but it was not linked.

## Changes made for the real client

- Added `.github/workflows/ios-tdlib-ipa.yml` which builds official TDLib v1.8.71
  from source for the iOS device slice, uploads the framework/headers, then links
  the app with `TDLIB_ENABLED=1`.
- Added a build phase that embeds `libtdjson.dylib` into the app.
- Added `.github/workflows/ios-telegram-ipa.yml` which downloads the TDLib artifact,
  injects the application's `api_id`/`api_hash` from repository secrets, and builds
  a Telegram-enabled unsigned IPA.
- Removed demo conversations from the main Chats list.
- Kept demo/visual data isolated and labeled.

## Current build proof

- Official TDLib v1.8.71 was built for the iOS device slice on a macOS runner.
- The app compiled with `TDLIB_ENABLED=1`, linked `libtdjson`, and embedded
  `Frameworks/libtdjson.dylib`.
- `otool -L` verification passed.
- An unsigned IPA artifact (`TGVisual-Telegram-unsigned-ipa`, 12,309,656 bytes) was
  produced by run #15.
- See `docs/REAL_TELEGRAM_BUILD.md`.

## Still incomplete

- The IPA has not been installed or authorized on a real iPhone here.
- Real login, chats, message delivery, and session restore are not runtime-verified.
- Real Telegram Gifts are not yet exposed read-only in the UI; the Gifts tab is
  currently the local demonstration editor. This is a known gap against the full
  Telegram feature list.
- Stars/Premium/level changes remain display-only; no Telegram server mutation.
- Calls are not implemented.
- A signed IPA requires Apple signing material.
- Sideloadly must correctly re-sign the nested TDLib dylib.

Do not claim the real Telegram client is complete until the app authorizes a test
account, chats load, a message is sent/received, and session restore is verified.
