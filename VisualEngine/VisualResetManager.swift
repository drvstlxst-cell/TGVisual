import Foundation
import TGVisualCore
import TGVisualData

public actor VisualResetManager {
    private let visualRepository: VisualRepository
    private let demoRepository: DemoRepository
    private let archiveRepository: ArchiveRepository
    private let mediaStorage: MediaStorage
    private let mediaAssets: MediaAssetRepository
    private let themes: ThemeRepository
    private let presets: PresetRepository
    private let settings: SettingsRepository

    public init(
        visualRepository: VisualRepository,
        demoRepository: DemoRepository,
        archiveRepository: ArchiveRepository,
        mediaStorage: MediaStorage,
        mediaAssets: MediaAssetRepository,
        themes: ThemeRepository,
        presets: PresetRepository,
        settings: SettingsRepository
    ) {
        self.visualRepository = visualRepository
        self.demoRepository = demoRepository
        self.archiveRepository = archiveRepository
        self.mediaStorage = mediaStorage
        self.mediaAssets = mediaAssets
        self.themes = themes
        self.presets = presets
        self.settings = settings
    }

    public func resetVisualData() async throws {
        try await visualRepository.resetVisualData()
    }

    public func resetDemoData() async throws {
        try await demoRepository.reset()
    }

    public func resetArchive() async throws {
        let accountID = await visualRepository.accountID
        try archiveRepository.deleteAll(accountID: accountID)
        try settings.set(archiveSettings: ArchiveSettings())
    }

    /// Clears every locally-created visual object, demo object, archived message,
    /// imported media file, custom theme, preset, and archive preference. It does not
    /// log the user out of Telegram and does not modify the Telegram account.
    public func resetAllLocalData() async throws {
        let accountID = await visualRepository.accountID
        try await visualRepository.resetVisualData()
        try await demoRepository.reset()
        try archiveRepository.deleteAll(accountID: accountID)
        try await themes.deleteAllCustomThemes()
        try presets.deleteAll()
        try mediaAssets.deleteAll()
        try mediaStorage.deleteAll()
        try settings.setArchiveSettings(ArchiveSettings())
        try settings.remove(AppSettingKey.selectedThemeID)
    }
}
