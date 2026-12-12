import XCTest
import TGVisualConfig
import TGVisualCore
import TGVisualData
import TGVisualEngine

final class BackupRestoreIntegrationTests: XCTestCase {
    func testEncryptedBackupRestoresVisualAndDemoData() async throws {
        let database = try SQLiteDatabase(path: ":memory:")
        defer { database.close() }
        try DatabaseMigrator(database: database).migrate()
        let accounts = AccountRepository(database: database)
        let account = try accounts.ensureLocalAccount()
        let visual = VisualRepository(database: database, accountID: account.id)
        let demo = DemoRepository(database: database, accountID: account.id)
        let archive = ArchiveRepository(database: database)
        let mediaAssets = MediaAssetRepository(database: database)
        let settings = SettingsRepository(database: database)
        let presets = PresetRepository(database: database)
        let themes = ThemeRepository(database: database)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("TGVisualBackupTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let media = try MediaStorage(rootURL: root, assets: mediaAssets)
        let config = AppConfig(
            productName: "TG VISUAL",
            displayName: "TG VISUAL",
            bundleIdentifier: "com.tgvisual.tests"
        )
        let service = BackupService(
            visual: visual,
            demo: demo,
            archive: archive,
            media: media,
            mediaAssets: mediaAssets,
            themes: themes,
            presets: presets,
            settings: settings,
            config: config
        )

        _ = try await visual.saveProfile(VisualProfile(accountID: account.id, displayName: "Backup Alice"))
        _ = try await visual.saveGift(VisualGift(accountID: account.id, title: "Backup Gift"))
        let balance = try await visual.saveBalance(VisualBalance(accountID: account.id, amount: 0))
        _ = try await visual.applyTransaction(VisualTransaction(
            accountID: account.id,
            balanceID: balance.id,
            kind: .credit,
            amount: 50
        ))
        let chat = try await demo.saveChat(DemoChat(accountID: account.id, title: "Backup Demo"))
        _ = try await demo.saveMessage(DemoMessage(chatID: chat.id, text: "demo message"))

        let data = try await service.createBackup(password: "integration passphrase", includeArchive: false)
        XCTAssertGreaterThan(data.count, 100)

        try await visual.resetVisualData()
        try await demo.reset()
        let emptyProfile = try await visual.profile()
        XCTAssertNil(emptyProfile)

        let report = try await service.restoreBackup(data, password: "integration passphrase")
        XCTAssertEqual(report.restoredGifts, 1)
        XCTAssertEqual(report.restoredDemoChats, 1)
        let restoredProfile = try await visual.profile()
        let restoredGifts = try await visual.gifts()
        let restoredBalance = try await visual.balance()
        let restoredChats = try await demo.chats()
        XCTAssertEqual(restoredProfile?.displayName, "Backup Alice")
        XCTAssertEqual(restoredGifts.first?.title, "Backup Gift")
        XCTAssertEqual(restoredBalance?.amount, 50)
        XCTAssertEqual(restoredChats.first?.title, "Backup Demo")
    }

    func testWrongPassphraseDoesNotModifyData() async throws {
        let database = try SQLiteDatabase(path: ":memory:")
        defer { database.close() }
        try DatabaseMigrator(database: database).migrate()
        let accounts = AccountRepository(database: database)
        let account = try accounts.ensureLocalAccount()
        let visual = VisualRepository(database: database, accountID: account.id)
        let demo = DemoRepository(database: database, accountID: account.id)
        let archive = ArchiveRepository(database: database)
        let mediaAssets = MediaAssetRepository(database: database)
        let settings = SettingsRepository(database: database)
        let presets = PresetRepository(database: database)
        let themes = ThemeRepository(database: database)
        let media = try MediaStorage(
            rootURL: FileManager.default.temporaryDirectory.appendingPathComponent("TGVisualWrongPass-\(UUID().uuidString)"),
            assets: mediaAssets
        )
        let config = AppConfig(productName: "TG VISUAL", displayName: "TG VISUAL", bundleIdentifier: "com.tgvisual.tests")
        let service = BackupService(
            visual: visual, demo: demo, archive: archive, media: media,
            mediaAssets: mediaAssets, themes: themes, presets: presets,
            settings: settings, config: config
        )
        _ = try await visual.saveProfile(VisualProfile(accountID: account.id, displayName: "Keep Me"))
        let data = try await service.createBackup(password: "right", includeArchive: false)

        do {
            _ = try await service.restoreBackup(data, password: "wrong")
            XCTFail("Wrong password must fail")
        } catch {
            let profile = try await visual.profile()
            XCTAssertEqual(profile?.displayName, "Keep Me")
        }
    }
}
