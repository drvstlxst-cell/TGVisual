import Foundation
import TGVisualCore

/// A locally stored copy of an ordinary Telegram message the user explicitly chose
/// to archive. Messages that Telegram marks as protected, secret, or self-destructing
/// are rejected before reaching this model.
public struct ArchivedMessage: VisualEntity {
    public var id: UUID
    public var accountID: UUID
    public var chatID: Int64
    public var messageID: Int64
    public var chatTitle: String
    public var senderID: Int64
    public var senderName: String
    public var text: String
    public var sentAt: Date
    public var savedAt: Date
    public var attachmentKind: AttachmentKind
    public var mediaAssetID: UUID?
    public var sourceType: VisualSourceType
    public var createdAt: Date
    public var updatedAt: Date

    public var entityType: VisualEntityType { .archivedMessage }
    public var isDemo: Bool { false }

    public init(
        id: UUID = UUID(),
        accountID: UUID,
        chatID: Int64,
        messageID: Int64,
        chatTitle: String,
        senderID: Int64,
        senderName: String,
        text: String,
        sentAt: Date,
        savedAt: Date = Date(),
        attachmentKind: AttachmentKind = .none,
        mediaAssetID: UUID? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.accountID = accountID
        self.chatID = chatID
        self.messageID = messageID
        self.chatTitle = chatTitle
        self.senderID = senderID
        self.senderName = senderName
        self.text = text
        self.sentAt = sentAt
        self.savedAt = savedAt
        self.attachmentKind = attachmentKind
        self.mediaAssetID = mediaAssetID
        self.sourceType = .localUser
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func validated() throws -> ArchivedMessage {
        guard chatID != 0, messageID != 0 else { throw ValidationError.invalidAmount }
        guard text.count <= 8_192 else { throw ValidationError.tooLong("Archived text", max: 8_192) }
        var copy = self
        copy.chatTitle = try InputValidation.required(chatTitle, field: "Chat title", maxLength: 128)
        copy.senderName = try InputValidation.required(senderName, field: "Sender name", maxLength: 128)
        return copy
    }
}

public struct ArchiveFilter: Equatable, Sendable {
    public var searchText: String
    public var senderName: String?
    public var fromDate: Date?
    public var toDate: Date?
    public var attachmentKind: AttachmentKind?

    public init(
        searchText: String = "",
        senderName: String? = nil,
        fromDate: Date? = nil,
        toDate: Date? = nil,
        attachmentKind: AttachmentKind? = nil
    ) {
        self.searchText = searchText
        self.senderName = senderName
        self.fromDate = fromDate
        self.toDate = toDate
        self.attachmentKind = attachmentKind
    }

    public var isEmpty: Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && senderName == nil && fromDate == nil && toDate == nil && attachmentKind == nil
    }
}

public struct ArchiveSettings: Codable, Equatable, Sendable {
    public var retentionDays: Int
    public var maxBytes: Int
    public var isEnabled: Bool

    public init(retentionDays: Int = 365, maxBytes: Int = 512 * 1_024 * 1_024, isEnabled: Bool = false) {
        self.retentionDays = retentionDays
        self.maxBytes = maxBytes
        self.isEnabled = isEnabled
    }

    public func validated() throws -> ArchiveSettings {
        guard retentionDays == 0 || (retentionDays >= 1 && retentionDays <= 3_650) else {
            throw ValidationError.outOfRange("Retention", 0, 3_650)
        }
        guard maxBytes >= 10 * 1_024 * 1_024, maxBytes <= 5 * 1_024 * 1_024 * 1_024 else {
            throw ValidationError.outOfRange("Archive limit", 10, 5_120)
        }
        return self
    }
}
