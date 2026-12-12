import Foundation
import TGVisualCore

public final class MediaAssetRepository: @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    public func upsert(_ asset: MediaAsset) throws {
        try database.execute("""
        INSERT INTO media_assets (id, kind, relative_path, content_type, byte_size, sha256, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            kind = excluded.kind,
            relative_path = excluded.relative_path,
            content_type = excluded.content_type,
            byte_size = excluded.byte_size,
            sha256 = excluded.sha256,
            updated_at = excluded.updated_at;
        """, [
            .text(asset.id.uuidString.lowercased()),
            .text(asset.kind.rawValue),
            .text(asset.relativePath),
            .text(asset.contentTypeIdentifier),
            .int(asset.byteSize),
            .text(asset.sha256),
            .date(asset.createdAt),
            .date(asset.updatedAt)
        ])
    }

    public func asset(id: UUID) throws -> MediaAsset? {
        try database.query("SELECT * FROM media_assets WHERE id = ? LIMIT 1;", [.text(id.uuidString.lowercased())])
            .first
            .map(decode)
    }

    public func allAssets() throws -> [MediaAsset] {
        try database.query("SELECT * FROM media_assets ORDER BY created_at ASC;").map(decode)
    }

    public func delete(id: UUID) throws {
        try database.execute("DELETE FROM media_assets WHERE id = ?;", [.text(id.uuidString.lowercased())])
    }

    public func deleteAll() throws {
        try database.execute("DELETE FROM media_assets;")
    }

    public func totalBytes() throws -> Int {
        Int(try database.scalarInt("SELECT COALESCE(SUM(byte_size), 0) AS value FROM media_assets;") ?? 0)
    }

    private func decode(_ row: SQLRow) throws -> MediaAsset {
        guard let id = row.uuid("id"),
              let kindRaw = row.string("kind"),
              let kind = AttachmentKind(rawValue: kindRaw),
              let path = row.string("relative_path"),
              let contentType = row.string("content_type"),
              let sha = row.string("sha256") else {
            throw AppError.database("Media asset row is malformed.")
        }
        return MediaAsset(
            id: id,
            kind: kind,
            relativePath: path,
            contentTypeIdentifier: contentType,
            byteSize: row.int("byte_size") ?? 0,
            sha256: sha,
            createdAt: row.date("created_at") ?? Date(),
            updatedAt: row.date("updated_at") ?? Date()
        )
    }
}
