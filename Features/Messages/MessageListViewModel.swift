import Combine
import Foundation
import UIKit
import TGVisualCore
import TGVisualTelegram

@MainActor
final class MessageListViewModel: ObservableObject {
    let chat: TelegramChat
    @Published private(set) var messages: [TelegramMessage] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isSending = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var archiveReport: ArchiveSaveReport?
    @Published var draft = ""
    @Published var editingMessage: TelegramMessage?
    @Published var replyTo: TelegramMessage?

    private let container: DependencyContainer
    private var didLoad = false

    init(chat: TelegramChat, container: DependencyContainer) {
        self.chat = chat
        self.container = container
    }

    var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending
    }

    func loadIfNeeded() async {
        guard !didLoad else { return }
        didLoad = true
        await reload()
    }

    func reload() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let fetched = try await container.messageRepository.history(
                chatID: chat.id,
                limit: 50,
                isSecretChat: chat.kind == .secret
            )
            messages = fetched
            await resolveSenders(for: fetched)
            try? await container.messageRepository.markRead(
                chatID: chat.id,
                messageIDs: fetched.suffix(20).map(\.id)
            )
            errorMessage = nil
        } catch {
            errorMessage = TelegramErrorMapper.userMessage(for: error)
        }
    }

    func refreshLatest() async {
        guard !isLoading else { return }
        do {
            let fetched = try await container.messageRepository.history(
                chatID: chat.id,
                limit: 50,
                isSecretChat: chat.kind == .secret
            )
            var byID = Dictionary(uniqueKeysWithValues: messages.map { ($0.id, $0) })
            for message in fetched { byID[message.id] = message }
            messages = byID.values.sorted { $0.id < $1.id }
            await resolveSenders(for: fetched)
        } catch {
            // Background refreshes are intentionally quiet; the visible error remains
            // from the last explicit action.
        }
    }

    func loadOlder() async {
        guard !isLoading, let oldest = messages.first?.id else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let older = try await container.messageRepository.history(
                chatID: chat.id,
                limit: 50,
                fromMessageID: oldest,
                isSecretChat: chat.kind == .secret
            )
            let existing = Set(messages.map(\.id))
            messages = (older.filter { !existing.contains($0.id) } + messages).sorted { $0.id < $1.id }
            await resolveSenders(for: older)
        } catch {
            errorMessage = TelegramErrorMapper.userMessage(for: error)
        }
    }

    func send() async {
        guard canSend else { return }
        isSending = true
        defer { isSending = false }
        let text = draft
        do {
            if let editingMessage {
                let updated = try await container.messageRepository.editText(
                    chatID: chat.id,
                    messageID: editingMessage.id,
                    text: text
                )
                if let index = messages.firstIndex(where: { $0.id == updated.id }) {
                    messages[index] = updated
                }
                self.editingMessage = nil
            } else {
                let sent = try await container.messageRepository.sendText(
                    chatID: chat.id,
                    text: text,
                    replyToMessageID: replyTo?.id
                )
                messages.append(sent)
                replyTo = nil
            }
            draft = ""
            errorMessage = nil
        } catch {
            errorMessage = TelegramErrorMapper.userMessage(for: error)
        }
    }

    func beginEditing(_ message: TelegramMessage) {
        guard message.isOutgoing else { return }
        editingMessage = message
        draft = message.text
    }

    func cancelEditing() {
        editingMessage = nil
        draft = ""
    }

    func delete(_ message: TelegramMessage) async {
        do {
            try await container.messageRepository.deleteMessages(
                chatID: chat.id,
                messageIDs: [message.id],
                revoke: message.isOutgoing
            )
            messages.removeAll { $0.id == message.id }
        } catch {
            errorMessage = TelegramErrorMapper.userMessage(for: error)
        }
    }

    func react(_ message: TelegramMessage, emoji: String = "👍") async {
        do {
            try await container.messageRepository.addReaction(
                chatID: chat.id,
                messageID: message.id,
                emoji: emoji
            )
            await refreshLatest()
        } catch {
            errorMessage = TelegramErrorMapper.userMessage(for: error)
        }
    }

    func copy(_ message: TelegramMessage) {
        UIPasteboard.general.string = message.text
    }

    func archiveLoaded(includeMedia: Bool) async {
        var senderNames: [Int64: String] = [:]
        for message in messages {
            senderNames[message.senderID] = message.senderName
        }
        archiveReport = await container.archiveService.archive(
            messages: messages,
            chat: chat,
            accountID: container.activeAccount.id,
            senderNames: senderNames,
            includeMedia: includeMedia
        )
        if let settings = try? container.settings.archiveSettings() {
            _ = try? await container.archiveService.enforce(settings: settings, accountID: container.activeAccount.id)
        }
    }

    func clearArchiveReport() {
        archiveReport = nil
    }

    private func resolveSenders(for batch: [TelegramMessage]) async {
        let ids = Set(batch.filter { !$0.isOutgoing && $0.senderName.isEmpty }.map(\.senderID)).filter { $0 != 0 }
        guard !ids.isEmpty else { return }
        var names: [Int64: String] = [:]
        for id in ids {
            if let user = try? await container.userRepository.user(id: id) {
                names[id] = user.displayName
            }
        }
        guard !names.isEmpty else { return }
        messages = messages.map { message in
            guard let name = names[message.senderID], message.senderName.isEmpty else { return message }
            var updated = message
            updated.senderName = name
            return updated
        }
    }
}
