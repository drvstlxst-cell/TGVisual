import Foundation

/// Feature switches that are safe to persist in `Info.plist` or override from a
/// debug build. Safety-critical switches (the DEMO watermark, archive restrictions,
/// redaction) are intentionally not represented here and cannot be disabled.
public struct FeatureFlags: Codable, Hashable, Sendable {
    public var visualEditor: Bool
    public var giftEditor: Bool
    public var starsEditor: Bool
    public var profileEditor: Bool
    public var demoStudio: Bool
    public var messageArchive: Bool
    public var customThemes: Bool
    public var presets: Bool
    public var backupAndRestore: Bool
    public var callsTab: Bool
    public var biometricAppLock: Bool
    public var diagnostics: Bool

    public init(
        visualEditor: Bool = true,
        giftEditor: Bool = true,
        starsEditor: Bool = true,
        profileEditor: Bool = true,
        demoStudio: Bool = true,
        messageArchive: Bool = true,
        customThemes: Bool = true,
        presets: Bool = true,
        backupAndRestore: Bool = true,
        callsTab: Bool = false,
        biometricAppLock: Bool = true,
        diagnostics: Bool = true
    ) {
        self.visualEditor = visualEditor
        self.giftEditor = giftEditor
        self.starsEditor = starsEditor
        self.profileEditor = profileEditor
        self.demoStudio = demoStudio
        self.messageArchive = messageArchive
        self.customThemes = customThemes
        self.presets = presets
        self.backupAndRestore = backupAndRestore
        self.callsTab = callsTab
        self.biometricAppLock = biometricAppLock
        self.diagnostics = diagnostics
    }

    public static let standard = FeatureFlags()

    public static func from(info: [String: Any]) -> FeatureFlags {
        let defaults = FeatureFlags.standard
        func flag(_ key: String, _ fallback: Bool) -> Bool {
            if let value = info[key] as? Bool { return value }
            if let value = info[key] as? String { return (value as NSString).boolValue }
            return fallback
        }
        return FeatureFlags(
            visualEditor: flag("TGVisualFeatureVisualEditor", defaults.visualEditor),
            giftEditor: flag("TGVisualFeatureGifts", defaults.giftEditor),
            starsEditor: flag("TGVisualFeatureStars", defaults.starsEditor),
            profileEditor: flag("TGVisualFeatureProfileEditor", defaults.profileEditor),
            demoStudio: flag("TGVisualFeatureDemoStudio", defaults.demoStudio),
            messageArchive: flag("TGVisualFeatureArchive", defaults.messageArchive),
            customThemes: flag("TGVisualFeatureCustomThemes", defaults.customThemes),
            presets: flag("TGVisualFeaturePresets", defaults.presets),
            backupAndRestore: flag("TGVisualFeatureBackup", defaults.backupAndRestore),
            callsTab: flag("TGVisualFeatureCalls", defaults.callsTab),
            biometricAppLock: flag("TGVisualFeatureBiometricLock", defaults.biometricAppLock),
            diagnostics: flag("TGVisualFeatureDiagnostics", defaults.diagnostics)
        )
    }
}
