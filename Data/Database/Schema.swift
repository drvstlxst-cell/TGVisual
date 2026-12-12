import Foundation

public struct DatabaseMigration: Sendable {
    public let version: Int
    public let name: String
    public let sql: String

    public init(version: Int, name: String, sql: String) {
        self.version = version
        self.name = name
        self.sql = sql
    }
}

public enum DatabaseSchema {
    public static let currentVersion = 1

    public static let migrations: [DatabaseMigration] = [
        DatabaseMigration(version: 1, name: "initial_visual_store", sql: initialSchema)
    ]

    /// Design notes:
    /// - `payload` keeps the Codable representation for forward-compatible fields.
    /// - Frequently filtered/sorted fields are duplicated into indexed columns.
    /// - Telegram objects are never stored here. Only user-created local objects are.
    public static let initialSchema = """
    CREATE TABLE IF NOT EXISTS accounts (
        id TEXT PRIMARY KEY NOT NULL,
        tdlib_user_id INTEGER,
        display_name TEXT NOT NULL,
        phone_masked TEXT,
        username TEXT,
        is_active INTEGER NOT NULL DEFAULT 0 CHECK (is_active IN (0, 1)),
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL
    );
    CREATE UNIQUE INDEX IF NOT EXISTS idx_accounts_one_active
        ON accounts(is_active) WHERE is_active = 1;
    CREATE UNIQUE INDEX IF NOT EXISTS idx_accounts_tdlib_user
        ON accounts(tdlib_user_id) WHERE tdlib_user_id IS NOT NULL;

    CREATE TABLE IF NOT EXISTS media_assets (
        id TEXT PRIMARY KEY NOT NULL,
        kind TEXT NOT NULL,
        relative_path TEXT NOT NULL UNIQUE,
        content_type TEXT NOT NULL,
        byte_size INTEGER NOT NULL CHECK (byte_size > 0),
        sha256 TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_media_sha256 ON media_assets(sha256);
    CREATE INDEX IF NOT EXISTS idx_media_kind ON media_assets(kind);

    CREATE TABLE IF NOT EXISTS visual_profiles (
        id TEXT PRIMARY KEY NOT NULL,
        account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        display_name TEXT NOT NULL,
        is_demo INTEGER NOT NULL DEFAULT 0,
        payload TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL,
        UNIQUE(account_id)
    );
    CREATE INDEX IF NOT EXISTS idx_visual_profiles_account ON visual_profiles(account_id);

    CREATE TABLE IF NOT EXISTS visual_gifts (
        id TEXT PRIMARY KEY NOT NULL,
        account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        title TEXT NOT NULL,
        collection TEXT NOT NULL,
        rarity TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        media_asset_id TEXT REFERENCES media_assets(id) ON DELETE SET NULL,
        is_demo INTEGER NOT NULL DEFAULT 1,
        payload TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_visual_gifts_account_sort
        ON visual_gifts(account_id, sort_order, created_at);
    CREATE INDEX IF NOT EXISTS idx_visual_gifts_rarity ON visual_gifts(account_id, rarity);

    CREATE TABLE IF NOT EXISTS visual_balances (
        id TEXT PRIMARY KEY NOT NULL,
        account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        currency TEXT NOT NULL,
        amount INTEGER NOT NULL CHECK (amount >= 0),
        is_demo INTEGER NOT NULL DEFAULT 1,
        payload TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL,
        UNIQUE(account_id, currency, is_demo)
    );
    CREATE INDEX IF NOT EXISTS idx_visual_balances_account ON visual_balances(account_id);

    CREATE TABLE IF NOT EXISTS visual_transactions (
        id TEXT PRIMARY KEY NOT NULL,
        account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        balance_id TEXT NOT NULL REFERENCES visual_balances(id) ON DELETE CASCADE,
        kind TEXT NOT NULL,
        amount INTEGER NOT NULL CHECK (amount > 0),
        occurred_at REAL NOT NULL,
        is_demo INTEGER NOT NULL DEFAULT 1,
        payload TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_visual_transactions_account_date
        ON visual_transactions(account_id, occurred_at DESC);
    CREATE INDEX IF NOT EXISTS idx_visual_transactions_balance
        ON visual_transactions(balance_id, occurred_at DESC);

    CREATE TABLE IF NOT EXISTS visual_badges (
        id TEXT PRIMARY KEY NOT NULL,
        account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        sort_order INTEGER NOT NULL DEFAULT 0,
        is_demo INTEGER NOT NULL DEFAULT 1,
        payload TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_visual_badges_account ON visual_badges(account_id, sort_order);

    CREATE TABLE IF NOT EXISTS visual_levels (
        id TEXT PRIMARY KEY NOT NULL,
        account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        level INTEGER NOT NULL,
        is_demo INTEGER NOT NULL DEFAULT 1,
        payload TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL,
        UNIQUE(account_id)
    );

    CREATE TABLE IF NOT EXISTS visual_overrides (
        id TEXT PRIMARY KEY NOT NULL,
        account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        field TEXT NOT NULL,
        value_json TEXT NOT NULL,
        source_type TEXT NOT NULL DEFAULT 'localOverride',
        payload TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL,
        UNIQUE(account_id, entity_type, entity_id, field)
    );
    CREATE INDEX IF NOT EXISTS idx_visual_overrides_entity
        ON visual_overrides(account_id, entity_type, entity_id);

    CREATE TABLE IF NOT EXISTS visual_history (
        id TEXT PRIMARY KEY NOT NULL,
        account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        operation TEXT NOT NULL,
        target_entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        summary TEXT NOT NULL DEFAULT '',
        before_json TEXT,
        after_json TEXT,
        payload TEXT NOT NULL,
        created_at REAL NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_visual_history_account_date
        ON visual_history(account_id, created_at DESC);
    CREATE INDEX IF NOT EXISTS idx_visual_history_entity
        ON visual_history(account_id, target_entity_type, entity_id, created_at DESC);

    CREATE TABLE IF NOT EXISTS message_archive (
        id TEXT PRIMARY KEY NOT NULL,
        account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        chat_id INTEGER NOT NULL,
        message_id INTEGER NOT NULL,
        chat_title TEXT NOT NULL,
        sender_id INTEGER NOT NULL,
        sender_name TEXT NOT NULL,
        text TEXT NOT NULL,
        sent_at REAL NOT NULL,
        saved_at REAL NOT NULL,
        attachment_kind TEXT NOT NULL DEFAULT 'none',
        media_asset_id TEXT REFERENCES media_assets(id) ON DELETE SET NULL,
        payload TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL,
        UNIQUE(account_id, chat_id, message_id)
    );
    CREATE INDEX IF NOT EXISTS idx_archive_account_date
        ON message_archive(account_id, sent_at DESC);
    CREATE INDEX IF NOT EXISTS idx_archive_chat ON message_archive(account_id, chat_id);
    CREATE INDEX IF NOT EXISTS idx_archive_sender ON message_archive(account_id, sender_name);
    CREATE INDEX IF NOT EXISTS idx_archive_kind ON message_archive(account_id, attachment_kind);
    CREATE INDEX IF NOT EXISTS idx_archive_expiry ON message_archive(account_id, saved_at);

    CREATE TABLE IF NOT EXISTS demo_profiles (
        id TEXT PRIMARY KEY NOT NULL,
        account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        display_name TEXT NOT NULL,
        payload TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_demo_profiles_account ON demo_profiles(account_id);

    CREATE TABLE IF NOT EXISTS demo_chats (
        id TEXT PRIMARY KEY NOT NULL,
        account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        title TEXT NOT NULL,
        is_group INTEGER NOT NULL DEFAULT 0,
        is_channel INTEGER NOT NULL DEFAULT 0,
        payload TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_demo_chats_account ON demo_chats(account_id, updated_at DESC);

    CREATE TABLE IF NOT EXISTS demo_messages (
        id TEXT PRIMARY KEY NOT NULL,
        chat_id TEXT NOT NULL REFERENCES demo_chats(id) ON DELETE CASCADE,
        sent_at REAL NOT NULL,
        is_outgoing INTEGER NOT NULL DEFAULT 0,
        attachment_kind TEXT NOT NULL DEFAULT 'none',
        payload TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_demo_messages_chat ON demo_messages(chat_id, sent_at);

    CREATE TABLE IF NOT EXISTS themes (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        is_builtin INTEGER NOT NULL DEFAULT 0,
        payload TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_themes_builtin ON themes(is_builtin);

    CREATE TABLE IF NOT EXISTS presets (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        kind TEXT NOT NULL,
        preset_payload TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_presets_kind ON presets(kind);

    CREATE TABLE IF NOT EXISTS app_settings (
        key TEXT PRIMARY KEY NOT NULL,
        value TEXT NOT NULL,
        updated_at REAL NOT NULL
    );
    """
}

public final class DatabaseMigrator {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    @discardableResult
    public func migrate() throws -> Int {
        let current = try currentVersion()
        guard current <= DatabaseSchema.currentVersion else {
            throw DatabaseError.corrupt("Database schema \(current) is newer than this app supports (\(DatabaseSchema.currentVersion)).")
        }
        guard current < DatabaseSchema.currentVersion else {
            _ = try database.integrityCheck()
            return current
        }

        for migration in DatabaseSchema.migrations.sorted(by: { $0.version < $1.version }) where migration.version > current {
            try database.transaction {
                try database.executeScript(migration.sql)
                try database.executeScript("PRAGMA user_version = \(migration.version);")
            }
        }
        _ = try database.integrityCheck()
        return DatabaseSchema.currentVersion
    }

    public func currentVersion() throws -> Int {
        let rows = try database.query("PRAGMA user_version;")
        return rows.first?.int("user_version") ?? 0
    }
}
