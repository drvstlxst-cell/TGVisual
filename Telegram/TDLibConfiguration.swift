import Foundation
import TGVisualConfig
import TGVisualCore
import TGVisualSecurity

public enum TDLibBuildInfo {
    public static var isLinked: Bool {
        #if TDLIB_AVAILABLE && canImport(CTDLib)
        return true
        #else
        return false
        #endif
    }

    public static var statusMessage: String {
        if isLinked {
            return "TDLib is linked."
        }
        return "TDLib is not linked in this build. Build it with Scripts/build_tdlib.sh, add Vendor/tdlib/libtdjson.xcframework to the TGVisual target, then set TDLIB_ENABLED = 1 in Config/TDLib.xcconfig."
    }
}

public struct TelegramAPICredentials: Sendable {
    public let apiID: Int
    public let apiHash: String

    public init(apiID: Int, apiHash: String) throws {
        guard apiID > 0 else {
            throw AppError.configuration("Telegram api_id must be a positive integer.")
        }
        guard apiHash.count >= 16, !apiHash.contains("YOUR_"), !apiHash.contains("$(") else {
            throw AppError.configuration("Telegram api_hash is missing or still a placeholder.")
        }
        self.apiID = apiID
        self.apiHash = apiHash
    }

    public init(config: AppConfig, keychain: KeychainManager) throws {
        let idOverride = try keychain.string(for: KeychainKey.telegramAPIIDOverride)
        let hashOverride = try keychain.string(for: KeychainKey.telegramAPIHashOverride)
        let overrideID = idOverride?.nilIfBlank.flatMap(Int.init)
        guard let apiID = overrideID ?? config.telegramAPIID, apiID > 0 else {
            throw AppError.configuration("Telegram api_id is not configured.")
        }
        let hash = hashOverride?.nilIfBlank ?? config.telegramAPIHash
        guard let hash, !hash.isEmpty else {
            throw AppError.configuration("Telegram api_hash is not configured.")
        }
        try self.init(apiID: apiID, apiHash: hash)
    }

    public var redactedDescription: String {
        "api_id=\(apiID), api_hash=<redacted>"
    }
}

public struct TDLibConfiguration: Sendable {
    public let credentials: TelegramAPICredentials
    public let databaseDirectory: URL
    public let filesDirectory: URL
    public let databaseEncryptionKey: String
    public let systemLanguageCode: String
    public let deviceModel: String
    public let systemVersion: String
    public let applicationVersion: String
    public let useTestDC: Bool

    public init(
        credentials: TelegramAPICredentials,
        databaseDirectory: URL,
        filesDirectory: URL,
        databaseEncryptionKey: String,
        systemLanguageCode: String = Locale.current.language.languageCode?.identifier ?? "en",
        deviceModel: String = "iPhone",
        systemVersion: String = ProcessInfo.processInfo.operatingSystemVersionString,
        applicationVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0",
        useTestDC: Bool = false
    ) {
        self.credentials = credentials
        self.databaseDirectory = databaseDirectory
        self.filesDirectory = filesDirectory
        self.databaseEncryptionKey = databaseEncryptionKey
        self.systemLanguageCode = systemLanguageCode
        self.deviceModel = deviceModel
        self.systemVersion = systemVersion
        self.applicationVersion = applicationVersion
        self.useTestDC = useTestDC
    }
}

public struct TDLibEnvironment {
    public static func makeConfiguration(config: AppConfig, keychain: KeychainManager) throws -> TDLibConfiguration {
        let credentials = try TelegramAPICredentials(config: config, keychain: keychain)
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let tdlibRoot = base.appendingPathComponent("TGVisual/TDLib", isDirectory: true)
        let database = tdlibRoot.appendingPathComponent("database", isDirectory: true)
        let files = tdlibRoot.appendingPathComponent("files", isDirectory: true)
        try FileManager.default.createDirectory(at: database, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        #if os(iOS)
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: tdlibRoot.path
        )
        #endif

        let key: String
        if let stored = try keychain.string(for: KeychainKey.telegramDatabaseEncryptionKey), !stored.isEmpty {
            key = stored
        } else {
            let generated = try EncryptionManager().randomKey()
            let encoded = generated.withUnsafeBytes { Data($0).base64EncodedString() }
            try keychain.setString(encoded, for: KeychainKey.telegramDatabaseEncryptionKey)
            key = encoded
        }

        return TDLibConfiguration(
            credentials: credentials,
            databaseDirectory: database,
            filesDirectory: files,
            databaseEncryptionKey: key
        )
    }
}
