import Foundation
import TGVisualCore

public struct DemoProfile: VisualEntity {
    public var id: UUID
    public var accountID: UUID
    public var displayName: String
    public var username: String
    public var bio: String
    public var avatarMediaID: UUID?
    public var showsPremium: Bool
    public var level: Int
    public var badgeText: String
    public var sourceType: VisualSourceType
    public var createdAt: Date
    public var updatedAt: Date

    public var entityType: VisualEntityType { .demoProfile }
    public var isDemo: Bool { true }

    public init(
        id: UUID = UUID(),
        accountID: UUID,
        displayName: String,
        username: String = "demo_user",
        bio: String = "Demonstration profile",
        avatarMediaID: UUID? = nil,
        showsPremium: Bool = false,
        level: Int = 12,
        badgeText: String = "DEMO",
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.accountID = accountID
        self.displayName = displayName
        self.username = username
        self.bio = bio
        self.avatarMediaID = avatarMediaID
        self.showsPremium = showsPremium
        self.level = level
        self.badgeText = badgeText
        self.sourceType = .demoObject
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func validated() throws -> DemoProfile {
        var copy = self
        copy.displayName = try InputValidation.required(displayName, field: "Demo display name", maxLength: 64)
        copy.username = try InputValidation.required(username, field: "Demo username", maxLength: 32)
        copy.bio = try InputValidation.optional(bio, field: "Demo bio", maxLength: 200) ?? ""
        guard level >= 1, level <= 999 else { throw ValidationError.outOfRange("Demo level", 1, 999) }
        return copy
    }
}

public struct DemoChat: VisualEntity {
    public var id: UUID
    public var accountID: UUID
    public var title: String
    public var participantName: String
    public var participantUsername: String
    public var avatarMediaID: UUID?
    public var isGroup: Bool
    public var isChannel: Bool
    public var sourceType: VisualSourceType
    public var createdAt: Date
    public var updatedAt: Date

    public var entityType: VisualEntityType { .demoChat }
    public var isDemo: Bool { true }

    public init(
        id: UUID = UUID(),
        accountID: UUID,
        title: String,
        participantName: String = "Demo Person",
        participantUsername: String = "@demo_person",
        avatarMediaID: UUID? = nil,
        isGroup: Bool = false,
        isChannel: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.accountID = accountID
        self.title = title
        self.participantName = participantName
        self.participantUsername = participantUsername
        self.avatarMediaID = avatarMediaID
        self.isGroup = isGroup
        self.isChannel = isChannel
        self.sourceType = .demoObject
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func validated() throws -> DemoChat {
        var copy = self
        copy.title = try InputValidation.required(title, field: "Demo chat title", maxLength: 64)
        copy.participantName = try InputValidation.required(participantName, field: "Participant name", maxLength: 64)
        copy.participantUsername = try InputValidation.optional(participantUsername, field: "Participant username", maxLength: 32) ?? ""
        guard !(isGroup && isChannel) else {
            throw ValidationError.outOfRange("Chat kind", 0, 1)
        }
        return copy
    }
}

public struct DemoMessage: VisualEntity {
    public var id: UUID
    public var chatID: UUID
    public var isOutgoing: Bool
    public var senderName: String
    public var text: String
    public var sentAt: Date
    public var attachmentKind: AttachmentKind
    public var attachmentMediaID: UUID?
    public var sourceType: VisualSourceType
    public var createdAt: Date
    public var updatedAt: Date

    public var entityType: VisualEntityType { .demoMessage }
    public var isDemo: Bool { true }

    public init(
        id: UUID = UUID(),
        chatID: UUID,
        isOutgoing: Bool = false,
        senderName: String = "Demo Person",
        text: String,
        sentAt: Date = Date(),
        attachmentKind: AttachmentKind = .none,
        attachmentMediaID: UUID? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.chatID = chatID
        self.isOutgoing = isOutgoing
        self.senderName = senderName
        self.text = text
        self.sentAt = sentAt
        self.attachmentKind = attachmentKind
        self.attachmentMediaID = attachmentMediaID
        self.sourceType = .demoObject
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func validated() throws -> DemoMessage {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || attachmentKind != .none else {
            throw ValidationError.emptyField("Demo message")
        }
        guard text.count <= 4_096 else { throw ValidationError.tooLong("Demo message", max: 4_096) }
        return self
    }
}
