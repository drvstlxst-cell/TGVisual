# Telegram Integration

## Version and interface

- Upstream: <https://github.com/tdlib/td>
- Pinned build ref: **v1.8.71** (`Scripts/build_tdlib.sh`, override with `TD_REF`)
- Interface: TDLib's documented **C JSON interface**, not generated C++ bindings.
- C functions used: `td_create_client_id`, `td_send`, `td_receive`, `td_execute`.
- Swift files: `Telegram/TDLibClient.swift`, `TDLibManager.swift`,
  `TDLibUpdateHandler.swift`, `TelegramMapper.swift`, repositories.

TDLib 1.8.71's modern C API is preferred over the deprecated
`td_json_client_*` API. `td_receive` is called from exactly one dedicated receiver
task. Requests are correlated with an `@extra` UUID; responses are resumed through
continuations with a timeout.

The integration is source-complete but **has not been compiled or run against a real
Telegram account in this environment**. Method names and payload fields follow the
TDLib 1.8.71 API documentation. A version change can require mapper changes.

## Optional linkage

`TDLibBuildInfo.isLinked` is true only when:

- the Xcode build sets `TDLIB_AVAILABLE`, and
- the `CTDLib` module/header and `libtdjson` framework can be imported/linked.

Default `Config/TDLib.xcconfig`:

```
TDLIB_ENABLED = 0
```

Without linkage, every network method throws `AppError.unavailable`. The app never
returns a fake `getMe`, a fake chat list, or a fake authorization success.

## Initialization

`TDLibEnvironment.makeConfiguration`:

1. Resolves `api_id` / `api_hash` from build configuration (with an optional Keychain
   override for the hash).
2. Creates `Application Support/TGVisual/TDLib/database` and `.../files`.
3. Retrieves or generates a 32-byte TDLib database encryption key, stores it in the
   Keychain, and passes it as base64.

`setTdlibParameters` includes:

```json
{
  "@type": "setTdlibParameters",
  "use_test_dc": false,
  "database_directory": "...",
  "files_directory": "...",
  "database_encryption_key": "<keychain>",
  "use_file_database": true,
  "use_chat_info_database": true,
  "use_message_database": true,
  "use_secret_chats": true,
  "api_id": 12345678,
  "api_hash": "<redacted>",
  "system_language_code": "en",
  "device_model": "iPhone",
  "system_version": "...",
  "application_version": "...",
  "enable_storage_optimizer": true,
  "ignore_file_names": false
}
```

`use_secret_chats` enables TDLib's secret-chat support, but TG VISUAL deliberately
does not archive or modify secret/self-destructing content. It does not bypass any
Telegram restriction.

## Authorization

The app mirrors TDLib's authorization state machine; it never advances locally on
optimism.

| TDLib state | App behavior |
|---|---|
| `authorizationStateWaitTdlibParameters` | `setTdlibParameters` is sent. |
| `authorizationStateWaitPhoneNumber` | Phone entry screen; `setAuthenticationPhoneNumber`. |
| `authorizationStateWaitCode` | Code entry; `checkAuthenticationCode`. |
| `authorizationStateWaitPassword` | Cloud password entry; `checkAuthenticationPassword`. |
| `authorizationStateWaitRegistration` | Explicitly unsupported; directs the user to an official client. No automated terms acceptance. |
| `authorizationStateReady` | `getMe` is called. The UI only becomes ready after a real user object is returned. |
| `authorizationStateLoggingOut` / `Closed` | UI returns to authorization/onboarding. |
| `authorizationStateWaitOtherDeviceConfirmation` | Not rendered as success; remains unavailable. |

`TelegramSessionManager` consumes a single `AsyncStream<TelegramEvent>` from
`TDLibManager`. Errors from TDLib are mapped to user-facing messages without logging
codes or passwords.

Session restoration is provided by TDLib's encrypted local database. The app does not
write TDLib auth keys to `UserDefaults` or the visual database. Logout calls `logOut`.

Account switching is sequential: the current session is signed out and another can
authorize. Simultaneous multi-account TDLib clients are not wired in this version.

## Repositories and methods

### Chats — `TelegramChatRepository`

- `loadChats` with `chatListMain` / `chatListArchive`
- `getChats`
- `getChat`
- `searchChats`
- cache with pinned/date ordering

A 404 from `loadChats` is treated as "list already fully loaded", the documented
behavior for that method. `getChat` results are mapped to `TelegramChat` with kind,
pinned/archived positions, unread count, mute, protected-content flag and last
message preview.

### Messages — `TelegramMessageRepository`

- `getChatHistory`
- `sendMessage` (`inputMessageText`, `messageTopicThread`, `reply_to`, options)
- `editMessageText`
- `deleteMessages` (`revoke` for own messages)
- `forwardMessages`
- `addMessageReaction` (`reactionTypeEmoji`)
- `viewMessages`
- `searchChatMessages`

Message text is never written to the local archive unless the user explicitly asks
and `can_be_saved` permits it. Sending is not simulated or queued as if successful;
the UI shows the returned message or an error.

### Users and contacts — `TelegramUserRepository`

- `getMe`
- `getUser`
- `getUserFullInfo`
- `getContacts`

Phone numbers are displayed masked in the UI and are not included in backups.

### Media — `TelegramMediaManager`

- `downloadFile`
- `getFile` polling for `local.is_downloading_completed`
- `cancelDownloadFile`

Downloads are on demand. The app does not prefetch all media in a chat. A 300-second
limit applies to explicit media downloads; progress/retry is represented in the UI by
a loading state.

## Updates

`TDLibClient` emits every non-response object as a `TelegramUpdate`. `TDLibManager`
classifies selected events:

- authorization and connection state,
- `updateNewMessage`, `updateMessageContent`, edited/deleted messages,
- chat position/title/photo/last-message/read state,
- reactions, user and file updates.

`TelegramSessionManager` exposes the last update to views, which refresh the relevant
list. This is intentionally conservative; there is no global event bus that lets demo
objects enter Telegram repositories.

## Archive eligibility

`TelegramMessage.isArchiveEligible` is:

```swift
canBeSaved && !hasProtectedContent && !isSecretChat
```

`TelegramMessageArchiveService` additionally refuses a chat with
`hasProtectedContent`. It skips, rather than alters, ineligible messages. Media is
downloaded only when the user chooses "Archive with media". A media failure is
reported; the text may still be saved.

This is not a bypass mechanism. It is the opposite: it enforces Telegram's own
saveability flags and refuses secret, protected and self-destructing content.

## Not implemented / not claimed

- Voice/video calls. The feature flag is off, and there is no fake call screen.
  TDLib call support requires additional media/WebRTC integration.
- Simultaneous multiple TDLib sessions.
- Automated registration or terms acceptance.
- Read-receipt spoofing, presence spoofing, secret-chat modification, prevention of
  self-destruction, or any Telegram restriction bypass.
- Guaranteed compatibility with TDLib versions other than 1.8.71.
- Real-account automated tests. The integration tests skip TDLib when it is not linked
  and never use personal credentials.

## Build and run checklist

1. `./Scripts/build_tdlib.sh`
2. Add `Vendor/tdlib/libtdjson.xcframework` to the app target, Embed & Sign.
3. `TDLIB_ENABLED = 1` in `Config/TDLib.xcconfig`.
4. Fill `Config/Local.xcconfig`.
5. Build, then verify Diagnostics shows "TDLib linked: Yes".
6. Authorize with a test account you control.
7. Verify chat list, message send/receive, edit/delete, media, reconnect.
8. Run tests with a simulator, not a personal account.

If any step fails, report the failure rather than marking Telegram integration
complete. The final report in this repository explicitly records that none of these
runtime steps were executed on the Windows host.
