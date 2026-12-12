import SwiftUI
import TGVisualCore
import TGVisualData
import TGVisualTelegram

struct ChatsView: View {
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: ChatListViewModel
    @EnvironmentObject private var session: TelegramSessionManager
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var themeManager: ThemeManager

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: ChatListViewModel(container: coordinator.container))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: TGSpace.md) {
                header
                searchAndFilters
                if let error = viewModel.errorMessage {
                    TGErrorBanner(error) {
                        Task { await viewModel.refresh() }
                    }
                }
                if viewModel.isLoading && viewModel.chats.isEmpty && viewModel.demoChats.isEmpty {
                    TGLoadingState("Loading chats…")
                } else if viewModel.visibleChats.isEmpty && viewModel.visibleDemoChats.isEmpty {
                    emptyState
                } else {
                    if !viewModel.visibleChats.isEmpty {
                        chatList
                    }
                    if !viewModel.visibleDemoChats.isEmpty {
                        demoSection
                    }
                }
            }
            .tgScreenPadding()
            .padding(.top, TGSpace.sm)
            .padding(.bottom, TGSpace.xxl)
        }
        .tgHideScrollBackground()
        .background(Color.clear)
        .refreshable { await viewModel.refresh() }
        .task { await viewModel.loadIfNeeded() }
        .onChange(of: session.lastUpdate?.type) { _ in
            Task { await viewModel.refresh() }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: appState.isLocalMode) { _ in
            Task { await viewModel.refresh() }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Chats")
                    .font(.system(size: 32 * themeManager.fontScale, weight: .bold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                HStack(spacing: 5) {
                    Circle()
                        .fill(appState.isLocalMode ? themeManager.theme.warning : themeManager.theme.success)
                        .frame(width: 6, height: 6)
                    Text(appState.isLocalMode ? "Local mode" : session.connection.label)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(themeManager.theme.textSecondary)
                }
            }
            Spacer()
            Button {
                if appState.isLocalMode {
                    Task { await coordinator.startTelegram() }
                } else {
                    Task { await viewModel.refresh() }
                }
            } label: {
                Image(systemName: appState.isLocalMode ? "paperplane.fill" : "arrow.clockwise")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(appState.isLocalMode ? themeManager.theme.accent : themeManager.theme.textSecondary)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(themeManager.theme.card))
            }
            .accessibilityLabel(appState.isLocalMode ? "Connect Telegram" : "Refresh chats")
        }
    }

    private var searchAndFilters: some View {
        VStack(spacing: TGSpace.sm) {
            TGSearchField(text: $viewModel.searchText, prompt: "Search chats and messages")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: TGSpace.xs) {
                    ForEach(ChatListViewModel.Filter.allCases) { filter in
                        Button {
                            viewModel.filter = filter
                        } label: {
                            Text(filter.label)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .foregroundStyle(viewModel.filter == filter ? themeManager.theme.buttonText : themeManager.theme.textSecondary)
                                .background(
                                    Capsule().fill(viewModel.filter == filter ? themeManager.theme.button : themeManager.theme.card)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var chatList: some View {
        VStack(spacing: 0) {
            ForEach(viewModel.visibleChats) { chat in
                NavigationLink {
                    ChatView(chat: chat, coordinator: coordinator)
                } label: {
                    ChatRow(chat: chat)
                }
                .buttonStyle(TGPressButtonStyle())
                if chat.id != viewModel.visibleChats.last?.id {
                    Divider()
                        .overlay(themeManager.theme.border.opacity(0.55))
                        .padding(.leading, 64)
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(themeManager.theme.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(themeManager.theme.border.opacity(0.6), lineWidth: 1)
        )
    }

    private var demoSection: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            HStack {
                TGSectionHeader("Demo conversations", subtitle: "Local only · never sent to Telegram")
                TGDemoBadge()
            }
            VStack(spacing: 0) {
                ForEach(viewModel.visibleDemoChats) { chat in
                    NavigationLink {
                        DemoChatPreviewView(chat: chat, coordinator: coordinator)
                    } label: {
                        HStack(spacing: TGSpace.sm) {
                            TGAvatar(
                                initials: String(chat.participantName.prefix(2)),
                                size: TGSize.avatarMedium,
                                seed: chat.id.uuidString,
                                showsDemoRing: true
                            )
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(chat.title)
                                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                                        .foregroundStyle(themeManager.theme.textPrimary)
                                    TGDemoBadge(compact: true)
                                }
                                Text(chat.participantUsername.isEmpty ? "Demonstration conversation" : chat.participantUsername)
                                    .font(.system(size: 12, design: .rounded))
                                    .foregroundStyle(themeManager.theme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(themeManager.theme.textSecondary)
                        }
                        .padding(.horizontal, TGSpace.sm)
                        .padding(.vertical, 11)
                    }
                    .buttonStyle(TGPressButtonStyle())
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(themeManager.theme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color(hex: "#D64545").opacity(0.35), lineWidth: 1)
            )
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if appState.isLocalMode {
            TGEmptyState(
                symbol: "paperplane.slash",
                title: "Telegram is not connected",
                message: "Connect your account to see real chats. Local mode still gives you the Visual Studio and Demo Studio.",
                actionTitle: "Connect Telegram"
            ) {
                Task { await coordinator.startTelegram() }
            }
        } else if viewModel.isTelegramReady {
            TGEmptyState(
                symbol: "bubble.left.and.bubble.right",
                title: "No chats yet",
                message: "When Telegram delivers a conversation, it will appear here."
            )
        } else {
            TGEmptyState(
                symbol: "wifi.exclamationmark",
                title: "Telegram is not ready",
                message: viewModel.errorMessage ?? "Waiting for the Telegram session."
            )
        }
    }
}

struct ChatRow: View {
    let chat: TelegramChat
    @EnvironmentObject private var themeManager: ThemeManager

    var body: some View {
        HStack(spacing: TGSpace.sm) {
            ZStack(alignment: .bottomTrailing) {
                TGAvatar(
                    initials: chat.initials,
                    size: TGSize.avatarMedium,
                    seed: String(chat.id)
                )
                Image(systemName: icon)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(themeManager.theme.buttonText)
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(themeManager.theme.button))
                    .overlay(Circle().stroke(themeManager.theme.card, lineWidth: 2))
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(chat.title)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(themeManager.theme.textPrimary)
                        .lineLimit(1)
                    if chat.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(themeManager.theme.textSecondary)
                            .accessibilityLabel("Pinned")
                    }
                    if chat.isMuted {
                        Image(systemName: "bell.slash.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(themeManager.theme.textSecondary)
                            .accessibilityLabel("Muted")
                    }
                    Spacer(minLength: 4)
                    if let date = chat.lastMessageDate {
                        Text(date.tgRelativeDescription)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(themeManager.theme.textSecondary)
                    }
                }
                HStack(spacing: TGSpace.xs) {
                    Text(chat.lastMessagePreview.isEmpty ? "No messages yet" : chat.lastMessagePreview)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(themeManager.theme.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if chat.unreadCount > 0 {
                        Text(chat.unreadCount > 99 ? "99+" : "\(chat.unreadCount)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(themeManager.theme.buttonText)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(themeManager.theme.button))
                    }
                }
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(themeManager.theme.textSecondary.opacity(0.6))
        }
        .padding(.horizontal, TGSpace.sm)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(chat.title), \(chat.lastMessagePreview), \(chat.unreadCount) unread")
    }

    private var icon: String {
        switch chat.kind {
        case .channel: "megaphone.fill"
        case .group: "person.3.fill"
        case .secret: "lock.fill"
        case .privateChat: "person.fill"
        case .unknown: "bubble.left.fill"
        }
    }
}
