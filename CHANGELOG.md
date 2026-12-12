# Changelog

All notable changes to TG VISUAL are recorded here. Dates are intentionally omitted
for the unverified source snapshot; add a date only when a build is actually produced.

## [Unreleased] — source snapshot

### Added

- Swift 6 package modules:
  - `TGVisualConfig`
  - `TGVisualCore`
  - `TGVisualSecurity`
  - `TGVisualData`
  - `TGVisualEngine`
  - `TGVisualTelegram`
- SwiftUI iOS app shell with Chats, Contacts, Gifts, Profile and Settings tabs.
- Design system: theme-derived colors, typography, spacing, cards, buttons, inputs,
  badges, empty/loading/error states, demo badges.
- Theme engine:
  - Dark Purple, Pure Black, Minimal Light, Graphite.
  - Custom theme editor with color, radius, font scale, opacity and animation controls.
  - Live selection persisted in SQLite; no restart.
- SQLite visual store:
  - accounts, visual profiles/gifts/balances/transactions/badges/levels/overrides/
    history, archive, demo profiles/chats/messages, themes, presets, media assets,
    app settings.
  - migrations, foreign keys, indexes, savepoints, integrity checks.
- Visual Repository and Visual Data Manager with validation and history.
- Visual Override Manager with stable UUIDs for real Telegram entities.
- Undo/redo history and scoped reset manager.
- Gift editor:
  - PNG/JPEG/WebP/GIF/HEIC image and video import.
  - Signature and size validation, media storage.
  - Demo value, quantity, order, rarity, collection, preview.
- Stars editor:
  - local demo balance, credits/debits, history, deletion, reset.
  - explicit DEMO labeling; no Telegram balance calls.
- Profile editor:
  - local display name, bio, username, avatar, visual Premium, level, badges,
    visual Stars.
  - real-vs-local comparison.
- Demo Studio:
  - profiles, chats, messages, import/export-ready watermarked preview.
  - permanent `DEMO` markings and PNG watermark.
- Message archive:
  - explicit archive action, eligibility checks, search/filter/delete/export,
    retention and size limits.
- Backup/restore:
  - single custom container with `manifest.json`, `data.json`, media entries,
    SHA-256 verification, optional AES-GCM encryption.
  - settings-only JSON export/import.
- Presets: capture/apply visual sets.
- Telegram integration layer:
  - modern TDLib C JSON API client, receiver task, `@extra` request matching,
    authorization state machine, update handling.
  - chat/message/user/media repositories, error mapping, archive service.
  - optional compile/link via `TDLIB_ENABLED`.
- Xcode project with app, unit, integration and UI test targets using Xcode 16
  synchronized groups.
- Scripts: bootstrap, TDLib build, debug/release build, tests, signed IPA export,
  static validation.
- Unit, integration and UI test sources and synthetic fixtures.
- Documentation: README, architecture, build, installation, security, Telegram
  integration, database, testing, licenses.
- App icon and asset catalog.

### Known gaps in this snapshot

- Not compiled with Xcode.
- TDLib not built/linked or runtime-tested.
- No real Telegram authorization, chat or message run.
- No tests executed.
- No signed IPA produced.
- Calls, simultaneous multi-account sessions and TDLib version flexibility are not
  implemented.
- Custom backup container is not ZIP-compatible.

### Security notes

- No real credentials, signing material or session keys are included.
- Archive rejects secret/protected content.
- Backups exclude TDLib sessions and Keychain values.
- Demo exports retain a burned-in watermark.
