import SwiftUI
import TGVisualConfig
import TGVisualCore

@main
struct TGVisualApp: App {
    @StateObject private var launch = AppLaunchModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if let coordinator = launch.coordinator {
                    RootView(coordinator: coordinator)
                        .environmentObject(coordinator.container)
                        .environmentObject(coordinator.themeManager)
                        .environmentObject(coordinator.appState)
                        .environmentObject(coordinator.session)
                        .environmentObject(coordinator.container.privacyManager)
                } else if let message = launch.errorMessage {
                    LaunchFailureView(message: message) {
                        Task { await launch.start() }
                    }
                } else {
                    LaunchScreen()
                }
            }
            .task {
                await launch.start()
            }
            .onChange(of: scenePhase) { newPhase in
                guard let privacy = launch.coordinator?.container.privacyManager else { return }
                switch newPhase {
                case .active:
                    if privacy.isLocked {
                        privacy.setObscured(true)
                    } else {
                        privacy.setObscured(false)
                    }
                case .inactive, .background:
                    privacy.setObscured(true)
                    privacy.lockIfNeeded()
                @unknown default:
                    break
                }
            }
        }
    }
}

@MainActor
final class AppLaunchModel: ObservableObject {
    @Published private(set) var coordinator: AppCoordinator?
    @Published private(set) var errorMessage: String?
    @Published private(set) var isLoading = false

    func start() async {
        guard coordinator == nil, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let container = try DependencyContainer()
            let coordinator = AppCoordinator(container: container)
            await coordinator.bootstrap()
            self.coordinator = coordinator
            errorMessage = nil
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

struct LaunchScreen: View {
    private let theme = AppTheme.darkPurple

    var body: some View {
        ZStack {
            theme.gradient.ignoresSafeArea()
            VStack(spacing: TGSpace.lg) {
                ZStack {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(theme.accent.opacity(0.16))
                        .frame(width: 96, height: 96)
                    Image(systemName: "sparkles.rectangle.stack")
                        .font(.system(size: 38, weight: .semibold))
                        .foregroundStyle(theme.accent)
                }
                VStack(spacing: 6) {
                    Text(AppConfig.current.productName)
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .tracking(1.5)
                    Text("Your Telegram. Your visual layer.")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(theme.textSecondary)
                }
                ProgressView()
                    .tint(theme.accent)
                    .padding(.top, TGSpace.sm)
            }
            .foregroundStyle(theme.textPrimary)
        }
    }
}

struct LaunchFailureView: View {
    let message: String
    let retry: () -> Void
    private let theme = AppTheme.darkPurple

    var body: some View {
        ZStack {
            theme.gradient.ignoresSafeArea()
            VStack(spacing: TGSpace.md) {
                Image(systemName: "exclamationmark.octagon.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(theme.danger)
                Text("\(AppConfig.current.productName) could not start")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                Text(message)
                    .font(.system(size: 14, design: .rounded))
                    .foregroundStyle(theme.textSecondary)
                    .multilineTextAlignment(.center)
                Button("Retry", action: retry)
                    .buttonStyle(.borderedProminent)
                    .tint(theme.button)
            }
            .padding(TGSpace.lg)
            .foregroundStyle(theme.textPrimary)
        }
    }
}
