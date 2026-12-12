import Foundation
import TGVisualCore

public final class SettingsRepository: @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    public func value(for key: String) throws -> String? {
        try database.query("SELECT value FROM app_settings WHERE key = ? LIMIT 1;", [.text(key)])
            .first?.string("value")
    }

    public func set(_ value: String, for key: String) throws {
        try database.execute("""
        INSERT INTO app_settings (key, value, updated_at) VALUES (?, ?, ?)
        ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at;
        """, [.text(key), .text(value), .date(Date())])
    }

    public func remove(_ key: String) throws {
        try database.execute("DELETE FROM app_settings WHERE key = ?;", [.text(key)])
    }

    public func all() throws -> [AppSetting] {
        try database.query("SELECT * FROM app_settings ORDER BY key ASC;").compactMap { row in
            guard let key = row.string("key"), let value = row.string("value") else { return nil }
            return AppSetting(
                key: key,
                value: value,
                updatedAt: row.date("updated_at") ?? Date()
            )
        }
    }

    public func archiveSettings() throws -> ArchiveSettings {
        guard let raw = try value(for: AppSettingKey.archiveSettings) else {
            return ArchiveSettings()
        }
        do {
            return try JSONCoding.decodeString(ArchiveSettings.self, from: raw)
        } catch {
            throw AppError.database("Archive settings are unreadable.")
        }
    }

    public func setArchiveSettings(_ settings: ArchiveSettings) throws {
        let validated = try settings.validated()
        try set(try JSONCoding.string(validated), for: AppSettingKey.archiveSettings)
    }

    public func selectedThemeID() throws -> String? {
        try value(for: AppSettingKey.selectedThemeID)
    }

    public func setSelectedThemeID(_ id: String) throws {
        try set(id, for: AppSettingKey.selectedThemeID)
    }
}
