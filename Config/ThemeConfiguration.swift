import Foundation

public enum ThemeConfiguration {
    public static let defaultThemeID = "dark-purple"
    public static let customThemeIDPrefix = "custom-"
    public static let maximumCustomThemes = 24
    public static let minimumFontScale = 0.85
    public static let maximumFontScale = 1.35
    public static let minimumCornerRadius = 4.0
    public static let maximumCornerRadius = 30.0
    public static let minimumOpacity = 0.35
    public static let maximumOpacity = 1.0
    public static let animationDuration = 0.28
    public static let reducedMotionDuration = 0.01

    public static let requiredThemeIDs = [
        "dark-purple",
        "pure-black",
        "minimal-light",
        "graphite"
    ]

    public static let demoWatermarkText = "DEMO · TG VISUAL"
    public static let demoWatermarkOpacity = 0.82
}
