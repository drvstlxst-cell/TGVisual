import XCTest
import TGVisualCore
import TGVisualData
import TGVisualEngine

final class VisualOverrideAndHistoryTests: XCTestCase {
    func testOverrideSetAndRemove() async throws {
        let env = try TestDatabase()
        defer { env.tearDown() }
        let repository = VisualRepository(database: env.database, accountID: env.account.id)
        let history = VisualHistoryManager(repository: repository)
        let overrides = VisualOverrideManager(repository: repository, history: history)
        let entityID = StableIdentifier.telegramChat(42)

        let saved = try await overrides.set(
            entityType: .profile,
            entityID: entityID,
            field: "displayName",
            value: .string("Local Name")
        )
        XCTAssertEqual(saved.sourceType, .localOverride)
        let all = try await overrides.all(entityType: .profile, entityID: entityID)
        XCTAssertEqual(all.count, 1)
        let effective = try await overrides.effectiveValue(
            for: "displayName",
            entityType: .profile,
            entityID: entityID,
            realValue: "Real Name",
            convert: { value in
                if case .string(let string) = value { return string }
                return nil
            }
        )
        XCTAssertEqual(effective.value, "Local Name")
        XCTAssertEqual(effective.source, .localOverride)

        try await overrides.remove(saved)
        let remaining = try await overrides.all()
        XCTAssertTrue(remaining.isEmpty)
        let audit = try await repository.history()
        XCTAssertEqual(audit.count, 2)
    }

    func testGiftUndoRedo() async throws {
        let env = try TestDatabase()
        defer { env.tearDown() }
        let repository = VisualRepository(database: env.database, accountID: env.account.id)
        let demo = DemoRepository(database: env.database, accountID: env.account.id)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("TGVisualUndoTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let media = try MediaStorage(rootURL: root, assets: MediaAssetRepository(database: env.database))
        let manager = VisualDataManager(repository: repository, demoRepository: demo, mediaStorage: media)
        try await manager.bootstrap()

        let gift = VisualGift(accountID: env.account.id, title: "Undo me")
        _ = try await manager.saveGift(gift)
        var gifts = try await manager.gifts()
        XCTAssertEqual(gifts.count, 1)

        let didUndo = try await manager.history.undo()
        XCTAssertTrue(didUndo)
        gifts = try await manager.gifts()
        XCTAssertTrue(gifts.isEmpty)
        let canRedo = await manager.history.canRedo
        XCTAssertTrue(canRedo)

        let didRedo = try await manager.history.redo()
        XCTAssertTrue(didRedo)
        gifts = try await manager.gifts()
        XCTAssertEqual(gifts.first?.title, "Undo me")
    }

    func testDemoProviderMarksEveryObjectAsDemo() throws {
        let provider = DemoDataProvider()
        let accountID = UUID()
        let profile = provider.starterProfile(accountID: accountID)
        let chat = provider.starterChat(accountID: accountID)
        let messages = provider.starterMessages(chatID: chat.id)
        XCTAssertTrue(profile.isDemo)
        XCTAssertTrue(chat.isDemo)
        XCTAssertFalse(messages.isEmpty)
        XCTAssertTrue(messages.allSatisfy(\.isDemo))
        XCTAssertEqual(profile.sourceType, .demoObject)
        XCTAssertEqual(chat.sourceType, .demoObject)
    }

    func testValidationRejectsEmptyGiftAndBadTheme() throws {
        XCTAssertThrowsError(try VisualGift(accountID: UUID(), title: " ").validated())
        XCTAssertThrowsError(try VisualProfile(accountID: UUID(), displayName: "").validated())
        var theme = AppTheme.darkPurple
        theme.colors.accent = "not-a-color"
        XCTAssertThrowsError(try theme.validated())
    }
}
