import Foundation
import TGVisualCore

public final class PresetRepository: @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    @discardableResult
    public func save(_ preset: Preset) throws -> Preset {
        let preset = try preset.validated()
        try database.execute("""
        INSERT INTO presets (id, name, kind, preset_payload, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            kind = excluded.kind,
            preset_payload = excluded.preset_payload,
            updated_at = excluded.updated_at;
        """, [
            .text(preset.id.uuidString.lowercased()),
            .text(preset.name),
            .text(preset.kind.rawValue),
            .text(preset.payloadJSON),
            .date(preset.createdAt),
            .date(preset.updatedAt)
        ])
        return preset
    }

    public func all() throws -> [Preset] {
        try database.query("SELECT * FROM presets ORDER BY updated_at DESC;").map(decode)
    }

    public func presets(kind: PresetKind) throws -> [Preset] {
        try database.query("SELECT * FROM presets WHERE kind = ? ORDER BY updated_at DESC;", [.text(kind.rawValue)])
            .map(decode)
    }

    public func preset(id: UUID) throws -> Preset? {
        try database.query("SELECT * FROM presets WHERE id = ? LIMIT 1;", [.text(id.uuidString.lowercased())])
            .first
            .map(decode)
    }

    public func delete(id: UUID) throws {
        try database.execute("DELETE FROM presets WHERE id = ?;", [.text(id.uuidString.lowercased())])
    }

    public func deleteAll() throws {
        try database.execute("DELETE FROM presets;")
    }

    private func decode(_ row: SQLRow) throws -> Preset {
        guard let id = row.uuid("id"),
              let name = row.string("name"),
              let kindRaw = row.string("kind"),
              let kind = PresetKind(rawValue: kindRaw),
              let payload = row.string("preset_payload") else {
            throw AppError.database("Preset row is malformed.")
        }
        return Preset(
            id: id,
            name: name,
            kind: kind,
            payloadJSON: payload,
            createdAt: row.date("created_at") ?? Date(),
            updatedAt: row.date("updated_at") ?? Date()
        )
    }
}
