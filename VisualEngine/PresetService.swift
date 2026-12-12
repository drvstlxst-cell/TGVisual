import Foundation
import TGVisualCore
import TGVisualData

public struct VisualPresetPayload: Codable, Sendable {
    public var profile: VisualProfile?
    public var gifts: [VisualGift]
    public var balance: VisualBalance?
    public var badges: [VisualBadge]
    public var level: VisualLevel?

    public init(
        profile: VisualProfile? = nil,
        gifts: [VisualGift] = [],
        balance: VisualBalance? = nil,
        badges: [VisualBadge] = [],
        level: VisualLevel? = nil
    ) {
        self.profile = profile
        self.gifts = gifts
        self.balance = balance
        self.badges = badges
        self.level = level
    }
}

public actor PresetService {
    private let visual: VisualRepository
    private let presets: PresetRepository
    private let dataManager: VisualDataManager

    public init(visual: VisualRepository, presets: PresetRepository, dataManager: VisualDataManager) {
        self.visual = visual
        self.presets = presets
        self.dataManager = dataManager
    }

    public func list() async throws -> [Preset] {
        try presets.all()
    }

    @discardableResult
    public func create(name: String, kind: PresetKind) async throws -> Preset {
        let name = try InputValidation.required(name, field: "Preset name", maxLength: 48)
        let profile = try await visual.profile()
        let gifts = try await visual.gifts()
        let balance = try await visual.balance()
        let badges = try await visual.badges()
        let level = try await visual.level()
        let payload = VisualPresetPayload(
            profile: profile,
            gifts: gifts,
            balance: balance,
            badges: badges,
            level: level
        )
        let data = try JSONCoding.encode(payload)
        guard let json = String(data: data, encoding: .utf8) else {
            throw AppError.database("Preset could not be encoded.")
        }
        return try presets.save(Preset(name: name, kind: kind, payloadJSON: json))
    }

    public func apply(_ preset: Preset) async throws {
        guard let data = preset.payloadJSON.data(using: .utf8) else {
            throw AppError.backup("Preset payload is not UTF-8.")
        }
        let payload = try JSONCoding.decode(VisualPresetPayload.self, from: data)
        let accountID = await visual.accountID

        if var profile = payload.profile {
            profile.accountID = accountID
            _ = try await dataManager.saveProfile(profile)
        }
        if var balance = payload.balance {
            balance.accountID = accountID
            _ = try await visual.saveBalance(balance)
        }
        let existingGifts = try await visual.gifts()
        for gift in existingGifts {
            try await visual.deleteGift(id: gift.id)
        }
        for var gift in payload.gifts {
            gift.accountID = accountID
            _ = try await dataManager.saveGift(gift)
        }
        for var badge in payload.badges {
            badge.accountID = accountID
            _ = try await dataManager.saveBadge(badge)
        }
        if var level = payload.level {
            level.accountID = accountID
            _ = try await dataManager.saveLevel(level)
        }
    }

    public func delete(id: UUID) throws {
        try presets.delete(id: id)
    }
}
