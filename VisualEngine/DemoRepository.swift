import Foundation
import TGVisualCore
import TGVisualData

/// Demo Studio storage. Every object is hard-coded as `demoObject`; there is no API
/// that can turn it into a Telegram object.
public actor DemoRepository {
    private let database: SQLiteDatabase
    public private(set) var accountID: UUID

    public init(database: SQLiteDatabase, accountID: UUID) {
        self.database = database
        self.accountID = accountID
    }

    public func switchAccount(_ id: UUID) {
        accountID = id
    }

    // MARK: - Profiles

    public func profiles() throws -> [DemoProfile] {
        try database.query("SELECT * FROM demo_profiles WHERE account_id = ? ORDER BY updated_at DESC;", [accountKey])
            .map { try RepositorySupport.decode(DemoProfile.self, from: $0) }
    }

    @discardableResult
    public func saveProfile(_ profile: DemoProfile) throws -> DemoProfile {
        var profile = try profile.validated()
        profile.accountID = accountID
        profile.updatedAt = Date()
        let payload = try RepositorySupport.payload(profile)
        try database.execute("""
        INSERT INTO demo_profiles (id, account_id, display_name, payload, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            display_name = excluded.display_name,
            payload = excluded.payload,
            updated_at = excluded.updated_at;
        """, [
            .text(profile.id.uuidString.lowercased()), accountKey, .text(profile.displayName),
            .text(payload), .date(profile.createdAt), .date(profile.updatedAt)
        ])
        return profile
    }

    public func deleteProfile(id: UUID) throws {
        try database.execute("DELETE FROM demo_profiles WHERE id = ? AND account_id = ?;", [
            .text(id.uuidString.lowercased()), accountKey
        ])
    }

    // MARK: - Chats

    public func chats() throws -> [DemoChat] {
        try database.query("SELECT * FROM demo_chats WHERE account_id = ? ORDER BY updated_at DESC;", [accountKey])
            .map { try RepositorySupport.decode(DemoChat.self, from: $0) }
    }

    @discardableResult
    public func saveChat(_ chat: DemoChat) throws -> DemoChat {
        var chat = try chat.validated()
        chat.accountID = accountID
        chat.updatedAt = Date()
        let payload = try RepositorySupport.payload(chat)
        try database.execute("""
        INSERT INTO demo_chats (id, account_id, title, is_group, is_channel, payload, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            title = excluded.title,
            is_group = excluded.is_group,
            is_channel = excluded.is_channel,
            payload = excluded.payload,
            updated_at = excluded.updated_at;
        """, [
            .text(chat.id.uuidString.lowercased()), accountKey, .text(chat.title),
            .bool(chat.isGroup), .bool(chat.isChannel), .text(payload),
            .date(chat.createdAt), .date(chat.updatedAt)
        ])
        return chat
    }

    public func deleteChat(id: UUID) throws {
        try database.execute("DELETE FROM demo_chats WHERE id = ? AND account_id = ?;", [
            .text(id.uuidString.lowercased()), accountKey
        ])
    }

    // MARK: - Messages

    public func messages(chatID: UUID) throws -> [DemoMessage] {
        try database.query("""
        SELECT * FROM demo_messages WHERE chat_id = ? ORDER BY sent_at ASC, created_at ASC;
        """, [.text(chatID.uuidString.lowercased())])
            .map { try RepositorySupport.decode(DemoMessage.self, from: $0) }
    }

    @discardableResult
    public func saveMessage(_ message: DemoMessage) throws -> DemoMessage {
        var message = try message.validated()
        message.updatedAt = Date()
        let payload = try RepositorySupport.payload(message)
        try database.execute("""
        INSERT INTO demo_messages (
            id, chat_id, sent_at, is_outgoing, attachment_kind, payload, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            sent_at = excluded.sent_at,
            is_outgoing = excluded.is_outgoing,
            attachment_kind = excluded.attachment_kind,
            payload = excluded.payload,
            updated_at = excluded.updated_at;
        """, [
            .text(message.id.uuidString.lowercased()), .text(message.chatID.uuidString.lowercased()),
            .date(message.sentAt), .bool(message.isOutgoing), .text(message.attachmentKind.rawValue),
            .text(payload), .date(message.createdAt), .date(message.updatedAt)
        ])
        return message
    }

    public func deleteMessage(id: UUID) throws {
        try database.execute("DELETE FROM demo_messages WHERE id = ?;", [.text(id.uuidString.lowercased())])
    }

    public func reset() throws {
        try database.transaction {
            try database.execute("""
            DELETE FROM demo_messages WHERE chat_id IN (SELECT id FROM demo_chats WHERE account_id = ?);
            """, [accountKey])
            try database.execute("DELETE FROM demo_chats WHERE account_id = ?;", [accountKey])
            try database.execute("DELETE FROM demo_profiles WHERE account_id = ?;", [accountKey])
        }
    }

    private var accountKey: SQLValue {
        .text(accountID.uuidString.lowercased())
    }
}
