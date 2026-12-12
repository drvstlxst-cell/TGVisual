import Foundation
import TGVisualCore

public struct TelegramUser: Identifiable, Codable, Hashable, Sendable {
    public let id: Int64
    public let firstName: String
    public let lastName: String
    public let username: String?
    public let phoneNumber: String?
    public let bio: String
    public let profilePhotoFileID: Int32?
    public let isPremium: Bool

    public init(
        id: Int64,
        firstName: String,
        lastName: String,
        username: String? = nil,
        phoneNumber: String? = nil,
        bio: String = "",
        profilePhotoFileID: Int32? = nil,
        isPremium: Bool = false
    ) {
        self.id = id
        self.firstName = firstName
        self.lastName = lastName
        self.username = username
        self.phoneNumber = phoneNumber
        self.bio = bio
        self.profilePhotoFileID = profilePhotoFileID
        self.isPremium = isPremium
    }

    public var displayName: String {
        let name = [firstName, lastName].filter { !$0.isEmpty }.joined(separator: " ")
        return name.isEmpty ? (username.map { "@\($0)" } ?? "Telegram user") : name
    }

    public var initials: String {
        let parts = [firstName, lastName].filter { !$0.isEmpty }
        return String(parts.compactMap(\.first).prefix(2))
    }
}

public enum TelegramChatKind: String, Codable, Sendable {
    case privateChat
    case group
    case channel
    case secret
    case unknown

    public var label: String {
        switch self {
        case .privateChat: "Private"
        case .group: "Group"
        case .channel: "Channel"
        case .secret: "Secret"
        case .unknown: "Chat"
        }
    }
}

public struct TelegramChat: Identifiable, Codable, Hashable, Sendable {
    public let id: Int64
    public let title: String
    public let kind: TelegramChatKind
    public let unreadCount: Int
    public let isPinned: Bool
    public let isArchived: Bool
    public let isMuted: Bool
    public let hasProtectedContent: Bool
    public let photoFileID: Int32?
    public let lastMessagePreview: String
    public let lastMessageDate: Date?

    public init(
        id: Int64,
        title: String,
        kind: TelegramChatKind,
        unreadCount: Int = 0,
        isPinned: Bool = false,
        isArchived: Bool = false,
        isMuted: Bool = false,
        hasProtectedContent: Bool = false,
        photoFileID: Int32? = nil,
        lastMessagePreview: String = "",
        lastMessageDate: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.unreadCount = unreadCount
        self.isPinned = isPinned
        self.isArchived = isArchived
        self.isMuted = isMuted
        self.hasProtectedContent = hasProtectedContent
        self.photoFileID = photoFileID
        self.lastMessagePreview = lastMessagePreview
        self.lastMessageDate = lastMessageDate
    }

    public var initials: String {
        String(title.split(separator: " ").compactMap(\.first).prefix(2))
    }
}

public struct TelegramAttachment: Codable, Hashable, Sendable {
    public let kind: AttachmentKind
    public let fileID: Int32?
    public let fileName: String
    public let mimeType: String
    public let byteSize: Int64
    public let width: Int
    public let height: Int
    public let duration: Int

    public init(
        kind: AttachmentKind,
        fileID: Int32?,
        fileName: String = "",
        mimeType: String = "",
        byteSize: Int64 = 0,
        width: Int = 0,
        height: Int = 0,
        duration: Int = 0
    ) {
        self.kind = kind
        self.fileID = fileID
        self.fileName = fileName
        self.mimeType = mimeType
        self.byteSize = byteSize
        self.width = width
        self.height = height
        self.duration = duration
    }
}

public struct TelegramMessage: Identifiable, Codable, Hashable, Sendable {
    public let id: Int64
    public let chatID: Int64
    public let senderID: Int64
    public var senderName: String
    public let isOutgoing: Bool
    public let date: Date
    public let editDate: Date?
    public let text: String
    public let attachment: TelegramAttachment?
    public let canBeSaved: Bool
    public let hasProtectedContent: Bool
    public let isSecretChat: Bool
    public let isEdited: Bool
    public let replyToMessageID: Int64?
    public let reactions: [String: Int]

    public init(
        id: Int64,
        chatID: Int64,
        senderID: Int64,
        senderName: String = "",
        isOutgoing: Bool,
        date: Date,
        editDate: Date? = nil,
        text: String,
        attachment: TelegramAttachment? = nil,
        canBeSaved: Bool,
        hasProtectedContent: Bool,
        isSecretChat: Bool,
        isEdited: Bool = false,
        replyToMessageID: Int64? = nil,
        reactions: [String: Int] = [:]
    ) {
        self.id = id
        self.chatID = chatID
        self.senderID = senderID
        self.senderName = senderName
        self.isOutgoing = isOutgoing
        self.date = date
        self.editDate = editDate
        self.text = text
        self.attachment = attachment
        self.canBeSaved = canBeSaved
        self.hasProtectedContent = hasProtectedContent
        self.isSecretChat = isSecretChat
        self.isEdited = isEdited
        self.replyToMessageID = replyToMessageID
        self.reactions = reactions
    }

    /// The archive refuses secret chats, self-destructing media, protected content,
    /// and anything TDLib explicitly marks as non-saveable.
    public var isArchiveEligible: Bool {
        canBeSaved && !hasProtectedContent && !isSecretChat
    }
}

public struct TelegramCodeInfo: Codable, Hashable, Sendable {
    public let phoneNumber: String
    public let isViaApp: Bool
    public let timeout: Int

    public init(phoneNumber: String, isViaApp: Bool, timeout: Int) {
        self.phoneNumber = phoneNumber
        self.isViaApp = isViaApp
        self.timeout = timeout
    }
}

public enum TelegramAuthorizationState: Equatable, Sendable {
    case unknown
    case unavailable(String)
    case closed
    case waitTdlibParameters
    case waitPhoneNumber
    case waitCode(TelegramCodeInfo)
    case waitPassword(hint: String)
    case waitRegistration
    case ready(TelegramUser)
    case loggingOut
    case error(String)

    public var isAuthenticated: Bool {
        if case .ready = self { return true }
        return false
    }

    public var shortLabel: String {
        switch self {
        case .unknown: "Starting"
        case .unavailable: "Unavailable"
        case .closed: "Signed out"
        case .waitTdlibParameters: "Configuring"
        case .waitPhoneNumber: "Phone number"
        case .waitCode: "Verification code"
        case .waitPassword: "Two-step password"
        case .waitRegistration: "Registration"
        case .ready: "Connected"
        case .loggingOut: "Signing out"
        case .error: "Error"
        }
    }
}

public enum TelegramConnectionState: Equatable, Sendable {
    case unknown
    case waitingForNetwork
    case connecting
    case updating
    case ready
    case offline

    public var label: String {
        switch self {
        case .unknown: "Unknown"
        case .waitingForNetwork: "Waiting for network"
        case .connecting: "Connecting"
        case .updating: "Updating"
        case .ready: "Online"
        case .offline: "Offline"
        }
    }
}

public struct TelegramUpdate: Sendable {
    public let type: String
    public let value: TDLibValue

    public init(type: String, value: TDLibValue) {
        self.type = type
        self.value = value
    }
}

public struct TelegramError: Error, LocalizedError, Sendable, Equatable {
    public let code: Int
    public let message: String
    public let method: String?

    public init(code: Int, message: String, method: String? = nil) {
        self.code = code
        self.message = message
        self.method = method
    }

    public var errorDescription: String? { message }

    public var isAuthenticationError: Bool {
        code == 400 || code == 401 || code == 420
    }

    public var isFloodWait: Bool {
        code == 429
    }
}
