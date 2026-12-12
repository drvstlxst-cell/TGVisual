import SwiftUI
import Combine
import Foundation
import TGVisualCore
import TGVisualData
import TGVisualEngine
import TGVisualTelegram

struct ProfilePresentation: Sendable {
    let displayName: String
    let username: String?
    let bio: String
    let isPremium: Bool
    let level: Int
    let stars: Int
    let accentHex: String
    let displaySource: VisualSourceType
    let realName: String?
    let realUsername: String?
    let realBio: String?
    let realPremium: Bool

    var hasVisualOverride: Bool {
        displaySource == .localOverride || displaySource == .demoObject
    }
}

@MainActor
final class ProfileViewModel: ObservableObject {
    @Published private(set) var presentation: ProfilePresentation?
    @Published private(set) var visualProfile: VisualProfile?
    @Published private(set) var level: VisualLevel?
    @Published private(set) var badges: [VisualBadge] = []
    @Published private(set) var balance: VisualBalance?
    @Published private(set) var gifts: [VisualGift] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private let container: DependencyContainer
    private var didLoad = false

    init(container: DependencyContainer) {
        self.container = container
    }

    func loadIfNeeded() async {
        guard !didLoad else { return }
        didLoad = true
        await load()
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        var real: TelegramUser?
        if case .ready = container.sessionManager.state,
           let userID = container.sessionManager.currentUser?.id {
            real = try? await container.userRepository.fullInfo(id: userID)
        }
        do {
            visualProfile = try await container.visualDataManager.profile()
            level = try await container.visualDataManager.level()
            badges = try await container.visualRepository.badges()
            balance = try await container.visualDataManager.balance()
            gifts = try await container.visualDataManager.gifts()
            presentation = makePresentation(real: real)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func makePresentation(real: TelegramUser?) -> ProfilePresentation {
        let visual = visualProfile
        let name = visual?.displayName.nilIfBlank ?? real?.displayName ?? "Local profile"
        let username = visual?.username?.nilIfBlank ?? real?.username
        let bio = visual?.bio.nilIfBlank ?? real?.bio ?? "No description."
        return ProfilePresentation(
            displayName: name,
            username: username,
            bio: bio,
            isPremium: visual?.showsVisualPremium ?? real?.isPremium ?? false,
            level: level?.level ?? visual?.visualLevel ?? 1,
            stars: balance?.amount ?? visual?.visualStars ?? 0,
            accentHex: visual?.accentHex ?? "#B794FF",
            displaySource: visual?.sourceType ?? (real == nil ? .localUser : .realTelegram),
            realName: real?.displayName,
            realUsername: real?.username,
            realBio: real?.bio,
            realPremium: real?.isPremium ?? false
        )
    }
}

struct ProfileView: View {
    @ObservedObject var coordinator: AppCoordinator
    @Binding var showVisualEditor: Bool
    @StateObject private var viewModel: ProfileViewModel
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var themeManager: ThemeManager
    @State private var showSignOut = false

    init(coordinator: AppCoordinator, showVisualEditor: Binding<Bool>) {
        self.coordinator = coordinator
        self._showVisualEditor = showVisualEditor
        _viewModel = StateObject(wrappedValue: ProfileViewModel(container: coordinator.container))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                if let error = viewModel.errorMessage {
                    TGErrorBanner(error) { Task { await viewModel.load() } }
                }
                profileCard
                stats
                if let presentation = viewModel.presentation, presentation.hasVisualOverride {
                    comparison(presentation)
                }
                studioLinks
                if !appState.isLocalMode {
                    signOutButton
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

    private var profileCard: some View {
        TGCard {
            VStack(spacing: TGSpace.sm) {
                HStack(alignment: .top, spacing: TGSpace.md) {
                    avatar
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 5) {
                            Text(viewModel.presentation?.displayName ?? "Local profile")
                                .font(.system(size: 22 * themeManager.fontScale, weight: .bold, design: .rounded))
                                .foregroundStyle(themeManager.theme.textPrimary)
                                .lineLimit(1)
                            if viewModel.presentation?.isPremium == true {
                                Image(systemName: "star.circle.fill")
                                    .foregroundStyle(themeManager.theme.accent)
                                    .accessibilityLabel("Visual Premium")
                            }
                        }
                        if let username = viewModel.presentation?.username {
                            Text("@\(username)")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(themeManager.theme.textSecondary)
                        }
                        HStack(spacing: 5) {
                            TGSourceBadge(source: viewModel.presentation?.displaySource ?? .localUser)
                            TGPill("Level \(viewModel.presentation?.level ?? 1)")
                        }
                    }
                    Spacer()
                }
                Text(viewModel.presentation?.bio ?? "No description.")
                    .font(.system(size: 14 * themeManager.fontScale, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: TGSpace.sm) {
                    TGButton("Edit display", systemImage: "pencil", variant: .secondary) {
                        showVisualEditor = true
                    }
                    TGButton("Visual Studio", systemImage: "paintpalette", variant: .ghost) {
                        showVisualEditor = true
                    }
                }
                Text("Display changes are local-only and are never sent to Telegram.")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var avatar: some View {
        Group {
            if let mediaID = viewModel.visualProfile?.avatarMediaID {
                LocalMediaView(mediaAssetID: mediaID, fallbackSymbol: "person.crop.circle")
                    .frame(width: TGSize.avatarLarge, height: TGSize.avatarLarge)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(themeManager.theme.accent.opacity(0.5), lineWidth: 2))
            } else {
                TelegramPhotoView(
                    fileID: coordinator.session.currentUser?.profilePhotoFileID,
                    initials: String((viewModel.presentation?.displayName ?? "L").prefix(2)),
                    size: TGSize.avatarLarge,
                    seed: viewModel.presentation?.displayName ?? "local"
                )
            }
        }
    }

    private var stats: some View {
        HStack(spacing: TGSpace.sm) {
            TGStatTile(
                title: "Visual Stars",
                value: "\(viewModel.presentation?.stars ?? 0)",
                symbol: "sparkles",
                tint: themeManager.theme.warning
            )
            TGStatTile(
                title: "Demo gifts",
                value: "\(viewModel.gifts.reduce(0) { $0 + $1.quantity })",
                symbol: "gift.fill",
                tint: themeManager.theme.accent
            )
            TGStatTile(
                title: "Badges",
                value: "\(viewModel.badges.count)",
                symbol: "rosette",
                tint: themeManager.theme.success
            )
        }
    }

    private func comparison(_ presentation: ProfilePresentation) -> some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader("Real vs local", subtitle: "The original Telegram data stays untouched")
            TGCard {
                VStack(spacing: TGSpace.sm) {
                    comparisonRow("Name", real: presentation.realName ?? "Not connected", local: presentation.displayName)
                    Divider().overlay(themeManager.theme.border)
                    comparisonRow("Username", real: presentation.realUsername.map { "@\($0)" } ?? "—", local: presentation.username.map { "@\($0)" } ?? "—")
                    Divider().overlay(themeManager.theme.border)
                    comparisonRow("Premium", real: presentation.realPremium ? "Yes" : "No", local: presentation.isPremium ? "Visual yes" : "No")
                    Divider().overlay(themeManager.theme.border)
                    comparisonRow("Description", real: presentation.realBio ?? "—", local: presentation.bio)
                }
            }
        }
    }

    private func comparisonRow(_ label: String, real: String, local: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
            HStack(alignment: .top, spacing: TGSpace.sm) {
                Text(real)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.right")
                    .font(.system(size: 9))
                    .foregroundStyle(themeManager.theme.textSecondary)
                Text(local)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var studioLinks: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader("Visual Studio", subtitle: "Artwork and demonstration data only")
            VStack(spacing: 0) {
                NavigationLink {
                    GiftsView(coordinator: coordinator)
                } label: {
                    studioRow("Gifts", detail: "Create demonstration gift cards", symbol: "gift.fill")
                }
                studioDivider
                NavigationLink {
                    StarsEditorView(coordinator: coordinator)
                } label: {
                    studioRow("Stars", detail: "Demo balance and transaction history", symbol: "sparkles")
                }
                studioDivider
                NavigationLink {
                    ProfileEditorView(coordinator: coordinator)
                } label: {
                    studioRow("Profile Editor", detail: "Local name, bio, avatar, Premium", symbol: "person.crop.circle.badge.pencil")
                }
                studioDivider
                NavigationLink {
                    DemoStudioView(coordinator: coordinator)
                } label: {
                    studioRow("Demo Studio", detail: "Demonstration chats and profiles", symbol: "rectangle.on.rectangle.angled")
                }
            }
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(themeManager.theme.card))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(themeManager.theme.border.opacity(0.6), lineWidth: 1))
        }
    }

    private var studioDivider: some View {
        Divider().overlay(themeManager.theme.border.opacity(0.5)).padding(.leading, 52)
    }

    private func studioRow(_ title: String, detail: String, symbol: String) -> some View {
        HStack(spacing: TGSpace.sm) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(themeManager.theme.accent)
                .frame(width: 34, height: 34)
                .background(Circle().fill(themeManager.theme.accent.opacity(0.12)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                Text(detail)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(themeManager.theme.textSecondary)
        }
        .padding(.horizontal, TGSpace.sm)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private var signOutButton: some View {
        VStack(spacing: TGSpace.sm) {
            TGButton("Sign out of Telegram", systemImage: "rectangle.portrait.and.arrow.right", variant: .secondary) {
                showSignOut = true
            }
            Text("Signing out does not delete local visual data.")
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
        }
        .confirmationDialog("Sign out of Telegram?", isPresented: $showSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) {
                Task { await coordinator.signOut() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You will need to authorize again to receive real Telegram chats.")
        }
    }
}
