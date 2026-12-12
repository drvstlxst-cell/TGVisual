import TGVisualConfig
import SwiftUI

public enum TGSpace {
    public static let xxs: CGFloat = 4
    public static let xs: CGFloat = 8
    public static let sm: CGFloat = 12
    public static let md: CGFloat = 16
    public static let lg: CGFloat = 24
    public static let xl: CGFloat = 32
    public static let xxl: CGFloat = 48
    public static let screenHorizontal: CGFloat = 20
}

public enum TGSize {
    public static let minimumTapTarget: CGFloat = 44
    public static let avatarSmall: CGFloat = 32
    public static let avatarMedium: CGFloat = 48
    public static let avatarLarge: CGFloat = 84
    public static let tabBar: CGFloat = 58
    public static let composerMaxHeight: CGFloat = 140
}

public struct TGFonts: Sendable {
    public let scale: CGFloat

    public init(scale: CGFloat = 1) {
        self.scale = min(max(scale, 0.8), 1.4)
    }

    public var largeTitle: Font { .system(size: 32 * scale, weight: .bold, design: .rounded) }
    public var title: Font { .system(size: 24 * scale, weight: .bold, design: .rounded) }
    public var headline: Font { .system(size: 18 * scale, weight: .semibold, design: .rounded) }
    public var body: Font { .system(size: 16 * scale, weight: .regular, design: .rounded) }
    public var callout: Font { .system(size: 15 * scale, weight: .medium, design: .rounded) }
    public var caption: Font { .system(size: 12 * scale, weight: .medium, design: .rounded) }
    public var micro: Font { .system(size: 10 * scale, weight: .semibold, design: .rounded) }
    public var mono: Font { .system(size: 13 * scale, weight: .regular, design: .monospaced) }
}

public struct TGThemeTokens {
    public let theme: AppTheme

    public init(theme: AppTheme) {
        self.theme = theme
    }

    public var fonts: TGFonts { TGFonts(scale: CGFloat(theme.fontScale)) }
    public var radius: CGFloat { CGFloat(theme.cornerRadius) }
    public var smallRadius: CGFloat { max(6, CGFloat(theme.cornerRadius) * 0.55) }
    public var cardRadius: CGFloat { CGFloat(theme.cornerRadius) }
    public var sheetRadius: CGFloat { max(16, CGFloat(theme.cornerRadius) * 1.35) }
    public var animation: Animation {
        theme.animationsEnabled ? .easeInOut(duration: ThemeConfiguration.animationDuration) : .linear(duration: ThemeConfiguration.reducedMotionDuration)
    }
    public var spring: Animation {
        theme.animationsEnabled ? .spring(response: 0.32, dampingFraction: 0.82) : .linear(duration: ThemeConfiguration.reducedMotionDuration)
    }
}

public struct TGGradientBackground: View {
    @EnvironmentObject private var themeManager: ThemeManager

    public init() {}

    public var body: some View {
        themeManager.theme.gradient
            .overlay(alignment: .topTrailing) {
                Circle()
                    .fill(themeManager.theme.accent.opacity(0.12))
                    .frame(width: 320, height: 320)
                    .blur(radius: 80)
                    .offset(x: 120, y: -140)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomLeading) {
                Circle()
                    .fill(themeManager.theme.button.opacity(0.08))
                    .frame(width: 260, height: 260)
                    .blur(radius: 90)
                    .offset(x: -90, y: 120)
                    .allowsHitTesting(false)
            }
            .ignoresSafeArea()
    }
}
