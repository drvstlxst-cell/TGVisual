import Foundation
import TGVisualCore
import TGVisualData

/// High-level coordinator for visual edits. Each mutation is validated, persisted,
/// and (where meaningful) recorded for undo/redo.
public actor VisualDataManager {
    public let repository: VisualRepository
    public let demoRepository: DemoRepository
    public let history: VisualHistoryManager
    public let overrides: VisualOverrideManager
    private let mediaStorage: MediaStorage

    public init(
        repository: VisualRepository,
        demoRepository: DemoRepository,
        mediaStorage: MediaStorage
    ) {
        self.repository = repository
        self.demoRepository = demoRepository
        let history = VisualHistoryManager(repository: repository)
        self.history = history
        self.overrides = VisualOverrideManager(repository: repository, history: history)
        self.mediaStorage = mediaStorage
    }

    public var accountID: UUID {
        get async { await repository.accountID }
    }

    public func bootstrap() async throws {
        try await history.bootstrap()
    }

    public func refreshAfterExternalReset() async {
        await history.resetAfterExternalReset()
    }

    // MARK: - Profile

    public func saveProfile(_ profile: VisualProfile) async throws -> VisualProfile {
        let before = try await repository.profile().flatMap { try? JSONCoding.string($0) }
        let saved = try await repository.saveProfile(profile)
        let after = try JSONCoding.string(saved)
        try await history.record(
            operation: before == nil ? .create : .update,
            entityType: .profile,
            entityID: saved.id,
            beforeJSON: before,
            afterJSON: after,
            summary: "Profile display changed"
        )
        return saved
    }

    public func profile() async throws -> VisualProfile? {
        try await repository.profile()
    }

    // MARK: - Gifts

    public func gifts() async throws -> [VisualGift] {
        try await repository.gifts()
    }

    public func saveGift(_ gift: VisualGift) async throws -> VisualGift {
        let before = try await repository.gifts().first(where: { $0.id == gift.id }).flatMap { try? JSONCoding.string($0) }
        let saved = try await repository.saveGift(gift)
        let after = try JSONCoding.string(saved)
        try await history.record(
            operation: before == nil ? .create : .update,
            entityType: .gift,
            entityID: saved.id,
            beforeJSON: before,
            afterJSON: after,
            summary: "Gift “\(saved.title)” \(before == nil ? "created" : "updated")"
        )
        return saved
    }

    public func deleteGift(_ gift: VisualGift) async throws {
        guard let before = try? JSONCoding.string(gift) else { return }
        try await repository.deleteGift(id: gift.id)
        try await history.record(
            operation: .delete,
            entityType: .gift,
            entityID: gift.id,
            beforeJSON: before,
            afterJSON: nil,
            summary: "Gift “\(gift.title)” deleted"
        )
    }

    public func reorderGifts(_ gifts: [VisualGift]) async throws {
        try await repository.reorderGifts(gifts)
    }

    // MARK: - Balance & Stars

    public func ensureBalance() async throws -> VisualBalance {
        if let existing = try await repository.balance() { return existing }
        let accountID = await repository.accountID
        let balance = VisualBalance(accountID: accountID)
        return try await repository.saveBalance(balance)
    }

    public func balance() async throws -> VisualBalance {
        try await ensureBalance()
    }

    public func transactions() async throws -> [VisualTransaction] {
        try await repository.transactions()
    }

    public func applyTransaction(kind: TransactionKind, amount: Int, note: String) async throws -> VisualBalance {
        let balance = try await ensureBalance()
        let accountID = await repository.accountID
        let transaction = VisualTransaction(
            accountID: accountID,
            balanceID: balance.id,
            kind: kind,
            amount: amount,
            note: note
        )
        let (_, updated) = try await repository.applyTransaction(transaction)
        return updated
    }

    public func deleteTransaction(id: UUID) async throws {
        try await repository.deleteTransaction(id: id)
    }

    public func resetBalance() async throws {
        try await repository.resetBalance()
    }

    // MARK: - Badges & levels

    public func saveBadge(_ badge: VisualBadge) async throws -> VisualBadge {
        let before = try await repository.badges().first(where: { $0.id == badge.id }).flatMap { try? JSONCoding.string($0) }
        let saved = try await repository.saveBadge(badge)
        try await history.record(
            operation: before == nil ? .create : .update,
            entityType: .badge,
            entityID: saved.id,
            beforeJSON: before,
            afterJSON: try? JSONCoding.string(saved),
            summary: "Badge “\(saved.label)” saved"
        )
        return saved
    }

    public func deleteBadge(_ badge: VisualBadge) async throws {
        let before = try? JSONCoding.string(badge)
        try await repository.deleteBadge(id: badge.id)
        try await history.record(
            operation: .delete,
            entityType: .badge,
            entityID: badge.id,
            beforeJSON: before,
            afterJSON: nil,
            summary: "Badge “\(badge.label)” deleted"
        )
    }

    public func saveLevel(_ level: VisualLevel) async throws -> VisualLevel {
        let before = try await repository.level().flatMap { try? JSONCoding.string($0) }
        let saved = try await repository.saveLevel(level)
        try await history.record(
            operation: before == nil ? .create : .update,
            entityType: .level,
            entityID: saved.id,
            beforeJSON: before,
            afterJSON: try? JSONCoding.string(saved),
            summary: "Visual level saved"
        )
        return saved
    }

    public func level() async throws -> VisualLevel? {
        try await repository.level()
    }

    // MARK: - Demo

    public func demoProfiles() async throws -> [DemoProfile] {
        try await demoRepository.profiles()
    }

    public func demoChats() async throws -> [DemoChat] {
        try await demoRepository.chats()
    }

    public func demoMessages(chatID: UUID) async throws -> [DemoMessage] {
        try await demoRepository.messages(chatID: chatID)
    }

    public func saveDemoChat(_ chat: DemoChat) async throws -> DemoChat {
        try await demoRepository.saveChat(chat)
    }

    public func saveDemoMessage(_ message: DemoMessage) async throws -> DemoMessage {
        try await demoRepository.saveMessage(message)
    }

    public func saveDemoProfile(_ profile: DemoProfile) async throws -> DemoProfile {
        try await demoRepository.saveProfile(profile)
    }

    public func deleteDemoChat(id: UUID) async throws {
        try await demoRepository.deleteChat(id: id)
    }

    public func deleteDemoMessage(id: UUID) async throws {
        try await demoRepository.deleteMessage(id: id)
    }

    public func deleteDemoProfile(id: UUID) async throws {
        try await demoRepository.deleteProfile(id: id)
    }

    // MARK: - Media

    public func importMedia(at url: URL) async throws -> MediaAsset {
        let (asset, _) = try mediaStorage.importFile(at: url)
        return asset
    }

    public func mediaURL(for asset: MediaAsset) throws -> URL {
        try mediaStorage.url(for: asset)
    }

    public func deleteMedia(_ asset: MediaAsset) throws {
        try mediaStorage.delete(asset)
    }
}
