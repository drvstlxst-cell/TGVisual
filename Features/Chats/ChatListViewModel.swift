import Combine
import Foundation
import TGVisualCore
import TGVisualData
import TGVisualEngine
import TGVisualTelegram

@MainActor
final class ChatListViewModel: ObservableObject {
    enum Filter: String, CaseIterable, Identifiable {
        case all
        case unread
        case groups
        case channels
        case archived

        var id: String { rawValue }

        var label: String {
            switch self {
            case .all: "All"
            case .unread: "Unread"
            case .groups: "Groups"
            case .channels: "Channels"
            case .archived: "Archive"
            }
        }
    }

    @Published private(set) var chats: [TelegramChat] = []
    @Published private(set) var demoChats: [DemoChat] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published var searchText = ""
    @Published var filter: Filter = .all

    private let container: DependencyContainer
    private var didLoad = false

    init(container: DependencyContainer) {
        self.container = container
    }

    var isTelegramReady: Bool {
        if case .ready = container.sessionManager.state { return true }
        return false
    }

    var visibleChats: [TelegramChat] {
        let searched = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        var values = chats
        switch filter {
        case .all:
            values = values.filter { !$0.isArchived }
        case .unread:
            values = values.filter { $0.unreadCount > 0 && !$0.isArchived }
        case .groups:
            values = values.filter { $0.kind == .group && !$0.isArchived }
        case .channels:
            values = values.filter { $0.kind == .channel && !$0.isArchived }
        case .archived:
            values = values.filter(\.isArchived)
        }
        if !searched.isEmpty {
            values = values.filter {
                $0.title.localizedCaseInsensitiveContains(searched)
                    || $0.lastMessagePreview.localizedCaseInsensitiveContains(searched)
            }
        }
        return values
    }

    var visibleDemoChats: [DemoChat] {
        let searched = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard filter == .all || filter == .unread else { return [] }
        return demoChats.filter {
            searched.isEmpty
                || $0.title.localizedCaseInsensitiveContains(searched)
                || $0.participantName.localizedCaseInsensitiveContains(searched)
        }
    }

    func loadIfNeeded() async {
        guard !didLoad else { return }
        didLoad = true
        await refresh()
    }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        if isTelegramReady {
            do {
                async let main = container.chatRepository.loadChats(limit: 100, archived: false)
                async let archive = container.chatRepository.loadChats(limit: 50, archived: true)
                let (mainChats, archivedChats) = try await (main, archive)
                chats = mainChats + archivedChats
                errorMessage = nil
            } catch {
                errorMessage = TelegramErrorMapper.userMessage(for: error)
            }
        }
        if let demo = try? await container.visualDataManager.demoChats() {
            demoChats = demo
        }
    }
}
