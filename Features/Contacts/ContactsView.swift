import SwiftUI
import Combine
import Foundation
import TGVisualCore
import TGVisualTelegram

@MainActor
final class ContactsViewModel: ObservableObject {
    @Published private(set) var users: [TelegramUser] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published var searchText = ""

    private let container: DependencyContainer
    private var didLoad = false

    init(container: DependencyContainer) {
        self.container = container
    }

    var filtered: [TelegramUser] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return users }
        return users.filter {
            $0.displayName.localizedCaseInsensitiveContains(query)
                || ($0.username?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    func loadIfNeeded() async {
        guard !didLoad else { return }
        didLoad = true
        await load()
    }

    func load() async {
        guard case .ready = container.sessionManager.state else {
            errorMessage = nil
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            users = try await container.userRepository.contacts()
            errorMessage = nil
        } catch {
            errorMessage = TelegramErrorMapper.userMessage(for: error)
        }
    }
}

struct ContactsView: View {
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: ContactsViewModel
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var themeManager: ThemeManager

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: ContactsViewModel(container: coordinator.container))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: TGSpace.md) {
                header
                TGSearchField(text: $viewModel.searchText, prompt: "Search contacts")
                if let error = viewModel.errorMessage {
                    TGErrorBanner(error) { Task { await viewModel.load() } }
                }
                if viewModel.isLoading {
                    TGLoadingState("Loading contacts…")
                } else if !viewModel.filtered.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(viewModel.filtered) { user in
                            contactRow(user)
                            if user.id != viewModel.filtered.last?.id {
                                Divider().overlay(themeManager.theme.border.opacity(0.5)).padding(.leading, 64)
                            }
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(themeManager.theme.card))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(themeManager.theme.border.opacity(0.6), lineWidth: 1))
                } else {
                    TGEmptyState(
                        symbol: "person.2",
                        title: appState.isLocalMode ? "Telegram is not connected" : "No contacts",
                        message: appState.isLocalMode
                            ? "Connect Telegram to load your real contact list. Contacts are never uploaded anywhere else."
                            : "Telegram returned no contacts for this account.",
                        actionTitle: appState.isLocalMode ? "Connect Telegram" : nil
                    ) {
                        Task { await coordinator.startTelegram() }
                    }
                }
            }
            .tgScreenPadding()
            .padding(.top, TGSpace.sm)
            .padding(.bottom, TGSpace.xxl)
        }
        .tgHideScrollBackground()
        .toolbar(.hidden, for: .navigationBar)
        .task { await viewModel.loadIfNeeded() }
        .refreshable { await viewModel.load() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Contacts")
                .font(.system(size: 32 * themeManager.fontScale, weight: .bold, design: .rounded))
                .foregroundStyle(themeManager.theme.textPrimary)
            Text("Real Telegram contacts. Display overrides never change them.")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
        }
    }

    private func contactRow(_ user: TelegramUser) -> some View {
        HStack(spacing: TGSpace.sm) {
            TelegramPhotoView(
                fileID: user.profilePhotoFileID,
                initials: user.initials,
                size: TGSize.avatarMedium,
                seed: String(user.id)
            )
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(user.displayName)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(themeManager.theme.textPrimary)
                    if user.isPremium {
                        Image(systemName: "star.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(themeManager.theme.accent)
                            .accessibilityLabel("Telegram Premium")
                    }
                }
                Text(user.username.map { "@\($0)" } ?? "No username")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
            }
            Spacer()
            if let phone = user.phoneNumber {
                Text(TelegramAuthorization.redactedPhone(phone))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(themeManager.theme.textSecondary)
            }
        }
        .padding(.horizontal, TGSpace.sm)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
