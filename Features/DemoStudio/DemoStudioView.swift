import SwiftUI
import Combine
import Foundation
import TGVisualCore
import TGVisualData
import TGVisualEngine

@MainActor
final class DemoStudioViewModel: ObservableObject {
    @Published private(set) var profiles: [DemoProfile] = []
    @Published private(set) var chats: [DemoChat] = []
    @Published private(set) var messageCounts: [UUID: Int] = [:]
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
        do {
            profiles = try await container.visualDataManager.demoProfiles()
            chats = try await container.visualDataManager.demoChats()
            var counts: [UUID: Int] = [:]
            for chat in chats {
                counts[chat.id] = try await container.visualDataManager.demoMessages(chatID: chat.id).count
            }
            messageCounts = counts
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createStarterSet() async {
        do {
            let provider = container.demoDataProvider
            let accountID = container.activeAccount.id
            let profile = provider.starterProfile(accountID: accountID)
            _ = try await container.visualDataManager.saveDemoProfile(profile)
            let chat = provider.starterChat(accountID: accountID)
            let savedChat = try await container.visualDataManager.saveDemoChat(chat)
            for message in provider.starterMessages(chatID: savedChat.id) {
                _ = try await container.visualDataManager.saveDemoMessage(message)
            }
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createChat(title: String) async -> DemoChat? {
        do {
            let chat = DemoChat(
                accountID: container.activeAccount.id,
                title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                participantName: "Demo Person",
                participantUsername: "@demo_person"
            )
            let saved = try await container.visualDataManager.saveDemoChat(chat)
            await load()
            return saved
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func deleteChat(_ chat: DemoChat) async {
        do {
            try await container.visualDataManager.deleteDemoChat(id: chat.id)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteProfile(_ profile: DemoProfile) async {
        do {
            try await container.visualDataManager.deleteDemoProfile(id: profile.id)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct DemoStudioView: View {
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: DemoStudioViewModel
    @EnvironmentObject private var themeManager: ThemeManager
    @State private var showingNewChat = false
    @State private var newChatTitle = ""
    @State private var editingProfile: DemoProfile?
    @State private var showingNewProfile = false

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: DemoStudioViewModel(container: coordinator.container))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                header
                TGDisclosureBanner(
                    "Demo Studio creates fictitious local conversations. Nothing here is sent to Telegram, and exported previews permanently include a DEMO watermark.",
                    symbol: "rectangle.on.rectangle.angled",
                    tint: themeManager.theme.warning
                )
                if let error = viewModel.errorMessage {
                    TGErrorBanner(error) { Task { await viewModel.load() } }
                }
                profilesSection
                chatsSection
                if viewModel.chats.isEmpty && viewModel.profiles.isEmpty {
                    TGEmptyState(
                        symbol: "sparkles",
                        title: "Build a demonstration scene",
                        message: "Create a demo profile and conversation, then export a watermarked preview.",
                        actionTitle: "Create starter set"
                    ) {
                        Task { await viewModel.createStarterSet() }
                    }
                }
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle("Demo Studio")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button {
                        Task { await viewModel.createStarterSet() }
                    } label: {
                        Label("Create starter set", systemImage: "wand.and.stars")
                    }
                    Button {
                        showingNewChat = true
                    } label: {
                        Label("New demo chat", systemImage: "bubble.left.badge.plus")
                    }
                    Button {
                        showingNewProfile = true
                    } label: {
                        Label("New demo profile", systemImage: "person.crop.circle.badge.plus")
                    }
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .task { await viewModel.loadIfNeeded() }
        .alert("New demo chat", isPresented: $showingNewChat) {
            TextField("Chat title", text: $newChatTitle)
            Button("Create") {
                let title = newChatTitle
                newChatTitle = ""
                Task {
                    if let chat = await viewModel.createChat(title: title) {
                        // The list is refreshed by createChat; navigation is intentionally
                        // explicit so users see the DEMO badge before entering.
                        _ = chat
                    }
                }
            }
            Button("Cancel", role: .cancel) { newChatTitle = "" }
        }
        .sheet(item: $editingProfile, onDismiss: { Task { await viewModel.load() } }) { profile in
            NavigationStack {
                DemoProfileEditorView(coordinator: coordinator, profile: profile)
            }
            .environmentObject(themeManager)
            .environmentObject(coordinator.container)
        }
        .sheet(isPresented: $showingNewProfile, onDismiss: { Task { await viewModel.load() } }) {
            NavigationStack {
                DemoProfileEditorView(coordinator: coordinator, profile: nil)
            }
            .environmentObject(themeManager)
            .environmentObject(coordinator.container)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            HStack {
                Text("Demo Studio")
                    .font(.system(size: 28 * themeManager.fontScale, weight: .bold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                TGDemoBadge()
                Spacer()
            }
            Text("Fictitious profiles, chats and messages — entirely local.")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
            if viewModel.profiles.isEmpty {
                TGButton("Create starter demo", systemImage: "wand.and.stars", variant: .secondary) {
                    Task { await viewModel.createStarterSet() }
                }
            }
        }
    }

    @ViewBuilder
    private var profilesSection: some View {
        if !viewModel.profiles.isEmpty {
            VStack(alignment: .leading, spacing: TGSpace.sm) {
                TGSectionHeader("Demo profiles", subtitle: "Local fictional identities")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: TGSpace.sm) {
                        ForEach(viewModel.profiles) { profile in
                            Button {
                                editingProfile = profile
                            } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    TGAvatar(initials: String(profile.displayName.prefix(2)), size: 38, seed: profile.id.uuidString, showsDemoRing: true)
                                    Spacer()
                                    TGDemoBadge(compact: true)
                                }
                                Text(profile.displayName)
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundStyle(themeManager.theme.textPrimary)
                                    .lineLimit(1)
                                Text(profile.username)
                                    .font(.system(size: 10, design: .rounded))
                                    .foregroundStyle(themeManager.theme.textSecondary)
                                    .lineLimit(1)
                            }
                            .padding(TGSpace.sm)
                            .frame(width: 160, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(themeManager.theme.card))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(hex: "#D64545").opacity(0.35), lineWidth: 1))
                            .contextMenu {
                                Button(role: .destructive) {
                                    Task { await viewModel.deleteProfile(profile) }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            }
                            .buttonStyle(TGPressButtonStyle())
                        }
                    }
                }
            }
        }
    }

    private var chatsSection: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader("Demo chats", subtitle: "Tap to preview and export")
            if viewModel.chats.isEmpty {
                TGCard {
                    Text("No demo chats yet. Create one to start a fictitious conversation.")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(themeManager.theme.textSecondary)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(viewModel.chats) { chat in
                        NavigationLink {
                            DemoChatPreviewView(chat: chat, coordinator: coordinator)
                        } label: {
                            HStack(spacing: TGSpace.sm) {
                                TGAvatar(
                                    initials: String(chat.title.prefix(2)),
                                    size: TGSize.avatarMedium,
                                    seed: chat.id.uuidString,
                                    showsDemoRing: true
                                )
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 5) {
                                        Text(chat.title)
                                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                                            .foregroundStyle(themeManager.theme.textPrimary)
                                        TGDemoBadge(compact: true)
                                    }
                                    Text("\(viewModel.messageCounts[chat.id] ?? 0) messages · \(chat.participantName)")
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
                        }
                        .buttonStyle(TGPressButtonStyle())
                        .contextMenu {
                            Button(role: .destructive) {
                                Task { await viewModel.deleteChat(chat) }
                            } label: {
                                Label("Delete demo chat", systemImage: "trash")
                            }
                        }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(themeManager.theme.card))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color(hex: "#D64545").opacity(0.35), lineWidth: 1))
            }
        }
    }
}
