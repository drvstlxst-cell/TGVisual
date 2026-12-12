import SwiftUI
import Combine
import Foundation
import TGVisualCore
import TGVisualData
import TGVisualEngine
import TGVisualTelegram

@MainActor
final class ProfileEditorViewModel: ObservableObject {
    @Published var profile: VisualProfile
    @Published var level: VisualLevel
    @Published private(set) var badges: [VisualBadge] = []
    @Published private(set) var balance: VisualBalance?
    @Published private(set) var avatarAsset: MediaAsset?
    @Published private(set) var isSaving = false
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published var newBadgeLabel = ""
    @Published private(set) var didSave = false

    private let container: DependencyContainer
    private var didLoad = false

    init(container: DependencyContainer) {
        self.container = container
        let accountID = container.activeAccount.id
        self.profile = VisualProfile(accountID: accountID, displayName: "Local profile")
        self.level = VisualLevel(accountID: accountID)
    }

    func loadIfNeeded() async {
        guard !didLoad else { return }
        didLoad = true
        await load()
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            if let existing = try await container.visualDataManager.profile() {
                profile = existing
            } else {
                let real = container.sessionManager.currentUser
                profile = VisualProfile(
                    accountID: container.activeAccount.id,
                    displayName: real?.displayName ?? "Local profile",
                    bio: real?.bio ?? "",
                    username: real?.username,
                    accentHex: "#B794FF"
                )
            }
            if let existingLevel = try await container.visualDataManager.level() {
                level = existingLevel
            } else {
                level = VisualLevel(accountID: container.activeAccount.id)
            }
            badges = try await container.visualRepository.badges()
            balance = try await container.visualDataManager.balance()
            if let id = profile.avatarMediaID {
                avatarAsset = try? container.mediaAssets.asset(id: id)
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func importAvatar(from url: URL) async {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let asset = try await container.visualDataManager.importMedia(at: url)
            avatarAsset = asset
            profile.avatarMediaID = asset.id
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func removeAvatar() {
        avatarAsset = nil
        profile.avatarMediaID = nil
    }

    func addBadge() async {
        let label = newBadgeLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty else { return }
        do {
            let badge = VisualBadge(
                accountID: container.activeAccount.id,
                label: label,
                symbol: "rosette",
                colorHex: profile.accentHex,
                sortOrder: badges.count
            )
            _ = try await container.visualDataManager.saveBadge(badge)
            badges = try await container.visualRepository.badges()
            newBadgeLabel = ""
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteBadge(_ badge: VisualBadge) async {
        do {
            try await container.visualDataManager.deleteBadge(badge)
            badges = try await container.visualRepository.badges()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func save() async -> Bool {
        isSaving = true
        defer { isSaving = false }
        do {
            profile.sourceType = .localOverride
            profile.visualLevel = level.level
            profile.visualStars = balance?.amount ?? 0
            _ = try await container.visualDataManager.saveProfile(profile)
            level.sourceType = .demoObject
            _ = try await container.visualDataManager.saveLevel(level)
            didSave = true
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

struct ProfileEditorView: View {
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: ProfileEditorViewModel
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.dismiss) private var dismiss
    @State private var showImporter = false

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: ProfileEditorViewModel(container: coordinator.container))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                preview
                TGDisclosureBanner(
                    "Only the display layer is edited. TG VISUAL does not change your name, bio, avatar, Premium status or level in Telegram.",
                    symbol: "person.crop.circle.badge.exclamationmark",
                    tint: themeManager.theme.warning
                )
                if let error = viewModel.errorMessage {
                    TGErrorBanner(error)
                }
                identity
                decoration
                badgesSection
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle("Profile Editor")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    Task {
                        if await viewModel.save() { dismiss() }
                    }
                }
                .disabled(viewModel.isSaving)
            }
        }
        .task { await viewModel.loadIfNeeded() }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.image], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    Task { await viewModel.importAvatar(from: url) }
                }
            case .failure(let error):
                viewModel.errorMessage = error.localizedDescription
            }
        }
    }

    private var preview: some View {
        TGCard {
            HStack(spacing: TGSpace.md) {
                ZStack(alignment: .bottomTrailing) {
                    if let assetID = viewModel.profile.avatarMediaID {
                        LocalMediaView(mediaAssetID: assetID, fallbackSymbol: "person.crop.circle")
                            .frame(width: 76, height: 76)
                            .clipShape(Circle())
                    } else {
                        TGAvatar(
                            initials: String(viewModel.profile.displayName.prefix(2)),
                            size: 76,
                            seed: viewModel.profile.displayName
                        )
                    }
                    if viewModel.profile.showsVisualPremium {
                        Image(systemName: "star.circle.fill")
                            .font(.system(size: 19))
                            .foregroundStyle(themeManager.theme.accent)
                            .background(Circle().fill(themeManager.theme.card))
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.profile.displayName.isEmpty ? "Local profile" : viewModel.profile.displayName)
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                    Text(viewModel.profile.username.map { "@\($0)" } ?? "no username")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(themeManager.theme.textSecondary)
                    HStack(spacing: 5) {
                        TGPill("Level \(viewModel.level.level)")
                        TGSourceBadge(source: .localOverride)
                    }
                }
                Spacer()
            }
        }
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader("Local identity")
            TGInputField("Display name", text: $viewModel.profile.displayName, prompt: "Name")
            TGInputField("Username", text: Binding(
                get: { viewModel.profile.username ?? "" },
                set: { viewModel.profile.username = $0.nilIfBlank }
            ), prompt: "username")
            TGInputField("Bio", text: $viewModel.profile.bio, prompt: "Local description")
            HStack(spacing: TGSpace.sm) {
                Button {
                    showImporter = true
                } label: {
                    Label("Avatar", systemImage: "photo.badge.plus")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: TGSize.minimumTapTarget)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(themeManager.theme.card))
                }
                .foregroundStyle(themeManager.theme.accent)
                if viewModel.avatarAsset != nil {
                    Button {
                        viewModel.removeAvatar()
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(themeManager.theme.danger)
                            .frame(width: TGSize.minimumTapTarget, height: TGSize.minimumTapTarget)
                            .background(Circle().fill(themeManager.theme.danger.opacity(0.12)))
                    }
                }
            }
        }
    }

    private var decoration: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader("Visual decoration")
            TGCard {
                VStack(spacing: TGSpace.sm) {
                    Toggle(isOn: $viewModel.profile.showsVisualPremium) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Visual Premium")
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                            Text("Display-only badge. Not a Telegram subscription.")
                                .font(.system(size: 10, design: .rounded))
                                .foregroundStyle(themeManager.theme.textSecondary)
                        }
                    }
                    .tint(themeManager.theme.accent)
                    Divider().overlay(themeManager.theme.border)
                    HStack {
                        Text("Level")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                        Spacer()
                        Stepper(value: $viewModel.level.level, in: 1...999) {
                            Text("\(viewModel.level.level)")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                        }
                        .tint(themeManager.theme.accent)
                    }
                    TGInputField("Level title", text: $viewModel.level.title, prompt: "Explorer")
                    HStack {
                        Text("Progress \(Int(viewModel.level.progress * 100))%")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(themeManager.theme.textSecondary)
                        Slider(value: $viewModel.level.progress, in: 0...1)
                            .tint(themeManager.theme.accent)
                    }
                    if let balance = viewModel.balance {
                        TGInfoRow("Visual Stars", value: "\(balance.amount)", monospaced: true)
                    }
                    TGDisclosureBanner("Visual Stars are demonstration values managed in the Stars Editor.", symbol: "sparkles")
                }
            }
        }
    }

    private var badgesSection: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader("Badges", subtitle: "Local decorations only")
            HStack(spacing: TGSpace.xs) {
                TextField("Badge label", text: $viewModel.newBadgeLabel)
                    .font(.system(size: 13, design: .rounded))
                    .padding(.horizontal, TGSpace.sm)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(themeManager.theme.card))
                Button {
                    Task { await viewModel.addBadge() }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(themeManager.theme.buttonText)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(themeManager.theme.button))
                }
                .disabled(viewModel.newBadgeLabel.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if viewModel.badges.isEmpty {
                Text("No local badges yet.")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
            } else {
                ForEach(viewModel.badges) { badge in
                    HStack(spacing: TGSpace.sm) {
                        Image(systemName: badge.symbol)
                            .foregroundStyle(Color(hex: badge.colorHex))
                            .frame(width: 28)
                        Text(badge.label)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(themeManager.theme.textPrimary)
                        Spacer()
                        TGDemoBadge(compact: true)
                        Button(role: .destructive) {
                            Task { await viewModel.deleteBadge(badge) }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 12))
                                .foregroundStyle(themeManager.theme.textSecondary)
                        }
                    }
                    .padding(.horizontal, TGSpace.sm)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(themeManager.theme.card))
                }
            }
        }
    }
}
