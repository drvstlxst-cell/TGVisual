import Foundation

/// Central product configuration.
///
/// Branding and build-time values are read from `Info.plist` first, then fall back to
/// the defaults below. No Telegram API credential is compiled into source code.
public struct AppConfig: Sendable {
    public static let current = AppConfig(bundle: .main)

    public let productName: String
    public let displayName: String
    public let executableName: String
    public let bundleIdentifier: String
    public let minimumOSVersion: String
    public let databaseFilename: String
    public let mediaDirectoryName: String
    public let backupFileExtension: String
    public let settingsFileExtension: String
    public let maxImportedMediaBytes: Int
    public let maxBackupBytes: Int
    public let defaultArchiveRetentionDays: Int
    public let defaultArchiveLimitBytes: Int
    public let telegramAPIID: Int?
    public let telegramAPIHash: String?
    public let featureFlags: FeatureFlags
    public let buildInfo: BuildInfo

    public init(bundle: Bundle = .main) {
        let info = bundle.infoDictionary ?? [:]
        let fallbackName = "TG VISUAL"

        func string(_ key: String, _ fallback: String) -> String {
            guard let value = info[key] as? String, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return fallback
            }
            return value
        }

        self.productName = string("TGVisualProductName", fallbackName)
        self.displayName = string("CFBundleDisplayName", fallbackName)
        self.executableName = string("CFBundleExecutable", "TGVisual")
        self.bundleIdentifier = string("CFBundleIdentifier", "com.tgvisual.app")
        self.minimumOSVersion = string("MinimumOSVersion", "16.0")
        self.databaseFilename = string("TGVisualDatabaseFilename", "tgvisual.sqlite")
        self.mediaDirectoryName = string("TGVisualMediaDirectory", "Media")
        self.backupFileExtension = string("TGVisualBackupExtension", "tgvbackup")
        self.settingsFileExtension = string("TGVisualSettingsExtension", "tgvsettings")
        self.maxImportedMediaBytes = Self.int(info["TGVisualMaxMediaBytes"], fallback: 25 * 1_024 * 1_024)
        self.maxBackupBytes = Self.int(info["TGVisualMaxBackupBytes"], fallback: 200 * 1_024 * 1_024)
        self.defaultArchiveRetentionDays = Self.int(info["TGVisualArchiveRetentionDays"], fallback: 365)
        self.defaultArchiveLimitBytes = Self.int(info["TGVisualArchiveLimitBytes"], fallback: 512 * 1_024 * 1_024)

        let rawID = (info["TGVisualAPIID"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.telegramAPIID = Int(rawID)
        let rawHash = (info["TGVisualAPIHash"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.telegramAPIHash = rawHash.isEmpty ? nil : rawHash

        self.featureFlags = FeatureFlags.from(info: info)
        self.buildInfo = BuildInfo(bundle: bundle)
    }

    /// Test and preview initializer with explicit, non-secret values.
    public init(
        productName: String,
        displayName: String,
        bundleIdentifier: String,
        databaseFilename: String = "tgvisual.sqlite",
        mediaDirectoryName: String = "Media",
        telegramAPIID: Int? = nil,
        telegramAPIHash: String? = nil,
        featureFlags: FeatureFlags = .standard,
        buildInfo: BuildInfo = .development
    ) {
        self.productName = productName
        self.displayName = displayName
        self.executableName = "TGVisual"
        self.bundleIdentifier = bundleIdentifier
        self.minimumOSVersion = "16.0"
        self.databaseFilename = databaseFilename
        self.mediaDirectoryName = mediaDirectoryName
        self.backupFileExtension = "tgvbackup"
        self.settingsFileExtension = "tgvsettings"
        self.maxImportedMediaBytes = 25 * 1_024 * 1_024
        self.maxBackupBytes = 200 * 1_024 * 1_024
        self.defaultArchiveRetentionDays = 365
        self.defaultArchiveLimitBytes = 512 * 1_024 * 1_024
        self.telegramAPIID = telegramAPIID
        self.telegramAPIHash = telegramAPIHash
        self.featureFlags = featureFlags
        self.buildInfo = buildInfo
    }

    public var isTelegramConfigured: Bool {
        guard let id = telegramAPIID, id > 0, let hash = telegramAPIHash else { return false }
        return hash.count >= 16 && !hash.contains("$(") && !hash.contains("YOUR_")
    }

    /// Issues are surfaced in Settings → Diagnostics. They never prevent the local
    /// visual studio from running, but they do prevent a real Telegram login.
    public func configurationIssues() -> [ConfigurationIssue] {
        var issues: [ConfigurationIssue] = []
        if !isTelegramConfigured {
            issues.append(.init(
                code: "telegram.credentials.missing",
                message: "TGVisualAPIID / TGVisualAPIHash are not configured. Add them through Config/Local.xcconfig; never commit them."
            ))
        }
        if bundleIdentifier.contains(" ") || bundleIdentifier.isEmpty {
            issues.append(.init(code: "bundle.invalid", message: "The bundle identifier is invalid."))
        }
        if maxImportedMediaBytes <= 0 || maxImportedMediaBytes > 200 * 1_024 * 1_024 {
            issues.append(.init(code: "media.limit", message: "The imported-media limit must be between 1 byte and 200 MiB."))
        }
        return issues
    }

    private static func int(_ value: Any?, fallback: Int) -> Int {
        if let number = value as? NSNumber { return number.intValue }
        if let text = value as? String, let number = Int(text) { return number }
        return fallback
    }
}

public struct ConfigurationIssue: Identifiable, Hashable, Sendable {
    public let code: String
    public let message: String
    public var id: String { code }

    public init(code: String, message: String) {
        self.code = code
        self.message = message
    }
}
