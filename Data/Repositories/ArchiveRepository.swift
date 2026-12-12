import Foundation
import TGVisualCore

public final class ArchiveRepository: @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    @discardableResult
    public func save(_ message: ArchivedMessage) throws -> ArchivedMessage {
        let message = try message.validated()
        let payload = try RepositorySupport.payload(message)
        try database.execute("""
        INSERT INTO message_archive (
            id, account_id, chat_id, message_id, chat_title, sender_id, sender_name,
            text, sent_at, saved_at, attachment_kind, media_asset_id, payload, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(account_id, chat_id, message_id) DO UPDATE SET
            chat_title = excluded.chat_title,
            sender_name = excluded.sender_name,
            text = excluded.text,
            attachment_kind = excluded.attachment_kind,
            media_asset_id = excluded.media_asset_id,
            payload = excluded.payload,
            updated_at = excluded.updated_at;
        """, [
            .text(message.id.uuidString.lowercased()),
            .text(message.accountID.uuidString.lowercased()),
            .integer(message.chatID),
            .integer(message.messageID),
            .text(message.chatTitle),
            .integer(message.senderID),
            .text(message.senderName),
            .text(message.text),
            .date(message.sentAt),
            .date(message.savedAt),
            .text(message.attachmentKind.rawValue),
            message.mediaAssetID.map { .text($0.uuidString.lowercased()) } ?? .null,
            .text(payload),
            .date(message.createdAt),
            .date(message.updatedAt)
        ])
        return message
    }

    public func messages(accountID: UUID, limit: Int = 500) throws -> [ArchivedMessage] {
        try database.query("""
        SELECT * FROM message_archive WHERE account_id = ? ORDER BY sent_at DESC LIMIT ?;
        """, [.text(accountID.uuidString.lowercased()), .int(min(max(limit, 1), 5_000))])
            .map { try RepositorySupport.decode(ArchivedMessage.self, from: $0) }
    }

    public func messages(accountID: UUID, filter: ArchiveFilter, limit: Int = 1_000) throws -> [ArchivedMessage] {
        var sql = "SELECT * FROM message_archive WHERE account_id = ?"
        var bindings: [SQLValue] = [.text(accountID.uuidString.lowercased())]
        let search = filter.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !search.isEmpty {
            sql += " AND (text LIKE ? ESCAPE '\\' OR sender_name LIKE ? ESCAPE '\\' OR chat_title LIKE ? ESCAPE '\\')"
            let escaped = search
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "%", with: "\\%")
                .replacingOccurrences(of: "_", with: "\\_")
            let pattern = "%\(escaped)%"
            bindings.append(.text(pattern))
            bindings.append(.text(pattern))
            bindings.append(.text(pattern))
        }
        if let sender = filter.senderName, !sender.isEmpty {
            sql += " AND sender_name = ?"
            bindings.append(.text(sender))
        }
        if let fromDate = filter.fromDate {
            sql += " AND sent_at >= ?"
            bindings.append(.date(fromDate))
        }
        if let toDate = filter.toDate {
            sql += " AND sent_at <= ?"
            bindings.append(.date(toDate))
        }
        if let kind = filter.attachmentKind {
            sql += " AND attachment_kind = ?"
            bindings.append(.text(kind.rawValue))
        }
        sql += " ORDER BY sent_at DESC LIMIT ?;"
        bindings.append(.int(min(max(limit, 1), 5_000)))
        return try database.query(sql, bindings).map { try RepositorySupport.decode(ArchivedMessage.self, from: $0) }
    }

    public func message(id: UUID) throws -> ArchivedMessage? {
        try database.query("SELECT * FROM message_archive WHERE id = ? LIMIT 1;", [.text(id.uuidString.lowercased())])
            .first
            .map { try RepositorySupport.decode(ArchivedMessage.self, from: $0) }
    }

    public func delete(id: UUID, accountID: UUID) throws {
        try database.execute("DELETE FROM message_archive WHERE id = ? AND account_id = ?;", [
            .text(id.uuidString.lowercased()), .text(accountID.uuidString.lowercased())
        ])
    }

    public func deleteChat(chatID: Int64, accountID: UUID) throws {
        try database.execute("DELETE FROM message_archive WHERE chat_id = ? AND account_id = ?;", [
            .integer(chatID), .text(accountID.uuidString.lowercased())
        ])
    }

    public func deleteAll(accountID: UUID) throws {
        try database.execute("DELETE FROM message_archive WHERE account_id = ?;", [.text(accountID.uuidString.lowercased())])
    }

    public func count(accountID: UUID) throws -> Int {
        let rows = try database.query("SELECT COUNT(*) AS value FROM message_archive WHERE account_id = ?;", [
            .text(accountID.uuidString.lowercased())
        ])
        return Int(rows.first?.int64("value") ?? 0)
    }

    public func byteSize(accountID: UUID) throws -> Int {
        let rows = try database.query("""
        SELECT COALESCE(SUM(LENGTH(a.text) + COALESCE(m.byte_size, 0)), 0) AS value
        FROM message_archive a
        LEFT JOIN media_assets m ON m.id = a.media_asset_id
        WHERE a.account_id = ?;
        """, [.text(accountID.uuidString.lowercased())])
        return Int(rows.first?.int64("value") ?? 0)
    }

    public func distinctSenders(accountID: UUID) throws -> [String] {
        try database.query("""
        SELECT DISTINCT sender_name FROM message_archive WHERE account_id = ? ORDER BY sender_name COLLATE NOCASE;
        """, [.text(accountID.uuidString.lowercased())]).compactMap { $0.string("sender_name") }
    }

    public func distinctChats(accountID: UUID) throws -> [(id: Int64, title: String)] {
        let rows = try database.query("""
        SELECT chat_id, chat_title, MAX(sent_at) AS latest
        FROM message_archive WHERE account_id = ?
        GROUP BY chat_id, chat_title ORDER BY latest DESC;
        """, [.text(accountID.uuidString.lowercased())])
        return rows.compactMap { row in
            guard let id = row.int64("chat_id"), let title = row.string("chat_title") else { return nil }
            return (id, title)
        }
    }

    public func deleteExpired(accountID: UUID, retentionDays: Int, now: Date = Date()) throws -> Int {
        guard retentionDays > 0 else { return 0 }
        let cutoff = now.addingTimeInterval(-Double(retentionDays) * 86_400)
        let rows = try database.query("""
        SELECT id FROM message_archive WHERE account_id = ? AND saved_at < ?;
        """, [.text(accountID.uuidString.lowercased()), .date(cutoff)])
        guard !rows.isEmpty else { return 0 }
        try database.transaction {
            for row in rows {
                guard let id = row.uuid("id") else { continue }
                try delete(id: id, accountID: accountID)
            }
        }
        return rows.count
    }

    /// Removes the oldest archived entries until the stored text+media footprint is
    /// below `maxBytes`. Returns the number of removed entries.
    @discardableResult
    public func enforceLimit(accountID: UUID, maxBytes: Int) throws -> Int {
        guard maxBytes > 0 else { return 0 }
        var current = try byteSize(accountID: accountID)
        guard current > maxBytes else { return 0 }
        var removed = 0
        let rows = try database.query("""
        SELECT a.id, LENGTH(a.text) + COALESCE(m.byte_size, 0) AS entry_size
        FROM message_archive a
        LEFT JOIN media_assets m ON m.id = a.media_asset_id
        WHERE a.account_id = ?
        ORDER BY a.sent_at ASC;
        """, [.text(accountID.uuidString.lowercased())])
        try database.transaction {
            for row in rows {
                guard current > maxBytes, let id = row.uuid("id") else { return }
                let size = Int(row.int64("entry_size") ?? 0)
                try delete(id: id, accountID: accountID)
                current -= size
                removed += 1
            }
        }
        return removed
    }
}
