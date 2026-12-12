import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public extension Color {
    init(hex: String, opacity: Double = 1.0) {
        let normalized = HexColor.normalized(hex).replacingOccurrences(of: "#", with: "")
        var value: UInt64 = 0
        Scanner(string: normalized).scanHexInt64(&value)

        let red, green, blue, alpha: Double
        if normalized.count == 8 {
            red = Double((value >> 24) & 0xFF) / 255
            green = Double((value >> 16) & 0xFF) / 255
            blue = Double((value >> 8) & 0xFF) / 255
            alpha = Double(value & 0xFF) / 255 * opacity
        } else {
            red = Double((value >> 16) & 0xFF) / 255
            green = Double((value >> 8) & 0xFF) / 255
            blue = Double(value & 0xFF) / 255
            alpha = opacity
        }
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    var tgHex: String {
        #if canImport(UIKit)
        let color = UIColor(self)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return "#000000" }
        return String(format: "#%02X%02X%02X", Int(red * 255), Int(green * 255), Int(blue * 255))
        #elseif canImport(AppKit)
        let color = NSColor(self).usingColorSpace(.sRGB) ?? .black
        return String(
            format: "#%02X%02X%02X",
            Int(color.redComponent * 255),
            Int(color.greenComponent * 255),
            Int(color.blueComponent * 255)
        )
        #else
        return "#000000"
        #endif
    }
}

public extension AppTheme {
    var background: Color { Color(hex: colors.background) }
    var secondaryBackground: Color { Color(hex: colors.secondaryBackground) }
    var card: Color { Color(hex: colors.card, opacity: surfaceOpacity) }
    var accent: Color { Color(hex: colors.accent) }
    var textPrimary: Color { Color(hex: colors.textPrimary) }
    var textSecondary: Color { Color(hex: colors.textSecondary) }
    var messageIncoming: Color { Color(hex: colors.messageIncoming) }
    var messageOutgoing: Color { Color(hex: colors.messageOutgoing) }
    var button: Color { Color(hex: colors.button) }
    var buttonText: Color { Color(hex: colors.buttonText) }
    var border: Color { Color(hex: colors.border) }
    var danger: Color { Color(hex: colors.danger) }
    var success: Color { Color(hex: colors.success) }
    var warning: Color { Color(hex: colors.warning) }
    var overlay: Color { Color(hex: colors.overlay) }

    var gradient: LinearGradient {
        LinearGradient(
            colors: [background, secondaryBackground, background],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
