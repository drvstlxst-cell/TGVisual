# Architecture

## Goal

Make real Telegram data and local visual modifications impossible to confuse. The
Telegram account is the source of truth for communication. SQLite is the source of
truth for everything that exists only on this device.

## Layers

```
┌─────────────────────────────────────────────────────────────┐
│ Presentation: App/ + Features/                              │
│ SwiftUI views, @MainActor view models, navigation, design    │
└───────────────▲───────────────────────────────▲─────────────┘
                │ Presentation mapping         │
┌───────────────┴──────────────┐  ┌─────────────┴─────────────┐
│ Telegram integration         │  │ Visual Engine             │
│ TDLibClient → repositories   │  │ VisualRepository          │
│ Domain Telegram models       │  │ Overrides/history/demo    │
└───────────────▲──────────────┘  └─────────────▲─────────────┘
                │                               │
┌───────────────┴──────────────┐  ┌─────────────┴─────────────┐
│ TDLib C JSON interface       │  │ SQLite + media storage    │
│ Keychain, no demo data       │  │ no TDLib types            │
└──────────────────────────────┘  └───────────────────────────┘
```

### Config

`Config/` contains `AppConfig`, `BuildInfo`, `FeatureFlags`, default theme values,
and build-time credentials lookup. It has no dependency on the UI or database.

### Core

`Core/` owns:

- `VisualEntity` and source/type enums.
- `AppTheme` and `ThemeManager` (with a `ThemeStore` protocol implemented by Data).
- Design system (`TGSpace`, `TGFonts`, `TGCard`, buttons, states, badges).
- Errors, logging/redaction, validation, JSON coding, stable UUIDs.

`Core` depends on `Config` for theme limits and logging constants.

### Data

`Data/` owns:

- `SQLiteDatabase` (serialized, recursive-lock protected, WAL, foreign keys,
  `secure_delete`, busy timeout).
- `DatabaseSchema` / `DatabaseMigrator` using `PRAGMA user_version`.
- Local models (`VisualProfile`, `VisualGift`, `VisualBalance`, `VisualTransaction`,
  `DemoChat`, `DemoMessage`, `ArchivedMessage`, `MediaAsset`, `Preset`, `Account`).
- Repositories for accounts, settings, themes, presets, media and archive.
- `MediaStorage`, which copies and validates imported files.

TDLib types do not appear in this module.

### Telegram integration

`Telegram/` owns:

- `TDLibClient`, an actor around the documented C JSON functions
  (`td_create_client_id`, `td_send`, `td_receive`, `td_execute`).
- `TDLibManager`, authorization/update/event state machine.
- `TelegramAuthorization`, `TelegramSessionManager`.
- Chat, message, user and media repositories.
- `TelegramMapper`, which converts TDLib JSON into separate `Telegram*` models.
- `TelegramMessageArchiveService`, which enforces archive eligibility.

TDLib is optional at compile time. `TDLIB_ENABLED=0` is the default. The app still
builds, and Telegram calls fail with `AppError.unavailable`; no fake responses are
returned.

### Visual Engine

`VisualEngine/` owns:

- `VisualRepository`: all writes to visual tables.
- `VisualDataManager`: validated, history-aware high-level mutations.
- `VisualOverrideManager`: field-level local overrides keyed by stable UUID.
- `VisualHistoryManager`: persisted audit plus in-memory undo/redo.
- `DemoDataProvider`, `DemoRepository`, `PreviewRenderer`.
- `BackupService`, `BackupArchiveCodec`, `PresetService`, `VisualResetManager`.

It depends on Data, Core, Config and Security. It never calls Telegram.

### Presentation

`App/` and `Features/` compile into the iOS app target. They link the SwiftPM
modules. A single `DependencyContainer` owns the database and services. View models
are `@MainActor`; database and Telegram repositories are actors or synchronized
classes.

Navigation is a custom five-tab shell: Chats, Contacts, Gifts, Profile, Settings.
Visual Editor is reachable from Profile and Settings.

## Data flow

### Real Telegram message

1. `TDLibClient` receives `updateNewMessage`.
2. `TDLibUpdateHandler` classifies the update.
3. A repository calls `getChatHistory`/`getChat`/`getUser` as needed.
4. `TelegramMapper` produces `TelegramMessage`, `TelegramChat`, `TelegramUser`.
5. A Feature renders it. No SQLite visual row is consulted for message content.

### Local display override

1. User edits a local profile.
2. `VisualDataManager` validates the model.
3. `VisualRepository` writes a JSON payload plus indexed columns.
4. `VisualHistoryManager` records before/after.
5. UI re-renders from the visual model; Telegram is untouched.

### Presentation merge

`ProfilePresentation` (in Features/Profile) compares:

- real name/bio/username/Premium from `TelegramUser`;
- display name/bio/Premium/level/Stars from `VisualProfile`/`VisualBalance`.

It exposes a `displaySource` (`.realTelegram`, `.localOverride`, `.demoObject`,
`.localUser`). The UI shows both the real and local values when an override exists.

## Source classification

`VisualSourceType`:

- `.realTelegram` — read-only Telegram data shown by the UI.
- `.localOverride` — stored display change.
- `.demoObject` — fictitious object; `isDemo == true`; never sent to Telegram.
- `.localUser` — local-only operational object (media, account, archive).

Every table row has a source or an `is_demo` flag. `DEMO` badges cannot be hidden by
theme or configuration.

## Concurrency

- Swift 6 strict concurrency is enabled in the app target.
- TDLib client/manager and all data engines are actors or synchronized classes.
- UI state is `@MainActor`.
- `SQLiteDatabase` uses a recursive lock and a single connection; transactions use
  savepoints. Database work is done off the main actor by callers.
- TDLib's C `td_receive` is called from exactly one detached receiver task; sends are
  thread-safe.
- Request/response matching uses `@extra` UUIDs and continuations with timeouts.

## Persistence decision

SQLite is the single structured store for visual data, archive, themes, presets and
app settings. SwiftData was not layered on top because:

- visual data is relational and needs explicit foreign keys, indexes, migrations,
  bulk restore and integrity checks;
- archive and backup require deterministic transactions and checksums;
- a second store would create two sources of truth for the same objects.

SwiftData remains a viable future addition only for a new, non-overlapping entity
set. It is not used in this version.

## TDLib boundary

- TDLib's wire JSON is represented by `TDLibValue`; it never enters view models.
- Domain Telegram models are `struct`s and are independent of TDLib C types.
- Demo models are separate types and separate tables.
- A successful authorization is only emitted from TDLib's
  `authorizationStateReady` plus a successful `getMe`.
- The client does not synthesize `.ready`.

## Backup boundary

`BackupService` exports only:

- local visual objects, demo objects, themes, presets, optional archive;
- media files referenced by those objects;
- a `manifest.json` and `data.json`.

It never exports accounts, TDLib sessions, Keychain values, API hashes, phone numbers,
or app settings that contain secrets. Restoration remaps all account IDs to the
current local account instead of trusting an archived account identity.

## Failure behavior

- Database errors are surfaced as `AppError.database`; no silent reset.
- Missing TDLib is an explicit `.unavailable` state.
- Telegram errors are mapped without including secrets.
- Archive skips protected content and reports skipped counts.
- Backup verifies magic, version, manifest, size, path safety and SHA-256 before
  touching existing data.
- Reset operations are scoped: visual reset never deletes Telegram data; full local
  reset does not log the user out.

## Known architectural limitations

- One active TDLib session per process. Account records are separate, but
  simultaneous multi-account clients are not wired.
- Calls are outside this architecture (feature flag off).
- Some TDLib methods can vary between versions; pinning v1.8.71 is intentional.
- The custom backup container is not a ZIP; it is documented in `DATABASE.md` and
  `SECURITY.md`.
