import Foundation
import TGVisualConfig
import TGVisualCore
import TGVisualData
import TGVisualSecurity

public actor BackupService {
    public static let maximumImportBytes = 512 * 1_024 * 1_024
    public static let maximumSnapshotBytes = 64 * 1_024 * 1_024

    private let visual: VisualRepository
    private let demo: DemoRepository
    private let archive: ArchiveRepository
    private let media: MediaStorage
    private let mediaAssets: MediaAssetRepository
    private let themes: ThemeRepository
    private let presets: PresetRepository
    private let settings: SettingsRepository
    private let config: AppConfig

    public init(
        visual: VisualRepository,
        demo: DemoRepository,
        archive: ArchiveRepository,
        media: MediaStorage,
        mediaAssets: MediaAssetRepository,
        themes: ThemeRepository,
        presets: PresetRepository,
        settings: SettingsRepository,
        config: AppConfig
    ) {
        self.visual = visual
        self.demo = demo
        self.archive = archive
        self.media = media
        self.mediaAssets = mediaAssets
        self.themes = themes
        self.presets = presets
        self.settings = settings
        self.config = config
    }

    // MARK: - Full backup

    public func createBackup(password: String?, includeArchive: Bool) async throws -> Data {
        let accountID = await visual.accountID
        let snapshot = try await snapshot(accountID: accountID, includeArchive: includeArchive)
        let snapshotData = try JSONCoding.encode(snapshot, prettyPrinted: false)
        guard snapshotData.count <= Self.maximumSnapshotBytes else {
            throw AppError.backup("The visual data is too large for a single backup.")
        }

        var entries: [BackupArchiveEntry] = []
        var fileRecords: [BackupFileRecord] = [
            BackupFileRecord(
                path: "data.json",
                byteSize: snapshotData.count,
                sha256: BackupArchiveCodec.sha256(snapshotData)
            )
        ]
        entries.append(BackupArchiveEntry(path: "data.json", data: snapshotData))

        var totalBytes = snapshotData.count
        for asset in try mediaAssets.allAssets() {
            let url = try media.url(for: asset)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            let data = try Data(contentsOf: url)
            guard data.count == asset.byteSize else {
                throw AppError.backup("A local media file does not match its database record.")
            }
            let path = "media/\(asset.relativePath)"
            guard InputValidation.safeRelativePath(path) else {
                throw AppError.backup("A media path is unsafe.")
            }
            totalBytes += data.count
            guard totalBytes <= Self.maximumImportBytes else {
                throw AppError.backup("The backup would exceed the supported size limit.")
            }
            entries.append(BackupArchiveEntry(path: path, data: data))
            fileRecords.append(BackupFileRecord(
                path: path,
                byteSize: data.count,
                sha256: BackupArchiveCodec.sha256(data)
            ))
        }

        let manifest = BackupManifest(
            schemaVersion: snapshot.schemaVersion,
            appVersion: config.buildInfo.displayVersion,
            includesArchive: includeArchive,
            encrypted: !(password?.isEmpty ?? true),
            files: fileRecords
        )
        let manifestData = try JSONCoding.encode(manifest, prettyPrinted: true)
        entries.insert(BackupArchiveEntry(path: BackupManifest.manifestPath, data: manifestData), at: 0)
        return try BackupArchiveCodec.encode(entries: entries, password: password)
    }

    public func restoreBackup(_ data: Data, password: String?) async throws -> RestoreReport {
        guard data.count <= Self.maximumImportBytes else {
            throw AppError.backup("The backup is larger than the supported limit.")
        }
        let entries = try BackupArchiveCodec.decode(data, password: password)
        guard let manifestEntry = entries.first(where: { $0.path == BackupManifest.manifestPath }) else {
            throw AppError.backup("manifest.json is missing.")
        }
        let manifest = try JSONCoding.decode(BackupManifest.self, from: manifestEntry.data)
        guard manifest.formatVersion == BackupManifest.currentFormatVersion else {
            throw AppError.backup("The backup format version is not supported.")
        }
        guard manifest.schemaVersion <= DatabaseSchema.currentVersion else {
            throw AppError.backup("The backup was created by a newer database schema.")
        }
        let contentEntries = entries.filter { $0.path != BackupManifest.manifestPath }
        try verify(manifest: manifest, entries: contentEntries)

        guard let dataEntry = contentEntries.first(where: { $0.path == "data.json" }) else {
            throw AppError.backup("data.json is missing.")
        }
        let snapshot = try JSONCoding.decode(BackupSnapshot.self, from: dataEntry.data)
        guard snapshot.schemaVersion <= DatabaseSchema.currentVersion else {
            throw AppError.backup("The visual data schema is newer than this app.")
        }
        return try await restore(snapshot: snapshot, mediaEntries: contentEntries.filter { $0.path.hasPrefix("media/") })
    }

    // MARK: - Settings-only export

    public func exportSettings() async throws -> Data {
        let storedThemes = try await themes.allStoredThemes()
        let presetList = try presets.all()
        let settingList = try settings.all()
        let export = SettingsExport(
            appVersion: config.buildInfo.displayVersion,
            themes: storedThemes,
            presets: presetList,
            settings: settingList,
            selectedThemeID: try settings.selectedThemeID()
        )
        let data = try JSONCoding.encode(export, prettyPrinted: true)
        guard data.count <= Self.maximumSnapshotBytes else {
            throw AppError.backup("The settings export is too large.")
        }
        return data
    }

    public func importSettings(_ data: Data) async throws {
        guard data.count <= Self.maximumSnapshotBytes else {
            throw AppError.backup("The settings file is too large.")
        }
        let export = try JSONCoding.decode(SettingsExport.self, from: data)
        guard export.schemaVersion <= 1 else {
            throw AppError.backup("The settings schema is not supported.")
        }
        try await themes.importThemes(export.themes, overwrite: true)
        for preset in export.presets {
            _ = try presets.save(preset)
        }
        for setting in export.settings where setting.key != AppSettingKey.activeAccountID {
            try settings.set(setting.value, for: setting.key)
        }
        if let selected = export.selectedThemeID,
           AppTheme.builtIns.contains(where: { $0.id == selected }) || export.themes.contains(where: { $0.id == selected }) {
            try settings.setSelectedThemeID(selected)
        }
    }

    // MARK: - Snapshot

    private func snapshot(accountID: UUID, includeArchive: Bool) async throws -> BackupSnapshot {
        let profile = try await visual.profile()
        let gifts = try await visual.gifts()
        let balance = try await visual.balance()
        let transactions = try await visual.transactions(limit: 2_000)
        let badges = try await visual.badges()
        let level = try await visual.level()
        let overrides = try await visual.overrides()
        let history = try await visual.history(limit: 2_000)
        let storedThemes = try await themes.allStoredThemes()
        let chats = try await demo.chats()
        var demoMessages: [DemoMessage] = []
        for chat in chats {
            demoMessages.append(contentsOf: try await demo.messages(chatID: chat.id))
        }
        var archived: [ArchivedMessage] = []
        if includeArchive {
            archived = try archive.messages(accountID: accountID, limit: 5_000)
        }
        let demoProfiles = try await demo.profiles()
        let presetList = try presets.all()
        let assets = try mediaAssets.allAssets()
        return BackupSnapshot(
            appVersion: config.buildInfo.displayVersion,
            includesArchive: includeArchive,
            profiles: profile.map { [$0] } ?? [],
            gifts: gifts,
            balances: balance.map { [$0] } ?? [],
            transactions: transactions,
            badges: badges,
            levels: level.map { [$0] } ?? [],
            overrides: overrides,
            history: history,
            themes: storedThemes,
            presets: presetList,
            demoProfiles: demoProfiles,
            demoChats: chats,
            demoMessages: demoMessages,
            archivedMessages: archived,
            mediaAssets: assets
        )
    }

    // MARK: - Restore internals

    private func verify(manifest: BackupManifest, entries: [BackupArchiveEntry]) throws {
        let entryPaths = Set(entries.map(\.path))
        let expectedPaths = Set(manifest.files.map(\.path))
        guard entryPaths == expectedPaths else {
            throw AppError.backup("The backup file list does not match manifest.json.")
        }
        guard expectedPaths.contains("data.json") else {
            throw AppError.backup("manifest.json does not describe data.json.")
        }
        for record in manifest.files {
            guard let entry = entries.first(where: { $0.path == record.path }) else {
                throw AppError.backup("The backup is missing \(record.path).")
            }
            guard entry.data.count == record.byteSize else {
                throw AppError.backup("The size of \(record.path) does not match its manifest.")
            }
            guard BackupArchiveCodec.sha256(entry.data) == record.sha256 else {
                throw AppError.backup("The checksum of \(record.path) does not match its manifest.")
            }
            if record.path.hasPrefix("media/") {
                let relative = String(record.path.dropFirst("media/".count))
                guard InputValidation.safeRelativePath(relative) else {
                    throw AppError.backup("A media path is unsafe.")
                }
            } else if record.path != "data.json" {
                throw AppError.backup("The backup contains an unexpected path: \(record.path).")
            }
        }
    }

    private func restore(snapshot: BackupSnapshot, mediaEntries: [BackupArchiveEntry]) async throws -> RestoreReport {
        let accountID = await visual.accountID
        try await visual.resetVisualData()
        try await demo.reset()
        if snapshot.includesArchive {
            try archive.deleteAll(accountID: accountID)
        }

        var restoredMedia = 0
        for entry in mediaEntries {
            let relative = String(entry.path.dropFirst("media/".count))
            guard let asset = snapshot.mediaAssets.first(where: { $0.relativePath == relative }) else {
                throw AppError.backup("The backup contains media without metadata: \(relative).")
            }
            try media.installBackupFile(data: entry.data, asset: asset)
            restoredMedia += 1
        }

        if var profile = snapshot.profiles.first {
            profile.accountID = accountID
            _ = try await visual.saveProfile(profile)
        }
        if var balance = snapshot.balances.first {
            balance.accountID = accountID
            _ = try await visual.saveBalance(balance)
        }
        for var gift in snapshot.gifts {
            gift.accountID = accountID
            _ = try await visual.saveGift(gift)
        }
        for var badge in snapshot.badges {
            badge.accountID = accountID
            _ = try await visual.saveBadge(badge)
        }
        if var level = snapshot.levels.first {
            level.accountID = accountID
            _ = try await visual.saveLevel(level)
        }
        for var override in snapshot.overrides {
            override.accountID = accountID
            _ = try await visual.setOverride(override)
        }
        try await visual.restoreTransactions(snapshot.transactions)
        try await visual.restoreHistory(snapshot.history)

        try await themes.deleteAllCustomThemes()
        try presets.deleteAll()
        try await themes.importThemes(snapshot.themes, overwrite: true)
        for preset in snapshot.presets {
            _ = try presets.save(preset)
        }

        for var profile in snapshot.demoProfiles {
            profile.accountID = accountID
            _ = try await demo.saveProfile(profile)
        }
        for var chat in snapshot.demoChats {
            chat.accountID = accountID
            _ = try await demo.saveChat(chat)
        }
        for var message in snapshot.demoMessages {
            // Demo messages are linked by chatId; orphaned messages are skipped rather
            // than silently attached to an unrelated chat.
            guard snapshot.demoChats.contains(where: { $0.id == message.chatID }) else { continue }
            message.updatedAt = Date()
            _ = try await demo.saveMessage(message)
        }
        if snapshot.includesArchive {
            for var message in snapshot.archivedMessages {
                message.accountID = accountID
                _ = try archive.save(message)
            }
        }
        return RestoreReport(
            restoredMedia: restoredMedia,
            restoredGifts: snapshot.gifts.count,
            restoredDemoChats: snapshot.demoChats.count,
            restoredArchiveMessages: snapshot.includesArchive ? snapshot.archivedMessages.count : 0
        )
    }
}

public struct RestoreReport: Sendable, Equatable {
    public let restoredMedia: Int
    public let restoredGifts: Int
    public let restoredDemoChats: Int
    public let restoredArchiveMessages: Int

    public init(restoredMedia: Int, restoredGifts: Int, restoredDemoChats: Int, restoredArchiveMessages: Int) {
        self.restoredMedia = restoredMedia
        self.restoredGifts = restoredGifts
        self.restoredDemoChats = restoredDemoChats
        self.restoredArchiveMessages = restoredArchiveMessages
    }
}
