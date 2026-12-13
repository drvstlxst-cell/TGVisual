import SwiftUI
import TGVisualConfig
import TGVisualCore
import TGVisualData
import TGVisualEngine
import TGVisualSecurity
import TGVisualTelegram

struct SettingsView: View {
    @ObservedObject var coordinator: AppCoordinator
    @Binding var showVisualEditor: Bool
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var session: TelegramSessionManager
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var privacy: PrivacyManager
    @State private var showResetAll = false
    @State private var showSignOut = false
    @State private var resetResult: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                header
                accountSection
                appearanceSection
                visualSection
                privacySection
                diagnosticsSection
                aboutSection
                dangerSection
            }
            .tgScreenPadding()
            .padding(.top, TGSpace.sm)
            .padding(.bottom, TGSpace.xxl)
        }
        .tgHideScrollBackground()
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("Reset all local data?", isPresented: $showResetAll, titleVisibility: .visible) {
            Button("Reset everything local", role: .destructive) {
                Task {
                    do {
                        try await coordinator.container.resetManager.resetAllLocalData()
                        coordinator.themeManager.resetToDefault()
                        await coordinator.themeManager.bootstrap()
                        await coordinator.container.visualDataManager.refreshAfterExternalReset()
                        resetResult = "Local visual data, demo scenes, archive, media, themes and presets were removed. Telegram was not touched."
                    } catch {
                        resetResult = error.localizedDescription
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes every local visual object, demo scene, archived message, imported media file, custom theme and preset. It does not log you out of Telegram.")
        }
        .confirmationDialog("Sign out of Telegram?", isPresented: $showSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) {
                Task { await coordinator.signOut() }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Local reset", isPresented: Binding(
            get: { resetResult != nil },
            set: { if !$0 { resetResult = nil } }
        )) {
            Button("OK") { resetResult = nil }
        } message: {
            Text(resetResult ?? "")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Settings")
                .font(.system(size: 32 * themeManager.fontScale, weight: .bold, design: .rounded))
                .foregroundStyle(themeManager.theme.textPrimary)
            Text("Telegram, privacy and the local visual layer")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
        }
    }

    private var accountSection: some View {
        section("Account") {
            if appState.isLocalMode {
                settingsRow("Local mode", detail: "Telegram is not connected", symbol: "sparkles", tint: themeManager.theme.warning)
                TGButton("Connect Telegram", systemImage: "paperplane.fill", variant: .secondary) {
                    Task { await coordinator.startTelegram() }
                }
            } else {
                settingsRow(
                    session.currentUser?.displayName ?? "Telegram account",
                    detail: session.currentUser?.username.map { "@\($0)" } ?? session.state.shortLabel,
                    symbol: "person.crop.circle.fill",
                    tint: themeManager.theme.success
                )
                Button {
                    showSignOut = true
                } label: {
                    settingsRow("Sign out", detail: "Switch to another Telegram account", symbol: "rectangle.portrait.and.arrow.right", tint: themeManager.theme.danger)
                }
                .buttonStyle(.plain)
            }
            settingsRow(
                "Connection",
                detail: session.connection.label,
                symbol: "antenna.radiowaves.left.and.right",
                tint: session.connection == .ready ? themeManager.theme.success : themeManager.theme.textSecondary
            )

            if TDLibBuildInfo.isLinked {
                NavigationLink {
                    TelegramAPISetupView(coordinator: coordinator)
                } label: {
                    settingsRow(
                        "Telegram API credentials",
                        detail: coordinator.container.hasTelegramCredentials ? "Configured" : "Required for real login",
                        symbol: "key.fill",
                        tint: themeManager.theme.accent
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var appearanceSection: some View {
        section("Appearance") {
            NavigationLink {
                ThemeGalleryView(coordinator: coordinator)
            } label: {
                settingsRow(
                    "Themes",
                    detail: "\(themeManager.theme.name) · \(themeManager.customThemes.count) custom",
                    symbol: "paintpalette.fill",
                    tint: themeManager.theme.accent
                )
            }
            .buttonStyle(.plain)
            settingsRow(
                "Current appearance",
                detail: themeManager.theme.appearance.label,
                symbol: themeManager.theme.appearance == .dark ? "moon.stars.fill" : "sun.max.fill",
                tint: themeManager.theme.warning
            )
        }
    }

    private var visualSection: some View {
        section("Visual tools") {
            Button {
                showVisualEditor = true
            } label: {
                settingsRow("Visual Editor", detail: "Profiles, gifts, Stars, levels and history", symbol: "paintbrush.pointed.fill", tint: themeManager.theme.accent)
            }
            .buttonStyle(.plain)
            NavigationLink {
                PresetsView(coordinator: coordinator)
            } label: {
                settingsRow("Presets", detail: "Reusable local visual sets", symbol: "square.stack.3d.up.fill", tint: themeManager.theme.success)
            }
            .buttonStyle(.plain)
            NavigationLink {
                DemoStudioView(coordinator: coordinator)
            } label: {
                settingsRow("Demo Studio", detail: "Fictitious scenes with DEMO marks", symbol: "rectangle.on.rectangle.angled", tint: themeManager.theme.danger)
            }
            .buttonStyle(.plain)
            NavigationLink {
                MessageArchiveView(coordinator: coordinator)
            } label: {
                settingsRow("Message archive", detail: "Locally saved, Telegram-permitted messages", symbol: "archivebox.fill", tint: Color(hex: "#C99A32"))
            }
            .buttonStyle(.plain)
            NavigationLink {
                BackupView(coordinator: coordinator)
            } label: {
                settingsRow("Backup & restore", detail: "Encrypted export and verified import", symbol: "externaldrive.fill", tint: Color(hex: "#86C5A6"))
            }
            .buttonStyle(.plain)
        }
    }

    private var privacySection: some View {
        section("Privacy & security") {
            Toggle(isOn: Binding(
                get: { privacy.appLockEnabled },
                set: { privacy.appLockEnabled = $0 }
            )) {
                settingsRow("App lock", detail: "Require Face ID or device passcode", symbol: "faceid", tint: themeManager.theme.accent)
            }
            .tint(themeManager.theme.accent)
            settingsRow("Background privacy", detail: "Content is hidden in the app switcher", symbol: "eye.slash.fill", tint: themeManager.theme.success)
            settingsRow("Log redaction", detail: "Phones, codes, tokens and passwords are masked", symbol: "text.redaction", tint: themeManager.theme.success)
            settingsRow("Local-only demos", detail: "No demo asset is sent to Telegram", symbol: "checkmark.shield.fill", tint: themeManager.theme.success)
        }
    }

    private var diagnosticsSection: some View {
        section("Diagnostics") {
            NavigationLink {
                DiagnosticsView(coordinator: coordinator)
            } label: {
                settingsRow("System report", detail: "TDLib, configuration, database and counts", symbol: "stethoscope", tint: themeManager.theme.accent)
            }
            .buttonStyle(.plain)
            settingsRow("Build", detail: coordinator.container.config.buildInfo.displayVersion, symbol: "hammer.fill", tint: themeManager.theme.textSecondary)
            settingsRow("TDLib", detail: TDLibBuildInfo.isLinked ? "Linked" : "Not linked", symbol: "network", tint: TDLibBuildInfo.isLinked ? themeManager.theme.success : themeManager.theme.warning)
        }
    }

    private var aboutSection: some View {
        section("About") {
            settingsRow(coordinator.container.config.productName, detail: "Independent Telegram client with a local visual layer", symbol: "sparkles.rectangle.stack.fill", tint: themeManager.theme.accent)
            settingsRow("Minimum iOS", detail: "16.0", symbol: "iphone", tint: themeManager.theme.textSecondary)
            settingsRow("Source license", detail: "See LICENSES.md", symbol: "doc.text", tint: themeManager.theme.textSecondary)
        }
    }

    private var dangerSection: some View {
        section("Local data") {
            Button {
                showResetAll = true
            } label: {
                settingsRow("Reset all local data", detail: "Visuals, demos, archive, media, themes", symbol: "trash.fill", tint: themeManager.theme.danger)
            }
            .buttonStyle(.plain)
            Text("Telegram authorization is not exported and never appears in backups.")
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
                .padding(.top, 2)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader(title)
            VStack(spacing: 0) {
                content()
            }
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(themeManager.theme.card))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(themeManager.theme.border.opacity(0.6), lineWidth: 1))
        }
    }

    private func settingsRow(_ title: String, detail: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: TGSpace.sm) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(Circle().fill(tint.opacity(0.12)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                Text(detail)
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(themeManager.theme.textSecondary.opacity(0.6))
        }
        .padding(.horizontal, TGSpace.sm)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }
}

struct DiagnosticsView: View {
    @ObservedObject var coordinator: AppCoordinator
    @EnvironmentObject private var themeManager: ThemeManager
    @State private var accountCount = 0
    @State private var archiveCount = 0
    @State private var databaseVersion = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                TGDisclosureBanner(
                    "This report contains no phone numbers, codes, API hashes, session keys, or message contents.",
                    symbol: "shield.lefthalf.filled",
                    tint: themeManager.theme.success
                )
                TGCard {
                    VStack(spacing: TGSpace.sm) {
                        TGInfoRow("Product", value: coordinator.container.config.productName)
                        TGInfoRow("Version", value: coordinator.container.config.buildInfo.displayVersion)
                        TGInfoRow("Build channel", value: coordinator.container.config.buildInfo.channel.rawValue)
                        TGInfoRow("Bundle", value: coordinator.container.config.bundleIdentifier, monospaced: true)
                        TGInfoRow("Database schema", value: "\(databaseVersion)", monospaced: true)
                        TGInfoRow("Local accounts", value: "\(accountCount)", monospaced: true)
                        TGInfoRow("Archived messages", value: "\(archiveCount)", monospaced: true)
                        TGInfoRow("TDLib linked", value: TDLibBuildInfo.isLinked ? "Yes" : "No")
                        TGInfoRow("Telegram configured", value: coordinator.container.hasTelegramCredentials ? "Yes" : "No")
                        TGInfoRow("Authorization", value: coordinator.session.state.shortLabel)
                        TGInfoRow("Connection", value: coordinator.session.connection.label)
                    }
                }
                if TDLibBuildInfo.isLinked == false {
                    TGDisclosureBanner(TDLibBuildInfo.statusMessage, symbol: "wrench.and.screwdriver.fill", tint: themeManager.theme.warning)
                }
                let issues = coordinator.container.config.configurationIssues()
                if issues.isEmpty {
                    Label("No configuration issues detected.", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(themeManager.theme.success)
                } else {
                    TGSectionHeader("Configuration")
                    ForEach(issues) { issue in
                        TGErrorBanner(issue.message)
                    }
                }
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            accountCount = (try? coordinator.container.accountRepository.allAccounts().count) ?? 0
            archiveCount = (try? coordinator.container.archiveRepository.count(accountID: coordinator.container.activeAccount.id)) ?? 0
            databaseVersion = (try? DatabaseMigrator(database: coordinator.container.database).currentVersion()) ?? 0
        }
    }
}
