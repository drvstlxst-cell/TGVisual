import Foundation
import TGVisualCore

public struct VisualProfile: VisualEntity {
    public var id: UUID
    public var accountID: UUID
    public var displayName: String
    public var bio: String
    public var username: String?
    public var avatarMediaID: UUID?
    public var showsVisualPremium: Bool
    public var visualLevel: Int
    public var visualStars: Int
    public var accentHex: String
    public var sourceType: VisualSourceType
    public var createdAt: Date
    public var updatedAt: Date

    public var entityType: VisualEntityType { .profile }
    public var isDemo: Bool { sourceType == .demoObject }

    public init(
        id: UUID = UUID(),
        accountID: UUID,
        displayName: String,
        bio: String = "",
        username: String? = nil,
        avatarMediaID: UUID? = nil,
        showsVisualPremium: Bool = false,
        visualLevel: Int = 1,
        visualStars: Int = 0,
        accentHex: String = "#B794FF",
        sourceType: VisualSourceType = .localOverride,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.accountID = accountID
        self.displayName = displayName
        self.bio = bio
        self.username = username
        self.avatarMediaID = avatarMediaID
        self.showsVisualPremium = showsVisualPremium
        self.visualLevel = visualLevel
        self.visualStars = visualStars
        self.accentHex = accentHex
        self.sourceType = sourceType
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func validated() throws -> VisualProfile {
        var copy = self
        copy.displayName = try InputValidation.required(displayName, field: "Display name", maxLength: 64)
        copy.bio = try InputValidation.optional(bio, field: "Bio", maxLength: 300) ?? ""
        copy.username = try InputValidation.optional(username ?? "", field: "Username", maxLength: 32)
        guard visualLevel >= 1, visualLevel <= 999 else {
            throw ValidationError.outOfRange("Visual level", 1, 999)
        }
        guard visualStars >= 0, visualStars <= 1_000_000_000 else { throw ValidationError.invalidAmount }
        guard HexColor.isValid(accentHex) else { throw ValidationError.invalidColor }
        return copy
    }
}

public struct VisualGift: VisualEntity {
    public var id: UUID
    public var accountID: UUID
    public var title: String
    public var description: String
    public var collection: String
    public var rarity: GiftRarity
    public var demoValue: Int
    public var quantity: Int
    public var sortOrder: Int
    public var mediaAssetID: UUID?
    public var sourceType: VisualSourceType
    public var createdAt: Date
    public var updatedAt: Date

    public var entityType: VisualEntityType { .gift }
    public var isDemo: Bool { sourceType == .demoObject }

    public init(
        id: UUID = UUID(),
        accountID: UUID,
        title: String,
        description: String = "",
        collection: String = "Demo Collection",
        rarity: GiftRarity = .common,
        demoValue: Int = 0,
        quantity: Int = 1,
        sortOrder: Int = 0,
        mediaAssetID: UUID? = nil,
        sourceType: VisualSourceType = .demoObject,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.accountID = accountID
        self.title = title
        self.description = description
        self.collection = collection
        self.rarity = rarity
        self.demoValue = demoValue
        self.quantity = quantity
        self.sortOrder = sortOrder
        self.mediaAssetID = mediaAssetID
        self.sourceType = sourceType
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func validated(maxMediaBytes: Int = 25 * 1_024 * 1_024) throws -> VisualGift {
        var copy = self
        copy.title = try InputValidation.required(title, field: "Gift title", maxLength: 64)
        copy.description = try InputValidation.optional(description, field: "Gift description", maxLength: 300) ?? ""
        copy.collection = try InputValidation.required(collection, field: "Collection", maxLength: 48)
        guard demoValue >= 0, demoValue <= 1_000_000_000 else { throw ValidationError.invalidAmount }
        guard quantity >= 0, quantity <= 1_000_000 else { throw ValidationError.outOfRange("Quantity", 0, 1_000_000) }
        guard sortOrder >= 0, sortOrder <= 1_000_000 else { throw ValidationError.outOfRange("Sort order", 0, 1_000_000) }
        return copy
    }
}

public struct VisualBalance: VisualEntity {
    public var id: UUID
    public var accountID: UUID
    public var currency: String
    public var amount: Int
    public var sourceType: VisualSourceType
    public var createdAt: Date
    public var updatedAt: Date

    public var entityType: VisualEntityType { .balance }
    public var isDemo: Bool { sourceType == .demoObject }

    public init(
        id: UUID = UUID(),
        accountID: UUID,
        currency: String = "DEMO_STARS",
        amount: Int = 0,
        sourceType: VisualSourceType = .demoObject,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.accountID = accountID
        self.currency = currency
        self.amount = amount
        self.sourceType = sourceType
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func validated() throws -> VisualBalance {
        guard currency == "DEMO_STARS" else {
            throw ValidationError.invalidAmount
        }
        guard amount >= 0, amount <= 1_000_000_000 else { throw ValidationError.invalidAmount }
        return self
    }
}

public struct VisualTransaction: VisualEntity {
    public var id: UUID
    public var accountID: UUID
    public var balanceID: UUID
    public var kind: TransactionKind
    public var amount: Int
    public var note: String
    public var occurredAt: Date
    public var sourceType: VisualSourceType
    public var createdAt: Date
    public var updatedAt: Date

    public var entityType: VisualEntityType { .transaction }
    public var isDemo: Bool { sourceType == .demoObject }

    public init(
        id: UUID = UUID(),
        accountID: UUID,
        balanceID: UUID,
        kind: TransactionKind,
        amount: Int,
        note: String = "",
        occurredAt: Date = Date(),
        sourceType: VisualSourceType = .demoObject,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.accountID = accountID
        self.balanceID = balanceID
        self.kind = kind
        self.amount = amount
        self.note = note
        self.occurredAt = occurredAt
        self.sourceType = sourceType
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func validated() throws -> VisualTransaction {
        guard amount > 0, amount <= 1_000_000_000 else { throw ValidationError.invalidAmount }
        return self
    }

    public var signedAmount: Int {
        kind == .credit ? amount : -amount
    }
}

public struct VisualBadge: VisualEntity {
    public var id: UUID
    public var accountID: UUID
    public var label: String
    public var symbol: String
    public var colorHex: String
    public var sortOrder: Int
    public var sourceType: VisualSourceType
    public var createdAt: Date
    public var updatedAt: Date

    public var entityType: VisualEntityType { .badge }
    public var isDemo: Bool { sourceType == .demoObject }

    public init(
        id: UUID = UUID(),
        accountID: UUID,
        label: String,
        symbol: String = "star.fill",
        colorHex: String = "#B794FF",
        sortOrder: Int = 0,
        sourceType: VisualSourceType = .demoObject,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.accountID = accountID
        self.label = label
        self.symbol = symbol
        self.colorHex = colorHex
        self.sortOrder = sortOrder
        self.sourceType = sourceType
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func validated() throws -> VisualBadge {
        var copy = self
        copy.label = try InputValidation.required(label, field: "Badge label", maxLength: 28)
        copy.symbol = try InputValidation.required(symbol, field: "Badge symbol", maxLength: 40)
        guard HexColor.isValid(colorHex) else { throw ValidationError.invalidColor }
        return copy
    }
}

public struct VisualLevel: VisualEntity {
    public var id: UUID
    public var accountID: UUID
    public var level: Int
    public var title: String
    public var progress: Double
    public var sourceType: VisualSourceType
    public var createdAt: Date
    public var updatedAt: Date

    public var entityType: VisualEntityType { .level }
    public var isDemo: Bool { sourceType == .demoObject }

    public init(
        id: UUID = UUID(),
        accountID: UUID,
        level: Int = 1,
        title: String = "Explorer",
        progress: Double = 0,
        sourceType: VisualSourceType = .demoObject,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.accountID = accountID
        self.level = level
        self.title = title
        self.progress = progress
        self.sourceType = sourceType
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func validated() throws -> VisualLevel {
        guard level >= 1, level <= 999 else { throw ValidationError.outOfRange("Level", 1, 999) }
        guard progress >= 0, progress <= 1 else { throw ValidationError.outOfRange("Progress", 0, 1) }
        var copy = self
        copy.title = try InputValidation.required(title, field: "Level title", maxLength: 40)
        return copy
    }
}
