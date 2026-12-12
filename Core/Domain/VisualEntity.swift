import Foundation

/// Every visual object in TG VISUAL declares where it came from.
///
/// Real Telegram payloads are never mutated. A `localOverride` is a display-only
/// change stored in the local database, and a `demoObject` is an explicitly marked
/// fictitious object that cannot be published to Telegram.
public enum VisualSourceType: String, Codable, CaseIterable, Sendable {
    case realTelegram
    case localOverride
    case demoObject
    case localUser

    public var isDemo: Bool { self == .demoObject }
    public var label: String {
        switch self {
        case .realTelegram: "Telegram"
        case .localOverride: "Local override"
        case .demoObject: "DEMO"
        case .localUser: "Local"
        }
    }
}

public enum VisualEntityType: String, Codable, CaseIterable, Sendable {
    case profile
    case gift
    case balance
    case transaction
    case badge
    case level
    case override
    case history
    case archivedMessage
    case demoChat
    case demoMessage
    case demoProfile
    case theme
    case preset
    case mediaAsset
}

public enum VisualOperation: String, Codable, Sendable {
    case create
    case update
    case delete
    case undo
    case redo
    case reset
    case archive
    case restore
    case importData
    case exportData
}

public protocol VisualEntity: Identifiable, Codable, Hashable, Sendable {
    var id: UUID { get }
    var entityType: VisualEntityType { get }
    var sourceType: VisualSourceType { get }
    var createdAt: Date { get }
    var updatedAt: Date { get }
    var isDemo: Bool { get }
}

public enum GiftRarity: String, Codable, CaseIterable, Identifiable, Sendable {
    case common
    case uncommon
    case rare
    case epic
    case legendary
    case unique

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .common: "Common"
        case .uncommon: "Uncommon"
        case .rare: "Rare"
        case .epic: "Epic"
        case .legendary: "Legendary"
        case .unique: "Unique"
        }
    }

    public var sortOrder: Int {
        switch self {
        case .common: 0
        case .uncommon: 1
        case .rare: 2
        case .epic: 3
        case .legendary: 4
        case .unique: 5
        }
    }
}

public enum TransactionKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case credit
    case debit
    case adjustment

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .credit: "Credit"
        case .debit: "Debit"
        case .adjustment: "Adjustment"
        }
    }
}

public enum AttachmentKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case image
    case animation
    case video
    case document
    case audio
    case voice

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .none: "None"
        case .image: "Image"
        case .animation: "Animation"
        case .video: "Video"
        case .document: "Document"
        case .audio: "Audio"
        case .voice: "Voice"
        }
    }
}

/// A stable, source-aware display value. The UI can always show which layer won.
public struct SourcedValue<Value: Sendable & Equatable>: Sendable, Equatable {
    public let value: Value
    public let source: VisualSourceType

    public init(_ value: Value, source: VisualSourceType) {
        self.value = value
        self.source = source
    }
}

public enum VisualDisclosure {
    public static let demoNotice = "This object is a local demonstration. It is not a real Telegram gift, balance, Premium subscription, level, badge, or payment."
    public static let overrideNotice = "This change is stored only on this device. Telegram was not modified."
    public static let archiveNotice = "Only messages you explicitly archive and that Telegram permits to be saved are stored locally."
    public static let exportNotice = "DEMO markings are burned into exported previews and cannot be disabled."
}
