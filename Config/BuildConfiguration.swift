import Foundation

public enum BuildChannel: String, Codable, Sendable {
    case debug
    case testFlight
    case appStore
    case enterprise
    case unknown
}

public struct BuildInfo: Codable, Hashable, Sendable {
    public let version: String
    public let buildNumber: String
    public let channel: BuildChannel
    public let isDebug: Bool
    public let sdk: String

    public init(version: String, buildNumber: String, channel: BuildChannel, isDebug: Bool, sdk: String) {
        self.version = version
        self.buildNumber = buildNumber
        self.channel = channel
        self.isDebug = isDebug
        self.sdk = sdk
    }

    public init(bundle: Bundle = .main) {
        let info = bundle.infoDictionary ?? [:]
        self.version = info["CFBundleShortVersionString"] as? String ?? "0.1.0"
        self.buildNumber = info["CFBundleVersion"] as? String ?? "1"
        self.channel = BuildConfiguration.detectChannel(bundle: bundle)
        #if DEBUG
        self.isDebug = true
        #else
        self.isDebug = false
        #endif
        self.sdk = info["DTSDKName"] as? String ?? "unknown"
    }

    public static let development = BuildInfo(
        version: "0.1.0",
        buildNumber: "1",
        channel: .debug,
        isDebug: true,
        sdk: "iphoneos"
    )

    public var displayVersion: String {
        "\(version) (\(buildNumber))"
    }
}

public enum BuildConfiguration {
    public static func detectChannel(bundle: Bundle = .main) -> BuildChannel {
        #if DEBUG
        return .debug
        #else
        if bundle.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" {
            return .testFlight
        }
        if bundle.infoDictionary?["TGVisualEnterpriseBuild"] as? Bool == true {
            return .enterprise
        }
        return .appStore
        #endif
    }

    /// Configuration keys that must never appear in a distributed `Info.plist`.
    /// The check is used by diagnostics and by `Scripts/validate_project.sh`.
    public static let forbiddenInfoPlistKeys: Set<String> = [
        "TGVisualTDLibDatabaseEncryptionKey",
        "TGVisualPrivateKey",
        "TGVisualProvisioningProfile"
    ]

    public static func assertNoEmbeddedSecrets(in info: [String: Any]) -> [String] {
        var found: [String] = []
        for key in forbiddenInfoPlistKeys where info[key] != nil {
            found.append(key)
        }
        if let hash = info["TGVisualAPIHash"] as? String, hash.count > 0, hash.contains("YOUR_") {
            found.append("TGVisualAPIHash placeholders")
        }
        return found
    }
}
