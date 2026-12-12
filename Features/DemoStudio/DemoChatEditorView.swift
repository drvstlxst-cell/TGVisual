import SwiftUI
import Combine
import Foundation
import TGVisualCore
import TGVisualData
import TGVisualEngine

@MainActor
final class DemoChatEditorViewModel: ObservableObject {
    @Published var chat: DemoChat
    @Published private(set) var messages: [DemoMessage] = []
    @Published private(set) var avatarAsset: MediaAsset?
    @Published private(set) var isSaving = false
    @Published var errorMessage: String?

    private let container: DependencyContainer
    private var didLoad = false

    init(chat: DemoChat, container: DependencyContainer) {
        self.chat = chat
        self.container = container
    }

    func loadIfNeeded() async {
        guard !didLoad else { return }
        didLoad = true
        await load()
    }

    func load() async {
        do {
            messages = try await container.visualDataManager.demoMessages(chatID: chat.id)
            if let id = chat.avatarMediaID {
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
            chat.avatarMediaID = asset.id
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func save() async -> Bool {
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await container.visualDataManager.saveDemoChat(chat)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteMessage(_ message: DemoMessage) async {
        do {
            try await container.visualDataManager.deleteDemoMessage(id: message.id)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteChat() async -> Bool {
        do {
            try await container.visualDataManager.deleteDemoChat(id: chat.id)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

struct DemoChatEditorView: View {
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: DemoChatEditorViewModel
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.dismiss) private var dismiss
    @State private var showAvatarImporter = false
    @State private var editingMessage: DemoMessage?
    @State private var creatingMessage = false
    @State private var showDeleteChat = false

    init(chat: DemoChat, coordinator: AppCoordinator) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: DemoChatEditorViewModel(chat: chat, container: coordinator.container))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                TGDisclosureBanner(
                    "Editing this scene changes only local demonstration data. It never edits a Telegram chat.",
                    symbol: "rectangle.on.rectangle.angled",
                    tint: themeManager.theme.warning
                )
                if let error = viewModel.errorMessage {
                    TGErrorBanner(error)
                }
                details
                messages
                TGButton("Delete demo chat", systemImage: "trash", variant: .destructive) {
                    showDeleteChat = true
                }
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle("Edit demo chat")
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
        .fileImporter(isPresented: $showAvatarImporter, allowedContentTypes: [.image], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                Task { await viewModel.importAvatar(from: url) }
            }
        }
        .sheet(item: $editingMessage, onDismiss: { Task { await viewModel.load() } }) { message in
            NavigationStack {
                DemoMessageEditorView(coordinator: coordinator, chat: viewModel.chat, message: message)
            }
            .environmentObject(themeManager)
            .environmentObject(coordinator.container)
        }
        .sheet(isPresented: $creatingMessage, onDismiss: { Task { await viewModel.load() } }) {
            NavigationStack {
                DemoMessageEditorView(coordinator: coordinator, chat: viewModel.chat, message: nil)
            }
            .environmentObject(themeManager)
            .environmentObject(coordinator.container)
        }
        .confirmationDialog("Delete this demo chat?", isPresented: $showDeleteChat, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task {
                    if await viewModel.deleteChat() { dismiss() }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every local demo message in this chat is removed. Telegram is not affected.")
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader("Scene")
            HStack(spacing: TGSpace.sm) {
                if let avatarID = viewModel.chat.avatarMediaID {
                    LocalMediaView(mediaAssetID: avatarID, fallbackSymbol: "person.crop.circle")
                        .frame(width: 54, height: 54)
                        .clipShape(Circle())
                } else {
                    TGAvatar(initials: String(viewModel.chat.title.prefix(2)), size: 54, seed: viewModel.chat.id.uuidString, showsDemoRing: true)
                }
                Button("Choose avatar") { showAvatarImporter = true }
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(themeManager.theme.accent)
                Spacer()
                TGDemoBadge()
            }
            TGInputField("Chat title", text: $viewModel.chat.title, prompt: "Demo chat")
            TGInputField("Participant name", text: $viewModel.chat.participantName, prompt: "Demo Person")
            TGInputField("Participant username", text: $viewModel.chat.participantUsername, prompt: "@demo_person")
            Toggle("Group chat", isOn: $viewModel.chat.isGroup)
                .tint(themeManager.theme.accent)
            Toggle("Channel", isOn: $viewModel.chat.isChannel)
                .tint(themeManager.theme.accent)
        }
    }

    private var messages: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            HStack {
                TGSectionHeader("Messages", subtitle: "\(viewModel.messages.count) demonstration messages")
                Button {
                    creatingMessage = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(themeManager.theme.buttonText)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(themeManager.theme.button))
                }
                .accessibilityLabel("Add demo message")
            }
            if viewModel.messages.isEmpty {
                Text("No messages. Add one to build the scene.")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(viewModel.messages) { message in
                        Button {
                            editingMessage = message
                        } label: {
                            HStack(alignment: .top, spacing: TGSpace.sm) {
                                Image(systemName: message.isOutgoing ? "arrow.up.right" : "arrow.down.left")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(themeManager.theme.accent)
                                    .frame(width: 24, height: 24)
                                    .background(Circle().fill(themeManager.theme.accent.opacity(0.12)))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(message.text.isEmpty ? message.attachmentKind.label : message.text)
                                        .font(.system(size: 12, design: .rounded))
                                        .foregroundStyle(themeManager.theme.textPrimary)
                                        .lineLimit(2)
                                    Text("\(message.senderName) · \(message.sentAt.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.system(size: 9, design: .rounded))
                                        .foregroundStyle(themeManager.theme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9))
                                    .foregroundStyle(themeManager.theme.textSecondary)
                            }
                            .padding(.horizontal, TGSpace.sm)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                Task { await viewModel.deleteMessage(message) }
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(themeManager.theme.card))
            }
        }
    }
}

@MainActor
final class DemoMessageEditorViewModel: ObservableObject {
    @Published var message: DemoMessage
    @Published private(set) var mediaAsset: MediaAsset?
    @Published private(set) var isSaving = false
    @Published var errorMessage: String?

    private let container: DependencyContainer
    let isNew: Bool

    init(container: DependencyContainer, chat: DemoChat, message: DemoMessage?) {
        self.container = container
        self.isNew = message == nil
        self.message = message ?? DemoMessage(
            chatID: chat.id,
            isOutgoing: false,
            senderName: chat.participantName,
            text: "",
            sentAt: Date(),
            attachmentKind: .none
        )
        if let id = self.message.attachmentMediaID {
            self.mediaAsset = try? container.mediaAssets.asset(id: id)
        }
    }

    func importMedia(from url: URL) async {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let asset = try await container.visualDataManager.importMedia(at: url)
            mediaAsset = asset
            message.attachmentMediaID = asset.id
            message.attachmentKind = asset.kind
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func removeMedia() {
        mediaAsset = nil
        message.attachmentMediaID = nil
        message.attachmentKind = .none
    }

    func save() async -> Bool {
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await container.visualDataManager.saveDemoMessage(message)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

struct DemoMessageEditorView: View {
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: DemoMessageEditorViewModel
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.dismiss) private var dismiss
    @State private var showImporter = false

    init(coordinator: AppCoordinator, chat: DemoChat, message: DemoMessage?) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: DemoMessageEditorViewModel(
            container: coordinator.container,
            chat: chat,
            message: message
        ))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                TGDisclosureBanner(
                    "This message belongs to a local demonstration scene. It cannot be sent to Telegram.",
                    symbol: "exclamationmark.triangle.fill",
                    tint: themeManager.theme.warning
                )
                if let error = viewModel.errorMessage {
                    TGErrorBanner(error)
                }
                TGInputField("Text", text: $viewModel.message.text, prompt: "Demonstration message")
                TGInputField("Sender name", text: $viewModel.message.senderName, prompt: "Demo Person")
                Toggle("Outgoing (right side)", isOn: $viewModel.message.isOutgoing)
                    .tint(themeManager.theme.accent)
                DatePicker("Time", selection: $viewModel.message.sentAt, displayedComponents: [.date, .hourAndMinute])
                    .font(.system(size: 13, design: .rounded))
                HStack {
                    Text("Attachment")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(themeManager.theme.textSecondary)
                    Spacer()
                    Picker("Attachment", selection: $viewModel.message.attachmentKind) {
                        ForEach(AttachmentKind.allCases) { kind in
                            Text(kind.label).tag(kind)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(themeManager.theme.accent)
                }
                HStack(spacing: TGSpace.sm) {
                    Button {
                        showImporter = true
                    } label: {
                        Label("Import media", systemImage: "photo.badge.plus")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: TGSize.minimumTapTarget)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(themeManager.theme.card))
                    }
                    .foregroundStyle(themeManager.theme.accent)
                    if viewModel.mediaAsset != nil {
                        Button {
                            viewModel.removeMedia()
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(themeManager.theme.danger)
                                .frame(width: TGSize.minimumTapTarget, height: TGSize.minimumTapTarget)
                                .background(Circle().fill(themeManager.theme.danger.opacity(0.12)))
                        }
                    }
                }
                if let asset = viewModel.mediaAsset {
                    LocalMediaView(mediaAssetID: asset.id, fallbackSymbol: "photo")
                        .frame(height: 150)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                TGDemoBadge()
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle(viewModel.isNew ? "New demo message" : "Edit demo message")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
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
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.image, .movie], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                Task { await viewModel.importMedia(from: url) }
            }
        }
    }
}
