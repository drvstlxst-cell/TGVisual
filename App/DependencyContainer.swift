import Combine
import Foundation
import TGVisualConfig
import TGVisualCore
import TGVisualData
import TGVisualEngine
import TGVisualSecurity
import TGVisualTelegram

@MainActor
public final class DependencyContainer: ObservableObject {
    public let config: AppConfig
    public let database: SQLiteDatabase
    public let keychain: KeychainManager
    public let privacyManager: PrivacyManager

    public let accountRepository: AccountRepository
    public let settings: SettingsRepository
    public let mediaAssets: MediaAssetRepository
    public let archiveRepository: ArchiveRepository
    public let presets: PresetRepository
    public let themes: ThemeRepository
    public let mediaStorage: MediaStorage

    public let visualRepository: VisualRepository
    public let demoRepository: DemoRepository
    public let visualDataManager: VisualDataManager
    public let resetManager: VisualResetManager
    public let presetService: PresetService
    public let demoDataProvider: DemoDataProvider
    public let backupService: BackupService

    public let themeManager: ThemeManager
    public let telegramManager: TDLibManager
    public let sessionManager: TelegramSessionManager
    public let chatRepository: TelegramChatRepository
    public let messageRepository: TelegramMessageRepository
    public let userRepository: TelegramUserRepository
    public let mediaManager: TelegramMediaManager
    public let archiveService: TelegramMessageArchiveService

    public private(set) var activeAccount: Account

    public var hasTelegramCredentials: Bool {
        (try? TelegramAPICredentials(config: config, keychain: keychain)) != nil
    }

    public init(config: AppConfig = .current) throws {
        self.config = config
        let path = try DatabaseLocation.applicationSupport(filename: config.databaseFilename)
        let database = try SQLiteDatabase(path: path.path)
        try DatabaseMigrator(database: database).migrate()
        self.database = database
        #if os(iOS)
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: path.path
        )
        #endif

        let keychain = KeychainManager()
        self.keychain = keychain
        self.privacyManager = PrivacyManager()

        let accounts = AccountRepository(database: database)
        let settings = SettingsRepository(database: database)
        let mediaAssets = MediaAssetRepository(database: database)
        let archive = ArchiveRepository(database: database)
        let presets = PresetRepository(database: database)
        let themes = ThemeRepository(database: database)
        self.accountRepository = accounts
        self.settings = settings
        self.mediaAssets = mediaAssets
        self.archiveRepository = archive
        self.presets = presets
        self.themes = themes

        let account = try accounts.ensureLocalAccount()
        self.activeAccount = account

        let mediaRoot = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        .appendingPathComponent("TGVisual", isDirectory: true)
        .appendingPathComponent(config.mediaDirectoryName, isDirectory: true)
        let mediaStorage = try MediaStorage(
            rootURL: mediaRoot,
            assets: mediaAssets,
            maximumBytes: config.maxImportedMediaBytes
        )
        self.mediaStorage = mediaStorage

        let visual = VisualRepository(database: database, accountID: account.id)
        let demo = DemoRepository(database: database, accountID: account.id)
        self.visualRepository = visual
        self.demoRepository = demo
        let dataManager = VisualDataManager(
            repository: visual,
            demoRepository: demo,
            mediaStorage: mediaStorage
        )
        self.visualDataManager = dataManager
        self.demoDataProvider = DemoDataProvider()
        self.presetService = PresetService(visual: visual, presets: presets, dataManager: dataManager)
        self.resetManager = VisualResetManager(
            visualRepository: visual,
            demoRepository: demo,
            archiveRepository: archive,
            mediaStorage: mediaStorage,
            mediaAssets: mediaAssets,
            themes: themes,
            presets: presets,
            settings: settings
        )
        self.backupService = BackupService(
            visual: visual,
            demo: demo,
            archive: archive,
            media: mediaStorage,
            mediaAssets: mediaAssets,
            themes: themes,
            presets: presets,
            settings: settings,
            config: config
        )

        let themeManager = ThemeManager(store: themes)
        self.themeManager = themeManager

        let telegram = TDLibManager()
        self.telegramManager = telegram
        self.sessionManager = TelegramSessionManager(manager: telegram)
        self.chatRepository = TelegramChatRepository(rpc: telegram)
        self.messageRepository = TelegramMessageRepository(rpc: telegram)
        self.userRepository = TelegramUserRepository(rpc: telegram)
        let telegramMedia = TelegramMediaManager(rpc: telegram)
        self.mediaManager = telegramMedia
        self.archiveService = TelegramMessageArchiveService(
            archive: archive,
            media: mediaStorage,
            mediaManager: telegramMedia
        )
    }

    public func activate(_ account: Account) async throws {
        var account = account
        account.updatedAt = Date()
        // Clear the previous active flag first: the schema enforces at most one active
        // account with a partial unique index.
        account.isActive = false
        try accountRepository.upsert(account)
        try accountRepository.setActive(account.id)
        account.isActive = true
        activeAccount = account
        await visualRepository.switchAccount(account.id)
        await demoRepository.switchAccount(account.id)
    }

    @discardableResult
    public func upsertTelegramAccount(from user: TelegramUser) async throws -> Account {
        let existing = try accountRepository.allAccounts().first { $0.tdlibUserID == user.id }
        let account: Account
        if var existing {
            existing.displayName = user.displayName
            existing.username = user.username
            existing.phoneMasked = user.phoneNumber.map(TelegramAuthorization.redactedPhone)
            existing.updatedAt = Date()
            account = existing
        } else {
            account = Account(
                tdlibUserID: user.id,
                displayName: user.displayName,
                phoneMasked: user.phoneNumber.map(TelegramAuthorization.redactedPhone),
                username: user.username,
                isActive: true
            )
        }
        try await activate(account)
        return account
    }

    public func shutdown() async {
        await sessionManager.shutdown()
        database.close()
    }
}
