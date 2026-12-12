import SwiftUI
import TGVisualCore
import TGVisualSecurity
import TGVisualTelegram

struct RootView: View {
    @ObservedObject var coordinator: AppCoordinator
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var session: TelegramSessionManager
    @EnvironmentObject private var privacy: PrivacyManager

    var body: some View {
        ZStack {
            TGGradientBackground()
            switch appState.phase {
            case .launching:
                LaunchInlineView(message: appState.launchMessage)
            case .onboarding:
                OnboardingView(coordinator: coordinator)
            case .authorization:
                AuthorizationView(coordinator: coordinator)
            case .ready, .localMode:
                MainTabView(coordinator: coordinator)
            case .failed(let message):
                VStack(spacing: TGSpace.md) {
                    TGEmptyState(
                        symbol: "exclamationmark.octagon",
                        title: "TG VISUAL could not start",
                        message: message
                    )
                    TGButton("Open local studio", variant: .secondary) {
                        coordinator.enterLocalMode(reason: message)
                    }
                    .tgScreenPadding()
                }
            }

            if privacy.isObscured || privacy.isLocked {
                PrivacyShieldView {
                    Task {
                        _ = await privacy.unlock()
                        privacy.setObscured(false)
                    }
                }
                .transition(.opacity)
            }
        }
        .preferredColorScheme(themeManager.theme.appearance == .dark ? .dark : .light)
        .tint(themeManager.theme.accent)
        .animation(themeManager.isReducedMotion ? nil : .easeInOut(duration: 0.24), value: appState.phase)
        .animation(.easeInOut(duration: 0.2), value: privacy.isObscured)
        .alert("TG VISUAL", isPresented: Binding(
            get: { appState.banner != nil && appState.isReady },
            set: { if !$0 { appState.clearBanner() } }
        )) {
            Button("OK") { appState.clearBanner() }
        } message: {
            Text(appState.banner ?? "")
        }
    }
}

private struct LaunchInlineView: View {
    let message: String
    @EnvironmentObject private var themeManager: ThemeManager

    var body: some View {
        VStack(spacing: TGSpace.md) {
            ProgressView().tint(themeManager.theme.accent)
            Text(message)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
        }
    }
}

struct PrivacyShieldView: View {
    let unlock: () -> Void
    @EnvironmentObject private var themeManager: ThemeManager

    var body: some View {
        ZStack {
            themeManager.theme.background.ignoresSafeArea()
            VStack(spacing: TGSpace.md) {
                Image(systemName: "eye.slash.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(themeManager.theme.accent)
                Text("TG VISUAL is locked")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                Text("Your local visual data is hidden while the app is in the background.")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
                    .multilineTextAlignment(.center)
                TGButton("Unlock", systemImage: "faceid", action: unlock)
                    .frame(maxWidth: 240)
            }
            .padding(TGSpace.lg)
        }
    }
}

struct MainTabView: View {
    @ObservedObject var coordinator: AppCoordinator
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var themeManager: ThemeManager
    @State private var showVisualEditor = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch appState.selectedTab {
                case .chats:
                    NavigationStack { ChatsView(coordinator: coordinator) }
                case .contacts:
                    NavigationStack { ContactsView(coordinator: coordinator) }
                case .gifts:
                    NavigationStack { GiftsView(coordinator: coordinator) }
                case .profile:
                    NavigationStack { ProfileView(coordinator: coordinator, showVisualEditor: $showVisualEditor) }
                case .settings:
                    NavigationStack { SettingsView(coordinator: coordinator, showVisualEditor: $showVisualEditor) }
                }
            }
            .padding(.bottom, 72)

            if appState.isLocalMode {
                LocalModeRibbon {
                    Task { await coordinator.startTelegram() }
                }
                .padding(.horizontal, TGSpace.md)
                .padding(.bottom, 78)
                .allowsHitTesting(true)
            }

            TabBar(selection: $appState.selectedTab)
        }
        .sheet(isPresented: $showVisualEditor) {
            NavigationStack {
                VisualEditorView(coordinator: coordinator)
            }
            .environmentObject(themeManager)
            .environmentObject(appState)
            .environmentObject(coordinator.container)
        }
    }
}

private struct TabBar: View {
    @Binding var selection: AppTab
    @EnvironmentObject private var themeManager: ThemeManager

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: selection == tab ? "\(tab.symbol).fill" : tab.symbol)
                            .font(.system(size: 18, weight: selection == tab ? .semibold : .regular))
                            .frame(height: 22)
                        Text(tab.title)
                            .font(.system(size: 9, weight: selection == tab ? .bold : .medium, design: .rounded))
                    }
                    .foregroundStyle(selection == tab ? themeManager.theme.accent : themeManager.theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab ? .isSelected : AccessibilityTraits())
            }
        }
        .padding(.top, 9)
        .padding(.bottom, 7)
        .padding(.horizontal, TGSpace.xs)
        .background(.ultraThinMaterial)
        .background(themeManager.theme.secondaryBackground.opacity(0.86))
        .overlay(alignment: .top) {
            Rectangle().fill(themeManager.theme.border.opacity(0.7)).frame(height: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, TGSpace.sm)
        .padding(.bottom, 4)
        .shadow(color: .black.opacity(themeManager.theme.appearance == .dark ? 0.35 : 0.1), radius: 20, y: 8)
    }
}

private struct LocalModeRibbon: View {
    let connect: () -> Void
    @EnvironmentObject private var themeManager: ThemeManager

    var body: some View {
        HStack(spacing: TGSpace.xs) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .bold))
            Text("Local mode · Telegram is not connected")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
            Spacer()
            Button("Connect", action: connect)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(themeManager.theme.accent)
        }
        .foregroundStyle(themeManager.theme.textSecondary)
        .padding(.horizontal, TGSpace.sm)
        .padding(.vertical, 8)
        .background(
            Capsule().fill(themeManager.theme.card.opacity(0.96))
        )
        .overlay(Capsule().stroke(themeManager.theme.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}
