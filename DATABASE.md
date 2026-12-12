# Database

## Store

- Engine: SQLite 3 (system library).
- File: `Application Support/TGVisual/tgvisual.sqlite`.
- WAL, foreign keys, `busy_timeout=5000`, `synchronous=NORMAL`, `secure_delete=ON`.
- Access: `SQLiteDatabase`, a serialized `@unchecked Sendable` class with a recursive
  lock and one connection. Transactions use savepoints.
- iOS Data Protection: database file is marked
  `completeUntilFirstUserAuthentication` where available.
- There is no app-level whole-file encryption for the visual database. Backups can be
  encrypted. TDLib's own database is separately encrypted with a Keychain key.

The schema is in `Data/Database/Schema.swift`; migrations are applied by
`DatabaseMigrator` through `PRAGMA user_version`. `DatabaseSchema.currentVersion = 1`.

## Why SQLite and not SwiftData

Visual data is relational: accounts own profiles, gifts, balances and transactions;
demo chats own messages; archive rows reference media; backups need deterministic
bulk export/restore and checksums. SQLite provides explicit foreign keys, indexes,
transactions and integrity checks. SwiftData was not added because it would create a
second store for overlapping entities. See `ARCHITECTURE.md`.

## Tables

### `accounts`

| Column | Type | Notes |
|---|---|---|
| `id` | TEXT PK | local UUID |
| `tdlib_user_id` | INTEGER NULL | unique when present |
| `display_name` | TEXT | |
| `phone_masked` | TEXT NULL | never full number in backups |
| `username` | TEXT NULL | |
| `is_active` | INTEGER | partial unique index ensures at most one |
| `created_at`, `updated_at` | REAL | Unix seconds |

### `media_assets`

| Column | Type | Notes |
|---|---|---|
| `id` | TEXT PK | local UUID |
| `kind` | TEXT | `AttachmentKind` raw value |
| `relative_path` | TEXT UNIQUE | generated filename under media root |
| `content_type` | TEXT | UTType identifier |
| `byte_size` | INTEGER | > 0 |
| `sha256` | TEXT | checked on restore |
| timestamps | REAL | |

Indexes: SHA-256 and kind.

### `visual_profiles`

One row per account (`UNIQUE(account_id)`). Columns: `display_name`, `is_demo`,
`payload` (full `VisualProfile` JSON), timestamps. Source is encoded in the payload.

### `visual_gifts`

`title`, `collection`, `rarity`, `sort_order`, `media_asset_id` (FK), `is_demo`,
`payload`, timestamps. Indexed by `(account_id, sort_order, created_at)` and
`(account_id, rarity)`.

### `visual_balances`

`currency` (`DEMO_STARS`), `amount >= 0`, `is_demo`, `payload`, timestamps.
`UNIQUE(account_id, currency, is_demo)`.

### `visual_transactions`

`balance_id` FK, `kind` (`credit`/`debit`/`adjustment`), `amount > 0`,
`occurred_at`, `is_demo`, `payload`. Indexed by account/date and balance/date.
Transactions are applied atomically to the balance by `VisualRepository`.

### `visual_badges`

`sort_order`, `is_demo`, `payload`, timestamps. Indexed by account/order.

### `visual_levels`

`level`, `is_demo`, `payload`, timestamps. One per account.

### `visual_overrides`

`entity_type`, `entity_id` (stable local UUID), `field`, `value_json`,
`source_type`, `payload` (full `VisualOverride` JSON), timestamps.
`UNIQUE(account_id, entity_type, entity_id, field)`.
This is a field-level display layer; it never writes back to Telegram.

### `visual_history`

`operation`, `target_entity_type`, `entity_id`, `summary`, `before_json`,
`after_json`, `payload`, `created_at`. Indexed by account/date and entity/date.
History is an audit trail plus the in-memory undo/redo source.

### `message_archive`

`chat_id`, `message_id` (Telegram Int64), `chat_title`, `sender_id`, `sender_name`,
`text`, `sent_at`, `saved_at`, `attachment_kind`, `media_asset_id` FK, `payload`,
timestamps. `UNIQUE(account_id, chat_id, message_id)`. Indexed by account/date,
chat, sender, attachment kind and saved date.

Rows are inserted only after `TelegramMessage.isArchiveEligible` and chat-level checks.

### `demo_profiles`

Local fictional profiles: `display_name`, `payload`, timestamps.

### `demo_chats`

`title`, `is_group`, `is_channel`, `payload`, timestamps. Account FK.

### `demo_messages`

`chat_id` FK → `demo_chats` with `ON DELETE CASCADE`, `sent_at`, `is_outgoing`,
`attachment_kind`, `payload`, timestamps. Indexed by chat/date.

### `themes`

`name`, `is_builtin`, `payload` (`AppTheme` JSON), timestamps. Built-ins are compiled
in; only custom themes are persisted. Selected theme ID is in `app_settings`.

### `presets`

`name`, `kind`, `preset_payload` (JSON string), timestamps.

### `app_settings`

`key` PK, `value`, `updated_at`. Keys include active account, selected theme, archive
settings, onboarding and local-mode flags. No credentials, session keys or phone
numbers.

## Foreign keys and deletion

- All account-owned visual/demo/archive rows reference `accounts(id) ON DELETE CASCADE`.
- `media_asset_id` references `media_assets(id) ON DELETE SET NULL`.
- `visual_transactions.balance_id` references balances with cascade.
- `demo_messages.chat_id` cascades with demo chat deletion.

Deleting an account removes its local data. The app normally keeps accounts and
switches the active one; deleting the Telegram account remotely is a separate action.

## Migrations

1. Read `PRAGMA user_version`.
2. If newer than the app: refuse to open; no auto-downgrade.
3. Apply each migration in a savepoint, then set `user_version`.
4. Run `PRAGMA integrity_check` and `PRAGMA foreign_key_check`.
5. On failure, roll back and surface an error. No silent data loss.

Adding a migration:

- append a `DatabaseMigration` with a new version;
- never edit an already-released migration;
- add a unit test that opens a v1 database and migrates it;
- document backup compatibility.

## Transactions

- `SQLiteDatabase.transaction` uses unique savepoints (`tgv_sp_N`) and supports
  nesting.
- Balance + transaction insert/delete are atomic.
- Demo imports and reset operations are transactional.
- Backup restore is **not** one giant SQLite transaction because it spans media files
  and repositories. It verifies the manifest first, then resets and restores. A
  failure is reported; a previous backup is the recovery path. Do not interrupt a
  restore.

## Media storage

- Root: `Application Support/TGVisual/Media`.
- Filenames are UUIDs plus a sanitized extension.
- Path traversal checks are enforced on import and restore.
- Max file size default: 25 MiB (`TGVisualMaxMediaBytes`).
- Imported media is referenced by `media_assets.id`; JSON never embeds binaries.
- Deleting visual rows can leave unreferenced media until a full media reset; this is
  intentional to avoid deleting a file still referenced by an archive item.

## Backup format

Single custom file (`.tgvbackup`), not ZIP:

```
magic "TGVBACK1" (8)
version (1)
flags (1; bit 0 = encrypted)
body:
  entryCount (UInt32 BE)
  repeated:
    pathLength (UInt32 BE)
    path (UTF-8)
    dataLength (UInt64 BE)
    data
```

Entry paths:

- `manifest.json` — `BackupManifest` (schema, app version, date, includesArchive,
  encrypted, files with size and SHA-256).
- `data.json` — `BackupSnapshot` (visual, demo, themes, presets, optional archive,
  media metadata).
- `media/<relativePath>` — media bytes.

If encrypted, the entire body is PBKDF2-HMAC-SHA256 + AES-GCM sealed. Path traversal,
duplicate paths, truncation, oversized entries and trailing data are rejected. Every
listed file is checksum-verified before restore.

The manifest is not included in its own checksum list. It is part of the outer
container and is validated structurally.

## Archive retention and limits

`ArchiveSettings`:

- `retentionDays` (0 = forever, max 3,650)
- `maxBytes` (10 MiB–5 GiB)
- `isEnabled` (UI preference; archiving itself is always explicit)

`enforceLimit` removes oldest entries until text + media footprint is below the limit.
`deleteExpired` uses `saved_at`. Both scope to the active account.

## Reset semantics

- `resetVisualData`: deletes profiles, gifts, balances, transactions, badges, levels,
  overrides and history for the current account. Telegram and archive remain.
- `resetDemoData`: deletes demo profiles, chats and messages.
- `resetArchive`: deletes archived rows for the account and resets archive settings.
- `resetAllLocalData`: visual + demo + archive + media assets/files + custom themes +
  presets + archive settings. Does not sign out of Telegram and does not delete TDLib's
  encrypted database; sign out separately for that.

## Integrity checks

`SQLiteDatabase.integrityCheck()` runs both `PRAGMA integrity_check` and
`PRAGMA foreign_key_check`. It is called after migration. A failure throws
`DatabaseError.integrityCheckFailed`; the UI displays it rather than silently wiping.
