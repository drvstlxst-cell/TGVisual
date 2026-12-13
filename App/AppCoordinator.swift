import Combine
import Foundation
import TGVisualConfig
import TGVisualCore
import TGVisualData
import TGVisualEngine
import TGVisualSecurity
import TGVisualTelegram

@MainActor
public final class AppCoordinator: ObservableObject {
    public let container: DependencyContainer
    public let appState: AppState
    public let themeManager: ThemeManager
    public let session: TelegramSessionManager

    @Published public private(set) var isBootstrapped = false
    @Published public private(set) var configurationError: String?

    private var telegramStarted = false
    private var didWireSession = false

    public init(container: DependencyContainer) {
        self.container = container
        self.appState = AppState()
        self.themeManager = container.themeManager
        self.session = container.sessionManager
    }

    public func bootstrap() async {
        guard !isBootstrapped else { return }
        appState.showLaunch("Loading themes and local data…")
        await themeManager.bootstrap()
        do {
            try await container.visualDataManager.bootstrap()
        } catch {
            AppLogger.shared.error(.visualEngine, error, context: "Bootstrap visual history")
        }
        wireSession()

        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-UITestOnboarding") {
            try? container.settings.set("false", for: AppSettingKey.hasCompletedOnboarding)
            try? container.settings.set("false", for: AppSettingKey.localModeEnabled)
            appState.showOnboarding()
            isBootstrapped = true
            return
        }
        if arguments.contains("-UITestLocalMode") {
            markOnboardingComplete()
            try? container.settings.set("true", for: AppSettingKey.localModeEnabled)
            appState.showLocalMode(reason: nil)
            isBootstrapped = true
            return
        }
        #endif

        let onboardingComplete = flag(AppSettingKey.hasCompletedOnboarding)
        let localMode = flag(AppSettingKey.localModeEnabled)
        if !onboardingComplete {
            appState.showOnboarding()
        } else if localMode {
            appState.showLocalMode(reason: "Local mode is active. Telegram is not connected.")
        } else if TDLibBuildInfo.isLinked && container.hasTelegramCredentials {
            await startTelegram()
        } else {
            appState.showLocalMode(
                reason: TDLibBuildInfo.isLinked
                    ? "Telegram credentials are not configured. Add them in Config/Local.xcconfig."
                    : TDLibBuildInfo.statusMessage
            )
        }
        isBootstrapped = true
    }

    public func completeOnboarding() {
        markOnboardingComplete()
        if container.hasTelegramCredentials {
            Task { await startTelegram() }
        } else {
            enterLocalMode(reason: "Telegram API credentials are not configured. Visual Studio and Demo Studio remain available.")
        }
    }

    public func saveTelegramAPICredentials(apiID: String, apiHash: String) throws {
        let trimmedID = apiID.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedHash = apiHash.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let numericID = Int(trimmedID), numericID > 0 else {
            throw AppError.configuration("Telegram api_id must be a positive number.")
        }
        let credentials = try TelegramAPICredentials(apiID: numericID, apiHash: trimmedHash)
        try container.keychain.setString(String(credentials.apiID), for: KeychainKey.telegramAPIIDOverride)
        try container.keychain.setString(credentials.apiHash, for: KeychainKey.telegramAPIHashOverride)
        configurationError = nil
    }

    public func enterLocalMode(reason: String? = nil) {
        markOnboardingComplete()
        try? container.settings.set("true", for: AppSettingKey.localModeEnabled)
        appState.showLocalMode(reason: reason)
    }

    public func startTelegram() async {
        guard !telegramStarted else {
            if session.state.isAuthenticated {
                appState.showReady()
            } else {
                appState.showAuthorization()
            }
            return
        }
        configurationError = nil
        do {
            let configuration = try TDLibEnvironment.makeConfiguration(
                config: container.config,
                keychain: container.keychain
            )
            try container.settings.set("false", for: AppSettingKey.localModeEnabled)
            markOnboardingComplete()
            appState.showAuthorization()
            telegramStarted = true
            await session.start(configuration: configuration)
            if case .unavailable(let message) = session.state {
                telegramStarted = false
                configurationError = message
                appState.showLocalMode(reason: message)
            }
        } catch {
            telegramStarted = false
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            configurationError = message
            if appState.isLocalMode {
                appState.showLocalMode(reason: message)
            } else {
                appState.showOnboarding()
                appState.banner = message
            }
        }
    }

    public func signOut() async {
        await session.logout()
        await session.reset()
        telegramStarted = false
        try? container.settings.set("false", for: AppSettingKey.localModeEnabled)
        await container.chatRepository.clearCache()
        appState.showAuthorization()
    }

    public func handleSignedOut() {
        appState.showAuthorization()
    }

    public func handleAuthorized(_ user: TelegramUser) async {
        do {
            _ = try await container.upsertTelegramAccount(from: user)
            try container.settings.set("false", for: AppSettingKey.localModeEnabled)
            markOnboardingComplete()
            await themeManager.bootstrap()
            appState.showReady()
        } catch {
            appState.showFailure("Signed in to Telegram, but local account setup failed: \(error.localizedDescription)")
        }
    }

    public func shutdown() async {
        await container.shutdown()
    }

    private func wireSession() {
        guard !didWireSession else { return }
        didWireSession = true
        session.onAuthorized = { [weak self] user in
            Task { @MainActor in
                await self?.handleAuthorized(user)
            }
        }
        session.onSignedOut = { [weak self] in
            Task { @MainActor in
                self?.handleSignedOut()
            }
        }
    }

    private func markOnboardingComplete() {
        try? container.settings.set("true", for: AppSettingKey.hasCompletedOnboarding)
    }

    private func flag(_ key: String) -> Bool {
        guard let value = try? container.settings.value(for: key) else { return false }
        return value == "true"
    }
}
