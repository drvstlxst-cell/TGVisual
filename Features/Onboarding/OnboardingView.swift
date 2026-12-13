import SwiftUI
import TGVisualConfig
import TGVisualCore
import TGVisualTelegram

struct OnboardingView: View {
    @ObservedObject var coordinator: AppCoordinator
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var themeManager: ThemeManager
    @State private var isStarting = false
    @State private var apiID = ""
    @State private var apiHash = ""
    @State private var credentialError: String?

    var body: some View {
        ZStack {
            TGGradientBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: TGSpace.lg) {
                    Spacer(minLength: TGSpace.xl)
                    brand
                    VStack(alignment: .leading, spacing: TGSpace.sm) {
                        Text("A Telegram client with its own visual layer.")
                            .font(.system(size: 31 * themeManager.fontScale, weight: .bold, design: .rounded))
                            .foregroundStyle(themeManager.theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Real chats stay real. Gifts, Stars, Premium, levels and demo conversations are local artwork, clearly marked DEMO, and never sent to Telegram.")
                            .font(.system(size: 16 * themeManager.fontScale, design: .rounded))
                            .foregroundStyle(themeManager.theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(spacing: TGSpace.sm) {
                        feature(symbol: "bubble.left.and.text.bubble.right", title: "Real Telegram", detail: "TDLib authorization, chats, messages and media.")
                        feature(symbol: "paintpalette", title: "Visual Studio", detail: "Local profile, gifts, Stars, themes and presets.")
                        feature(symbol: "rectangle.on.rectangle.angled", title: "Demo Studio", detail: "Fictitious conversations with permanent DEMO markings.")
                        feature(symbol: "archivebox", title: "Private archive", detail: "Save only messages Telegram allows you to save.")
                    }

                    if TDLibBuildInfo.isLinked && !coordinator.container.hasTelegramCredentials {
                        VStack(alignment: .leading, spacing: TGSpace.sm) {
                            Text("Telegram application credentials")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(themeManager.theme.textPrimary)
                            Text("Create an application at my.telegram.org/apps. These values identify this client build, not your Telegram account. They are stored in Keychain.")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(themeManager.theme.textSecondary)
                            TextField("api_id", text: $apiID)
                                .keyboardType(.numberPad)
                                .modifier(TGFieldChrome())
                            SecureField("api_hash", text: $apiHash)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .modifier(TGFieldChrome())
                            if let credentialError {
                                Text(credentialError)
                                    .font(.caption)
                                    .foregroundStyle(themeManager.theme.danger)
                            }
                        }
                        .padding(TGSpace.sm)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(themeManager.theme.card)
                        )
                    }

                    VStack(spacing: TGSpace.sm) {
                        TGButton(
                            isStarting ? "Connecting…" : "Connect Telegram",
                            systemImage: "paperplane.fill",
                            isLoading: isStarting
                        ) {
                            isStarting = true
                            credentialError = nil
                            if !coordinator.container.hasTelegramCredentials {
                                do {
                                    try coordinator.saveTelegramAPICredentials(apiID: apiID, apiHash: apiHash)
                                } catch {
                                    credentialError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                                    isStarting = false
                                    return
                                }
                            }
                            Task {
                                await coordinator.startTelegram()
                                isStarting = false
                            }
                        }
                        TGButton("Explore local studio", systemImage: "sparkles", variant: .secondary) {
                            coordinator.enterLocalMode(reason: "Local mode. Telegram is not connected; every demo object is marked DEMO.")
                        }
                    }
                    .padding(.top, TGSpace.sm)

                    if !TDLibBuildInfo.isLinked {
                        TGDisclosureBanner(TDLibBuildInfo.statusMessage, symbol: "wrench.and.screwdriver.fill")
                    }
                    if !coordinator.container.hasTelegramCredentials {
                        TGDisclosureBanner(
                            "Telegram API credentials are not configured. Enter them above, or add TGVisualAPIID and TGVisualAPIHash through Config/Local.xcconfig. Local studio remains available.",
                            symbol: "key.fill"
                        )
                    }
                    if let banner = appState.banner {
                        TGErrorBanner(banner)
                    }

                    Text("By continuing you confirm that demonstration gifts, balances, Premium badges and levels are not real assets or payments.")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(themeManager.theme.textSecondary)
                        .padding(.bottom, TGSpace.xl)
                }
                .tgScreenPadding()
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var brand: some View {
        HStack(spacing: TGSpace.sm) {
            ZStack {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(themeManager.theme.accent.opacity(0.15))
                    .frame(width: 52, height: 52)
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(themeManager.theme.accent)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(AppConfig.current.productName)
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(themeManager.theme.textPrimary)
                Text("Independent Telegram client")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
            }
            Spacer()
            TGPill("iOS 16+")
        }
    }

    private func feature(symbol: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: TGSpace.sm) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(themeManager.theme.accent)
                .frame(width: 38, height: 38)
                .background(Circle().fill(themeManager.theme.accent.opacity(0.12)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                Text(detail)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(TGSpace.sm)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(themeManager.theme.card)
        )
    }
}
