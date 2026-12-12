import Foundation
import TGVisualCore

public struct Account: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var tdlibUserID: Int64?
    public var displayName: String
    public var phoneMasked: String?
    public var username: String?
    public var isActive: Bool
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        tdlibUserID: Int64? = nil,
        displayName: String,
        phoneMasked: String? = nil,
        username: String? = nil,
        isActive: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.tdlibUserID = tdlibUserID
        self.displayName = displayName
        self.phoneMasked = phoneMasked
        self.username = username
        self.isActive = isActive
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var accountKey: String {
        if let tdlibUserID { return "tg-\(tdlibUserID)" }
        return "local-\(id.uuidString.lowercased())"
    }
}

public struct MediaAsset: VisualEntity {
    public var id: UUID
    public var kind: AttachmentKind
    public var relativePath: String
    public var contentTypeIdentifier: String
    public var byteSize: Int
    public var sha256: String
    public var sourceType: VisualSourceType
    public var createdAt: Date
    public var updatedAt: Date

    public var entityType: VisualEntityType { .mediaAsset }
    public var isDemo: Bool { false }

    public init(
        id: UUID = UUID(),
        kind: AttachmentKind,
        relativePath: String,
        contentTypeIdentifier: String,
        byteSize: Int,
        sha256: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.relativePath = relativePath
        self.contentTypeIdentifier = contentTypeIdentifier
        self.byteSize = byteSize
        self.sha256 = sha256
        self.sourceType = .localUser
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public enum PresetKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case visualProfile
    case giftCollection
    case starsBalance
    case fullVisual

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .visualProfile: "Profile"
        case .giftCollection: "Gifts"
        case .starsBalance: "Stars"
        case .fullVisual: "Full visual set"
        }
    }
}

public struct Preset: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: PresetKind
    public var payloadJSON: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        kind: PresetKind,
        payloadJSON: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.payloadJSON = payloadJSON
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func validated() throws -> Preset {
        var copy = self
        copy.name = try InputValidation.required(name, field: "Preset name", maxLength: 48)
        guard payloadJSON.utf8.count <= 5 * 1_024 * 1_024 else {
            throw ValidationError.tooLong("Preset payload", max: 5_242_880)
        }
        return copy
    }
}

public struct AppSetting: Codable, Hashable, Sendable {
    public var key: String
    public var value: String
    public var updatedAt: Date

    public init(key: String, value: String, updatedAt: Date = Date()) {
        self.key = key
        self.value = value
        self.updatedAt = updatedAt
    }
}

public enum AppSettingKey {
    public static let activeAccountID = "active.account.id"
    public static let selectedThemeID = "theme.selected.id"
    public static let archiveSettings = "archive.settings"
    public static let hasCompletedOnboarding = "onboarding.completed"
    public static let localModeEnabled = "local.mode.enabled"
    public static let visualFormatVersion = "visual.format.version"
}

public struct BackupSnapshot: Codable, Sendable {
    public var schemaVersion: Int
    public var createdAt: Date
    public var appVersion: String
    public var includesArchive: Bool
    public var profiles: [VisualProfile]
    public var gifts: [VisualGift]
    public var balances: [VisualBalance]
    public var transactions: [VisualTransaction]
    public var badges: [VisualBadge]
    public var levels: [VisualLevel]
    public var overrides: [VisualOverride]
    public var history: [VisualHistoryEntry]
    public var themes: [AppTheme]
    public var presets: [Preset]
    public var demoProfiles: [DemoProfile]
    public var demoChats: [DemoChat]
    public var demoMessages: [DemoMessage]
    public var archivedMessages: [ArchivedMessage]
    public var mediaAssets: [MediaAsset]

    public init(
        schemaVersion: Int = 1,
        createdAt: Date = Date(),
        appVersion: String,
        includesArchive: Bool,
        profiles: [VisualProfile] = [],
        gifts: [VisualGift] = [],
        balances: [VisualBalance] = [],
        transactions: [VisualTransaction] = [],
        badges: [VisualBadge] = [],
        levels: [VisualLevel] = [],
        overrides: [VisualOverride] = [],
        history: [VisualHistoryEntry] = [],
        themes: [AppTheme] = [],
        presets: [Preset] = [],
        demoProfiles: [DemoProfile] = [],
        demoChats: [DemoChat] = [],
        demoMessages: [DemoMessage] = [],
        archivedMessages: [ArchivedMessage] = [],
        mediaAssets: [MediaAsset] = []
    ) {
        self.schemaVersion = schemaVersion
        self.createdAt = createdAt
        self.appVersion = appVersion
        self.includesArchive = includesArchive
        self.profiles = profiles
        self.gifts = gifts
        self.balances = balances
        self.transactions = transactions
        self.badges = badges
        self.levels = levels
        self.overrides = overrides
        self.history = history
        self.themes = themes
        self.presets = presets
        self.demoProfiles = demoProfiles
        self.demoChats = demoChats
        self.demoMessages = demoMessages
        self.archivedMessages = archivedMessages
        self.mediaAssets = mediaAssets
    }
}

public struct SettingsExport: Codable, Sendable {
    public var schemaVersion: Int
    public var createdAt: Date
    public var appVersion: String
    public var themes: [AppTheme]
    public var presets: [Preset]
    public var settings: [AppSetting]
    public var selectedThemeID: String?

    public init(
        schemaVersion: Int = 1,
        createdAt: Date = Date(),
        appVersion: String,
        themes: [AppTheme],
        presets: [Preset],
        settings: [AppSetting],
        selectedThemeID: String?
    ) {
        self.schemaVersion = schemaVersion
        self.createdAt = createdAt
        self.appVersion = appVersion
        self.themes = themes
        self.presets = presets
        self.settings = settings
        self.selectedThemeID = selectedThemeID
    }
}
