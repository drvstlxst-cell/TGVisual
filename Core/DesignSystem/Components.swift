import SwiftUI

// MARK: - Surfaces

public struct TGCard<Content: View>: View {
    @EnvironmentObject private var themeManager: ThemeManager
    private let padding: CGFloat
    private let content: Content

    public init(padding: CGFloat = TGSpace.md, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: TGThemeTokens(theme: themeManager.theme).cardRadius, style: .continuous)
                    .fill(themeManager.theme.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: TGThemeTokens(theme: themeManager.theme).cardRadius, style: .continuous)
                            .stroke(themeManager.theme.border.opacity(0.7), lineWidth: 1)
                    )
            )
    }
}

public struct TGDisclosureBanner: View {
    @EnvironmentObject private var themeManager: ThemeManager
    private let text: String
    private let symbol: String
    private let tint: Color?

    public init(_ text: String, symbol: String = "info.circle.fill", tint: Color? = nil) {
        self.text = text
        self.symbol = symbol
        self.tint = tint
    }

    public var body: some View {
        HStack(alignment: .top, spacing: TGSpace.sm) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint ?? themeManager.theme.accent)
                .accessibilityHidden(true)
            Text(text)
                .font(TGThemeTokens(theme: themeManager.theme).fonts.caption)
                .foregroundStyle(themeManager.theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(TGSpace.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill((tint ?? themeManager.theme.accent).opacity(0.09))
        )
    }
}

// MARK: - Badges

public struct TGDemoBadge: View {
    @EnvironmentObject private var themeManager: ThemeManager
    private let compact: Bool

    public init(compact: Bool = false) {
        self.compact = compact
    }

    public var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: compact ? 7 : 8, weight: .bold))
            Text("DEMO")
                .font(.system(size: compact ? 8 : 9, weight: .black, design: .rounded))
                .tracking(0.6)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, compact ? 5 : 7)
        .padding(.vertical, compact ? 2 : 3)
        .background(
            Capsule().fill(Color(hex: "#D64545"))
        )
        .accessibilityLabel("Demonstration object. Not real Telegram data.")
    }
}

public struct TGPill: View {
    @EnvironmentObject private var themeManager: ThemeManager
    private let text: String
    private let tint: Color?

    public init(_ text: String, tint: Color? = nil) {
        self.text = text
        self.tint = tint
    }

    public var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .lineLimit(1)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .foregroundStyle(tint ?? themeManager.theme.textSecondary)
            .background(
                Capsule().fill((tint ?? themeManager.theme.textSecondary).opacity(0.12))
            )
    }
}

public struct TGSourceBadge: View {
    private let source: VisualSourceType

    public init(source: VisualSourceType) {
        self.source = source
    }

    public var body: some View {
        switch source {
        case .demoObject:
            TGDemoBadge(compact: true)
        default:
            TGPill(source.label, tint: source == .localOverride ? Color(hex: "#C99A32") : nil)
        }
    }
}

// MARK: - Buttons

public enum TGButtonVariant {
    case primary
    case secondary
    case ghost
    case destructive
}

public struct TGButton: View {
    @EnvironmentObject private var themeManager: ThemeManager
    private let title: String
    private let systemImage: String?
    private let variant: TGButtonVariant
    private let isLoading: Bool
    private let isEnabled: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        systemImage: String? = nil,
        variant: TGButtonVariant = .primary,
        isLoading: Bool = false,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.variant = variant
        self.isLoading = isLoading
        self.isEnabled = isEnabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: TGSpace.xs) {
                if isLoading {
                    ProgressView()
                        .tint(foreground)
                        .controlSize(.small)
                } else if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 14, weight: .semibold))
                }
                Text(title)
                    .font(TGThemeTokens(theme: themeManager.theme).fonts.callout)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: TGSize.minimumTapTarget)
            .padding(.horizontal, TGSpace.md)
            .foregroundStyle(foreground)
            .background(background)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(borderColor, lineWidth: variant == .secondary ? 1 : 0)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(TGPressButtonStyle())
        .disabled(!isEnabled || isLoading)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityLabel(title)
    }

    private var foreground: Color {
        switch variant {
        case .primary: themeManager.theme.buttonText
        case .secondary: themeManager.theme.textPrimary
        case .ghost: themeManager.theme.accent
        case .destructive: Color.white
        }
    }

    private var background: Color {
        switch variant {
        case .primary: themeManager.theme.button
        case .secondary: themeManager.theme.card
        case .ghost: Color.clear
        case .destructive: themeManager.theme.danger
        }
    }

    private var borderColor: Color {
        variant == .secondary ? themeManager.theme.border : Color.clear
    }
}

public struct TGIconButton: View {
    @EnvironmentObject private var themeManager: ThemeManager
    private let systemImage: String
    private let accessibilityLabel: String
    private let action: () -> Void

    public init(_ systemImage: String, accessibilityLabel: String, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.accessibilityLabel = accessibilityLabel
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(themeManager.theme.textPrimary)
                .frame(width: TGSize.minimumTapTarget, height: TGSize.minimumTapTarget)
                .background(Circle().fill(themeManager.theme.card))
        }
        .buttonStyle(TGPressButtonStyle())
        .accessibilityLabel(accessibilityLabel)
    }
}

public struct TGPressButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

// MARK: - Inputs

public struct TGInputField: View {
    @EnvironmentObject private var themeManager: ThemeManager
    private let label: String
    @Binding private var text: String
    private let prompt: String
    private let isSecure: Bool
    private let error: String?

    public init(
        _ label: String,
        text: Binding<String>,
        prompt: String = "",
        isSecure: Bool = false,
        error: String? = nil
    ) {
        self.label = label
        self._text = text
        self.prompt = prompt
        self.isSecure = isSecure
        self.error = error
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(TGThemeTokens(theme: themeManager.theme).fonts.caption)
                .foregroundStyle(themeManager.theme.textSecondary)
            Group {
                if isSecure {
                    SecureField(prompt, text: $text)
                } else {
                    TextField(prompt, text: $text, axis: .vertical)
                        .lineLimit(1...4)
                }
            }
            .font(TGThemeTokens(theme: themeManager.theme).fonts.body)
            .foregroundStyle(themeManager.theme.textPrimary)
            .tgNoAutocapitalization()
            .autocorrectionDisabled()
            .accessibilityLabel(label)
            .padding(.horizontal, TGSpace.sm)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(themeManager.theme.secondaryBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(error == nil ? themeManager.theme.border : themeManager.theme.danger, lineWidth: 1)
            )
            if let error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(themeManager.theme.danger)
            }
        }
    }
}

public struct TGSearchField: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @Binding private var text: String
    private let prompt: String

    public init(text: Binding<String>, prompt: String = "Search") {
        self._text = text
        self.prompt = prompt
    }

    public var body: some View {
        HStack(spacing: TGSpace.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(themeManager.theme.textSecondary)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .tgNoAutocapitalization()
                .autocorrectionDisabled()
                .font(TGThemeTokens(theme: themeManager.theme).fonts.body)
                .foregroundStyle(themeManager.theme.textPrimary)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(themeManager.theme.textSecondary)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, TGSpace.sm)
        .frame(minHeight: TGSize.minimumTapTarget)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(themeManager.theme.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(themeManager.theme.border, lineWidth: 1)
        )
    }
}

// MARK: - Structure

public struct TGSectionHeader: View {
    @EnvironmentObject private var themeManager: ThemeManager
    private let title: String
    private let subtitle: String?
    private let trailing: AnyView?

    public init(_ title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = nil
    }

    public init<Trailing: View>(_ title: String, subtitle: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = AnyView(trailing())
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(TGThemeTokens(theme: themeManager.theme).fonts.headline)
                    .foregroundStyle(themeManager.theme.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(TGThemeTokens(theme: themeManager.theme).fonts.caption)
                        .foregroundStyle(themeManager.theme.textSecondary)
                }
            }
            Spacer(minLength: TGSpace.sm)
            trailing
        }
        .accessibilityElement(children: .combine)
    }
}

public struct TGInfoRow: View {
    @EnvironmentObject private var themeManager: ThemeManager
    private let title: String
    private let value: String
    private let monospaced: Bool

    public init(_ title: String, value: String, monospaced: Bool = false) {
        self.title = title
        self.value = value
        self.monospaced = monospaced
    }

    public var body: some View {
        HStack(alignment: .top) {
            Text(title)
                .font(TGThemeTokens(theme: themeManager.theme).fonts.caption)
                .foregroundStyle(themeManager.theme.textSecondary)
            Spacer(minLength: TGSpace.md)
            Text(value)
                .font(monospaced ? TGThemeTokens(theme: themeManager.theme).fonts.mono : TGThemeTokens(theme: themeManager.theme).fonts.callout)
                .foregroundStyle(themeManager.theme.textPrimary)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }
}

public struct TGStatTile: View {
    @EnvironmentObject private var themeManager: ThemeManager
    private let title: String
    private let value: String
    private let symbol: String
    private let tint: Color?

    public init(title: String, value: String, symbol: String, tint: Color? = nil) {
        self.title = title
        self.value = value
        self.symbol = symbol
        self.tint = tint
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: TGSpace.xs) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint ?? themeManager.theme.accent)
                .accessibilityHidden(true)
            Text(value)
                .font(TGThemeTokens(theme: themeManager.theme).fonts.title)
                .foregroundStyle(themeManager.theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(TGThemeTokens(theme: themeManager.theme).fonts.caption)
                .foregroundStyle(themeManager.theme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(TGSpace.sm)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(themeManager.theme.card)
        )
        .accessibilityElement(children: .combine)
    }
}

// MARK: - States

public struct TGEmptyState: View {
    @EnvironmentObject private var themeManager: ThemeManager
    private let symbol: String
    private let title: String
    private let message: String
    private let actionTitle: String?
    private let action: (() -> Void)?

    public init(
        symbol: String,
        title: String,
        message: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.symbol = symbol
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: TGSpace.md) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(themeManager.theme.accent)
                .frame(width: 74, height: 74)
                .background(Circle().fill(themeManager.theme.accent.opacity(0.12)))
                .accessibilityHidden(true)
            Text(title)
                .font(TGThemeTokens(theme: themeManager.theme).fonts.headline)
                .foregroundStyle(themeManager.theme.textPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(TGThemeTokens(theme: themeManager.theme).fonts.body)
                .foregroundStyle(themeManager.theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                TGButton(actionTitle, variant: .secondary, action: action)
                    .frame(maxWidth: 260)
                    .padding(.top, TGSpace.xs)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(TGSpace.lg)
    }
}

public struct TGErrorBanner: View {
    @EnvironmentObject private var themeManager: ThemeManager
    private let message: String
    private let retry: (() -> Void)?

    public init(_ message: String, retry: (() -> Void)? = nil) {
        self.message = message
        self.retry = retry
    }

    public var body: some View {
        HStack(alignment: .top, spacing: TGSpace.xs) {
            Image(systemName: "exclamationmark.octagon.fill")
                .foregroundStyle(themeManager.theme.danger)
            Text(message)
                .font(TGThemeTokens(theme: themeManager.theme).fonts.caption)
                .foregroundStyle(themeManager.theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let retry {
                Button("Retry", action: retry)
                    .font(TGThemeTokens(theme: themeManager.theme).fonts.caption)
                    .foregroundStyle(themeManager.theme.accent)
            }
        }
        .padding(TGSpace.sm)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(themeManager.theme.danger.opacity(0.12))
        )
        .accessibilityElement(children: .combine)
    }
}

public struct TGLoadingState: View {
    @EnvironmentObject private var themeManager: ThemeManager
    private let message: String

    public init(_ message: String = "Loading…") {
        self.message = message
    }

    public var body: some View {
        VStack(spacing: TGSpace.sm) {
            ProgressView()
                .tint(themeManager.theme.accent)
            Text(message)
                .font(TGThemeTokens(theme: themeManager.theme).fonts.caption)
                .foregroundStyle(themeManager.theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(TGSpace.xl)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Avatar

public struct TGAvatar: View {
    @EnvironmentObject private var themeManager: ThemeManager
    private let image: Image?
    private let initials: String
    private let size: CGFloat
    private let seed: String
    private let showsDemoRing: Bool

    public init(
        image: Image? = nil,
        initials: String,
        size: CGFloat = TGSize.avatarMedium,
        seed: String = "",
        showsDemoRing: Bool = false
    ) {
        self.image = image
        self.initials = initials
        self.size = size
        self.seed = seed
        self.showsDemoRing = showsDemoRing
    }

    public var body: some View {
        ZStack {
            if let image {
                image
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(
                    colors: palette,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Text(initials.prefix(2).uppercased())
                    .font(.system(size: size * 0.34, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(
            Circle().stroke(
                showsDemoRing ? Color(hex: "#D64545") : themeManager.theme.border,
                lineWidth: showsDemoRing ? 2 : 1
            )
        )
        .accessibilityHidden(true)
    }

    private var palette: [Color] {
        let colors: [[String]] = [
            ["#7761D9", "#3D2C83"],
            ["#2F9C95", "#154C58"],
            ["#C46D4A", "#6D2E24"],
            ["#4A7FC4", "#243A6D"],
            ["#A34A8C", "#4D1D49"]
        ]
        let index = Int(seed.hashValue.magnitude % UInt(colors.count))
        return colors[index].map { Color(hex: $0) }
    }
}

// MARK: - Layout helpers

public struct TGFlowLayout<Content: View>: View {
    private let spacing: CGFloat
    private let content: Content

    public init(spacing: CGFloat = TGSpace.xs, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        // A wrapping stack is intentionally avoided; LazyVGrid is available on iOS 16
        // and gives predictable accessibility order.
        content
    }
}

public extension View {
    @ViewBuilder
    func tgNoAutocapitalization() -> some View {
        #if os(iOS) || os(tvOS)
        textInputAutocapitalization(.never)
        #else
        self
        #endif
    }

    func tgScreenPadding() -> some View {
        padding(.horizontal, TGSpace.screenHorizontal)
    }

    @ViewBuilder
    func tgHideScrollBackground() -> some View {
        #if os(iOS)
        scrollContentBackground(.hidden)
        #else
        self
        #endif
    }
}
