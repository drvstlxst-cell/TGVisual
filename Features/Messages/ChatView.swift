import SwiftUI
import UIKit
import TGVisualCore
import TGVisualTelegram

struct ChatView: View {
    let chat: TelegramChat
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: MessageListViewModel
    @EnvironmentObject private var session: TelegramSessionManager
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var appState: AppState
    @FocusState private var composerFocused: Bool
    @State private var showArchiveOptions = false
    @State private var showDeleteConfirm = false

    init(chat: TelegramChat, coordinator: AppCoordinator) {
        self.chat = chat
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: MessageListViewModel(chat: chat, container: coordinator.container))
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 6) {
                    if chat.hasProtectedContent || chat.kind == .secret {
                        TGDisclosureBanner(
                            chat.kind == .secret
                                ? "Secret chat. Content cannot be archived by TG VISUAL."
                                : "This chat has protected content. Archiving is disabled by Telegram.",
                            symbol: "lock.shield.fill",
                            tint: themeManager.theme.warning
                        )
                        .padding(.bottom, TGSpace.sm)
                    }
                    if viewModel.messages.isEmpty && !viewModel.isLoading {
                        TGEmptyState(
                            symbol: "bubble.left.and.bubble.right",
                            title: "No messages loaded",
                            message: "Telegram returned no history for this chat yet."
                        )
                        .padding(.top, TGSpace.xl)
                    }
                    ForEach(viewModel.messages.indices, id: \.self) { index in
                        let message = viewModel.messages[index]
                        if shouldShowDate(at: index) {
                            Text(message.date.tgRelativeDescription)
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(themeManager.theme.textSecondary)
                                .padding(.vertical, 6)
                        }
                        MessageBubble(
                            message: message,
                            showSender: chat.kind == .group || chat.kind == .channel,
                            onEdit: { viewModel.beginEditing(message) },
                            onDelete: {
                                showDeleteConfirm = true
                                pendingDelete = message
                            },
                            onReply: { viewModel.replyTo = message },
                            onReact: { Task { await viewModel.react(message) } },
                            onCopy: { viewModel.copy(message) }
                        )
                        .id(message.id)
                    }
                    if viewModel.isLoading {
                        TGLoadingState("Loading messages…")
                    }
                    if let error = viewModel.errorMessage {
                        TGErrorBanner(error) {
                            Task { await viewModel.reload() }
                        }
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, TGSpace.sm)
                .padding(.top, TGSpace.sm)
                .padding(.bottom, TGSpace.md)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: viewModel.messages.count) { _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
        }
        .background(Color.clear)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            composer
                .background(.ultraThinMaterial)
                .background(themeManager.theme.secondaryBackground.opacity(0.94))
                .overlay(alignment: .top) {
                    Rectangle().fill(themeManager.theme.border).frame(height: 1)
                }
        }
        .navigationTitle(chat.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button {
                        showArchiveOptions = true
                    } label: {
                        Label("Archive loaded messages", systemImage: "archivebox")
                    }
                    Button {
                        Task { await viewModel.reload() }
                    } label: {
                        Label("Reload messages", systemImage: "arrow.clockwise")
                    }
                    Button {
                        UIPasteboard.general.string = String(chat.id)
                    } label: {
                        Label("Copy chat ID", systemImage: "number")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Chat actions")
            }
        }
        .task { await viewModel.loadIfNeeded() }
        .onChange(of: session.lastUpdate?.type) { type in
            guard type == "updateNewMessage" || type == "updateMessageContent" || type == "updateDeleteMessages" else { return }
            Task { await viewModel.refreshLatest() }
        }
        .confirmationDialog("Archive loaded messages", isPresented: $showArchiveOptions, titleVisibility: .visible) {
            Button("Archive text only") {
                Task { await viewModel.archiveLoaded(includeMedia: false) }
            }
            Button("Archive with media") {
                Task { await viewModel.archiveLoaded(includeMedia: true) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only ordinary messages that Telegram permits to be saved will be stored locally. Secret and protected messages are skipped.")
        }
        .alert("Messages archived", isPresented: Binding(
            get: { viewModel.archiveReport != nil },
            set: { if !$0 { viewModel.clearArchiveReport() } }
        )) {
            Button("OK") { viewModel.clearArchiveReport() }
        } message: {
            if let report = viewModel.archiveReport {
                Text("Archived: \(report.archived). Skipped: \(report.skipped). Media: \(report.mediaSaved).\(report.failures.isEmpty ? "" : " \(report.failures.count) media item(s) failed.")")
            }
        }
        .confirmationDialog("Delete this message?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let message = pendingDelete {
                    Task { await viewModel.delete(message) }
                }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        }
    }

    @State private var pendingDelete: TelegramMessage?

    private var composer: some View {
        VStack(spacing: 0) {
            if let editing = viewModel.editingMessage {
                HStack {
                    Image(systemName: "pencil")
                    Text("Editing message")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Button("Cancel") { viewModel.cancelEditing() }
                        .font(.caption)
                }
                .foregroundStyle(themeManager.theme.accent)
                .padding(.horizontal, TGSpace.sm)
                .padding(.top, 6)
            }
            if let reply = viewModel.replyTo {
                HStack(alignment: .top) {
                    Rectangle().fill(themeManager.theme.accent).frame(width: 3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Replying to \(reply.senderName.isEmpty ? "message" : reply.senderName)")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(themeManager.theme.accent)
                        Text(reply.text)
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(themeManager.theme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button {
                        viewModel.replyTo = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .foregroundStyle(themeManager.theme.textSecondary)
                }
                .padding(.horizontal, TGSpace.sm)
                .padding(.top, 6)
            }
            HStack(alignment: .bottom, spacing: TGSpace.xs) {
                TextField("Message", text: $viewModel.draft, axis: .vertical)
                    .lineLimit(1...5)
                    .font(.system(size: 15, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                    .focused($composerFocused)
                    .padding(.horizontal, TGSpace.sm)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(themeManager.theme.card)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(themeManager.theme.border, lineWidth: 1)
                    )
                    .onSubmit {
                        Task { await viewModel.send() }
                    }
                Button {
                    Task { await viewModel.send() }
                } label: {
                    Image(systemName: viewModel.editingMessage == nil ? "arrow.up" : "checkmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(themeManager.theme.buttonText)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(viewModel.canSend ? themeManager.theme.button : themeManager.theme.border))
                }
                .disabled(!viewModel.canSend)
                .accessibilityLabel(viewModel.editingMessage == nil ? "Send message" : "Save edit")
            }
            .padding(.horizontal, TGSpace.sm)
            .padding(.vertical, 8)
        }
    }

    private func shouldShowDate(at index: Int) -> Bool {
        guard index > 0 else { return true }
        let previous = viewModel.messages[index - 1].date
        let current = viewModel.messages[index].date
        return !Calendar.current.isDate(previous, inSameDayAs: current)
    }
}

struct MessageBubble: View {
    let message: TelegramMessage
    let showSender: Bool
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onReply: () -> Void
    let onReact: () -> Void
    let onCopy: () -> Void
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var session: TelegramSessionManager

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            if message.isOutgoing { Spacer(minLength: 48) }
            VStack(alignment: message.isOutgoing ? .trailing : .leading, spacing: 4) {
                if showSender, !message.isOutgoing {
                    Text(message.senderName.isEmpty ? "Telegram user" : message.senderName)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(themeManager.theme.accent)
                        .padding(.horizontal, 4)
                }
                VStack(alignment: .leading, spacing: 6) {
                    if let attachment = message.attachment {
                        AttachmentBubble(attachment: attachment)
                    }
                    if !message.text.isEmpty {
                        Text(message.text)
                            .font(.system(size: 15 * themeManager.fontScale, design: .rounded))
                            .foregroundStyle(themeManager.theme.textPrimary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 4) {
                        if message.hasProtectedContent {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 8))
                        }
                        if message.isEdited {
                            Text("edited")
                                .font(.system(size: 9, design: .rounded))
                        }
                        Text(message.date.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 9, design: .rounded))
                    }
                    .foregroundStyle(themeManager.theme.textSecondary)
                    if !message.reactions.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(message.reactions.keys.sorted(), id: \.self) { key in
                                Text("\(key) \(message.reactions[key] ?? 0)")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(themeManager.theme.accent.opacity(0.14)))
                            }
                        }
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(message.isOutgoing ? themeManager.theme.messageOutgoing : themeManager.theme.messageIncoming)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(themeManager.theme.border.opacity(0.45), lineWidth: 1)
                )
                .contextMenu {
                    Button { onReply() } label: { Label("Reply", systemImage: "arrowshape.turn.up.left") }
                    Button { onReact() } label: { Label("React 👍", systemImage: "hand.thumbsup") }
                    if message.canBeSaved {
                        Button { onCopy() } label: { Label("Copy text", systemImage: "doc.on.doc") }
                    }
                    if message.isOutgoing {
                        Button { onEdit() } label: { Label("Edit", systemImage: "pencil") }
                        Button(role: .destructive) { onDelete() } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
            if !message.isOutgoing { Spacer(minLength: 48) }
        }
        .frame(maxWidth: .infinity, alignment: message.isOutgoing ? .trailing : .leading)
    }
}

struct AttachmentBubble: View {
    let attachment: TelegramAttachment
    @EnvironmentObject private var session: TelegramSessionManager
    @EnvironmentObject private var themeManager: ThemeManager
    @State private var image: UIImage?
    @State private var videoURL: URL?
    @State private var isDownloading = false
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 240, maxHeight: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            } else if let videoURL {
                VideoAttachmentView(url: videoURL)
                    .frame(maxWidth: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            } else {
                Button {
                    Task { await download() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: symbol)
                            .font(.system(size: 17, weight: .semibold))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(attachment.fileName.isEmpty ? attachment.kind.label : attachment.fileName)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                            Text(isDownloading ? "Downloading…" : (failed ? "Tap to retry" : "Tap to load"))
                                .font(.system(size: 10, design: .rounded))
                                .foregroundStyle(themeManager.theme.textSecondary)
                        }
                    }
                    .foregroundStyle(themeManager.theme.accent)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(themeManager.theme.secondaryBackground)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var symbol: String {
        switch attachment.kind {
        case .image, .animation: "photo"
        case .video: "play.rectangle"
        case .audio: "waveform"
        case .voice: "mic"
        case .document: "doc"
        case .none: "paperclip"
        }
    }

    private func download() async {
        guard let fileID = attachment.fileID, !isDownloading else { return }
        isDownloading = true
        failed = false
        defer { isDownloading = false }
        guard let url = await session.downloadFile(fileID: fileID) else {
            failed = true
            return
        }
        if attachment.kind == .video {
            videoURL = url
        } else if let data = try? Data(contentsOf: url), let loaded = UIImage(data: data) {
            image = loaded
        } else {
            failed = true
        }
    }
}
