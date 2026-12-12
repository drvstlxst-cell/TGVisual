import Foundation
import TGVisualCore

public actor ThemeRepository: ThemeStore {
    private let database: SQLiteDatabase
    private let settings: SettingsRepository

    public init(database: SQLiteDatabase) {
        self.database = database
        self.settings = SettingsRepository(database: database)
    }

    public func selectedThemeID() async throws -> String? {
        try settings.selectedThemeID()
    }

    public func saveSelectedThemeID(_ id: String) async throws {
        try settings.setSelectedThemeID(id)
    }

    public func customThemes() async throws -> [AppTheme] {
        try database.query("SELECT payload FROM themes WHERE is_builtin = 0 ORDER BY updated_at DESC;")
            .map { try RepositorySupport.decode(AppTheme.self, from: $0) }
    }

    public func allStoredThemes() async throws -> [AppTheme] {
        try database.query("SELECT payload FROM themes ORDER BY is_builtin DESC, updated_at DESC;")
            .map { try RepositorySupport.decode(AppTheme.self, from: $0) }
    }

    public func upsertCustomTheme(_ theme: AppTheme) async throws {
        var theme = theme
        theme.isBuiltIn = false
        let payload = try RepositorySupport.payload(theme)
        try database.execute("""
        INSERT INTO themes (id, name, is_builtin, payload, created_at, updated_at)
        VALUES (?, ?, 0, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            is_builtin = 0,
            payload = excluded.payload,
            updated_at = excluded.updated_at;
        """, [
            .text(theme.id),
            .text(theme.name),
            .text(payload),
            .date(theme.createdAt),
            .date(theme.updatedAt)
        ])
    }

    public func deleteCustomTheme(id: String) async throws {
        try database.execute("DELETE FROM themes WHERE id = ? AND is_builtin = 0;", [.text(id)])
    }

    public func deleteAllCustomThemes() async throws {
        try database.execute("DELETE FROM themes WHERE is_builtin = 0;")
    }

    public func exportThemes() async throws -> [AppTheme] {
        try await allStoredThemes()
    }

    public func importThemes(_ themes: [AppTheme], overwrite: Bool = false) async throws {
        try database.transaction {
            for theme in themes where !theme.isBuiltIn && !AppTheme.builtIns.contains(where: { $0.id == theme.id }) {
                var copy = theme
                copy.isBuiltIn = false
                let payload = try RepositorySupport.payload(copy)
                let sql = overwrite
                    ? """
                      INSERT INTO themes (id, name, is_builtin, payload, created_at, updated_at)
                      VALUES (?, ?, 0, ?, ?, ?)
                      ON CONFLICT(id) DO UPDATE SET name = excluded.name, payload = excluded.payload, updated_at = excluded.updated_at;
                      """
                    : """
                      INSERT OR IGNORE INTO themes (id, name, is_builtin, payload, created_at, updated_at)
                      VALUES (?, ?, 0, ?, ?, ?);
                      """
                try database.execute(sql, [
                    .text(copy.id), .text(copy.name), .text(payload), .date(copy.createdAt), .date(copy.updatedAt)
                ])
            }
        }
    }
}
