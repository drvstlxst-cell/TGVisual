import Foundation

public enum ThemeAppearance: String, Codable, CaseIterable, Identifiable, Sendable {
    case dark
    case light

    public var id: String { rawValue }
    public var label: String { self == .dark ? "Dark" : "Light" }
}

public struct ThemeColors: Codable, Hashable, Sendable {
    public var background: String
    public var secondaryBackground: String
    public var card: String
    public var accent: String
    public var textPrimary: String
    public var textSecondary: String
    public var messageIncoming: String
    public var messageOutgoing: String
    public var button: String
    public var buttonText: String
    public var border: String
    public var danger: String
    public var success: String
    public var warning: String
    public var overlay: String

    public init(
        background: String,
        secondaryBackground: String,
        card: String,
        accent: String,
        textPrimary: String,
        textSecondary: String,
        messageIncoming: String,
        messageOutgoing: String,
        button: String,
        buttonText: String,
        border: String,
        danger: String,
        success: String,
        warning: String,
        overlay: String
    ) {
        self.background = background
        self.secondaryBackground = secondaryBackground
        self.card = card
        self.accent = accent
        self.textPrimary = textPrimary
        self.textSecondary = textSecondary
        self.messageIncoming = messageIncoming
        self.messageOutgoing = messageOutgoing
        self.button = button
        self.buttonText = buttonText
        self.border = border
        self.danger = danger
        self.success = success
        self.warning = warning
        self.overlay = overlay
    }

    public func isValid() -> Bool {
        [
            background, secondaryBackground, card, accent, textPrimary, textSecondary,
            messageIncoming, messageOutgoing, button, buttonText, border, danger,
            success, warning, overlay
        ].allSatisfy(HexColor.isValid)
    }

    public mutating func set(_ key: ThemeColorKey, to value: String) {
        guard HexColor.isValid(value) else { return }
        switch key {
        case .background: background = value
        case .secondaryBackground: secondaryBackground = value
        case .card: card = value
        case .accent: accent = value
        case .textPrimary: textPrimary = value
        case .textSecondary: textSecondary = value
        case .messageIncoming: messageIncoming = value
        case .messageOutgoing: messageOutgoing = value
        case .button: button = value
        case .buttonText: buttonText = value
        case .border: border = value
        case .danger: danger = value
        case .success: success = value
        case .warning: warning = value
        case .overlay: overlay = value
        }
    }

    public func value(for key: ThemeColorKey) -> String {
        switch key {
        case .background: background
        case .secondaryBackground: secondaryBackground
        case .card: card
        case .accent: accent
        case .textPrimary: textPrimary
        case .textSecondary: textSecondary
        case .messageIncoming: messageIncoming
        case .messageOutgoing: messageOutgoing
        case .button: button
        case .buttonText: buttonText
        case .border: border
        case .danger: danger
        case .success: success
        case .warning: warning
        case .overlay: overlay
        }
    }
}

public enum ThemeColorKey: String, CaseIterable, Identifiable, Sendable {
    case background
    case secondaryBackground
    case card
    case accent
    case textPrimary
    case textSecondary
    case messageIncoming
    case messageOutgoing
    case button
    case buttonText
    case border
    case danger
    case success
    case warning
    case overlay

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .background: "Background"
        case .secondaryBackground: "Secondary background"
        case .card: "Cards"
        case .accent: "Accent"
        case .textPrimary: "Primary text"
        case .textSecondary: "Secondary text"
        case .messageIncoming: "Incoming messages"
        case .messageOutgoing: "Outgoing messages"
        case .button: "Buttons"
        case .buttonText: "Button text"
        case .border: "Borders"
        case .danger: "Danger"
        case .success: "Success"
        case .warning: "Warning"
        case .overlay: "Overlay"
        }
    }
}

public struct AppTheme: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var appearance: ThemeAppearance
    public var colors: ThemeColors
    public var cornerRadius: Double
    public var fontScale: Double
    public var surfaceOpacity: Double
    public var animationsEnabled: Bool
    public var isBuiltIn: Bool
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: String,
        name: String,
        appearance: ThemeAppearance,
        colors: ThemeColors,
        cornerRadius: Double = 18,
        fontScale: Double = 1,
        surfaceOpacity: Double = 0.92,
        animationsEnabled: Bool = true,
        isBuiltIn: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.appearance = appearance
        self.colors = colors
        self.cornerRadius = cornerRadius
        self.fontScale = fontScale
        self.surfaceOpacity = surfaceOpacity
        self.animationsEnabled = animationsEnabled
        self.isBuiltIn = isBuiltIn
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, appearance, colors, cornerRadius, fontScale, surfaceOpacity,
             animationsEnabled, isBuiltIn, createdAt, updatedAt
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(appearance, forKey: .appearance)
        try container.encode(colors, forKey: .colors)
        try container.encode(cornerRadius, forKey: .cornerRadius)
        try container.encode(fontScale, forKey: .fontScale)
        try container.encode(surfaceOpacity, forKey: .surfaceOpacity)
        try container.encode(animationsEnabled, forKey: .animationsEnabled)
        try container.encode(isBuiltIn, forKey: .isBuiltIn)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        appearance = try container.decodeIfPresent(ThemeAppearance.self, forKey: .appearance) ?? .dark
        colors = try container.decode(ThemeColors.self, forKey: .colors)
        cornerRadius = try container.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? 18
        fontScale = try container.decodeIfPresent(Double.self, forKey: .fontScale) ?? 1
        surfaceOpacity = try container.decodeIfPresent(Double.self, forKey: .surfaceOpacity) ?? 0.92
        animationsEnabled = try container.decodeIfPresent(Bool.self, forKey: .animationsEnabled) ?? true
        isBuiltIn = try container.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? false
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date(timeIntervalSince1970: 0)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
    }

    public func validated() throws -> AppTheme {
        guard !id.isEmpty, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ValidationError.emptyField("Theme name")
        }
        guard colors.isValid() else { throw ValidationError.invalidColor }
        guard fontScale >= 0.75, fontScale <= 1.5 else {
            throw ValidationError.outOfRange("Font scale", 0.75, 1.5)
        }
        guard cornerRadius >= 0, cornerRadius <= 40 else {
            throw ValidationError.outOfRange("Corner radius", 0, 40)
        }
        guard surfaceOpacity >= 0.2, surfaceOpacity <= 1 else {
            throw ValidationError.outOfRange("Opacity", 0.2, 1)
        }
        return self
    }
}

public extension AppTheme {
    static let darkPurple = AppTheme(
        id: "dark-purple",
        name: "Dark Purple",
        appearance: .dark,
        colors: ThemeColors(
            background: "#090711",
            secondaryBackground: "#120D1F",
            card: "#1A1329",
            accent: "#B794FF",
            textPrimary: "#F7F3FF",
            textSecondary: "#A79CB9",
            messageIncoming: "#1E1730",
            messageOutgoing: "#4A2C82",
            button: "#8E6AE8",
            buttonText: "#FFFFFF",
            border: "#2D2342",
            danger: "#FF6B7A",
            success: "#5FD9A6",
            warning: "#FFC46B",
            overlay: "#000000CC"
        ),
        cornerRadius: 20,
        isBuiltIn: true
    )

    static let pureBlack = AppTheme(
        id: "pure-black",
        name: "Pure Black",
        appearance: .dark,
        colors: ThemeColors(
            background: "#000000",
            secondaryBackground: "#070707",
            card: "#101010",
            accent: "#E8E8E8",
            textPrimary: "#FFFFFF",
            textSecondary: "#9B9B9B",
            messageIncoming: "#141414",
            messageOutgoing: "#2A2A2A",
            button: "#F2F2F2",
            buttonText: "#050505",
            border: "#242424",
            danger: "#FF5C6C",
            success: "#4FDCA0",
            warning: "#FFD166",
            overlay: "#000000D9"
        ),
        cornerRadius: 14,
        surfaceOpacity: 1,
        animationsEnabled: false,
        isBuiltIn: true
    )

    static let minimalLight = AppTheme(
        id: "minimal-light",
        name: "Minimal Light",
        appearance: .light,
        colors: ThemeColors(
            background: "#F7F6F2",
            secondaryBackground: "#EFEEE8",
            card: "#FFFFFF",
            accent: "#5A47C8",
            textPrimary: "#15131C",
            textSecondary: "#6D6977",
            messageIncoming: "#FFFFFF",
            messageOutgoing: "#DED8FF",
            button: "#5A47C8",
            buttonText: "#FFFFFF",
            border: "#E2DFD7",
            danger: "#C73549",
            success: "#1D8A62",
            warning: "#A66A00",
            overlay: "#1A1524AA"
        ),
        cornerRadius: 22,
        surfaceOpacity: 1,
        isBuiltIn: true
    )

    static let graphite = AppTheme(
        id: "graphite",
        name: "Graphite",
        appearance: .dark,
        colors: ThemeColors(
            background: "#111315",
            secondaryBackground: "#171A1D",
            card: "#1E2226",
            accent: "#7DB7FF",
            textPrimary: "#F1F4F7",
            textSecondary: "#99A2AC",
            messageIncoming: "#22272C",
            messageOutgoing: "#29405C",
            button: "#3D7CBF",
            buttonText: "#FFFFFF",
            border: "#30363D",
            danger: "#FF7182",
            success: "#62D6AE",
            warning: "#F3C56A",
            overlay: "#000000CC"
        ),
        cornerRadius: 12,
        isBuiltIn: true
    )

    static let builtIns: [AppTheme] = [.darkPurple, .pureBlack, .minimalLight, .graphite]
}

public enum HexColor {
    public static func isValid(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("#") else { return false }
        let hex = String(trimmed.dropFirst())
        guard hex.count == 6 || hex.count == 8 else { return false }
        return hex.allSatisfy(\.isHexDigit)
    }

    public static func normalized(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return trimmed.hasPrefix("#") ? trimmed : "#\(trimmed)"
    }
}
