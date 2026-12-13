import Foundation
import TGVisualCore

public actor TelegramMessageRepository {
    private let rpc: any TDLibRequesting

    public init(rpc: any TDLibRequesting) {
        self.rpc = rpc
    }


    private static func sendOptions() -> TDLibValue {
        .object([
            "@type": .string("messageSendOptions"),
            "suggested_post_info": .null,
            "disable_notification": .bool(false),
            "from_background": .bool(false),
            "protect_content": .bool(false),
            "allow_paid_broadcast": .bool(false),
            "paid_message_star_count": .integer(0),
            "update_order_of_installed_sticker_sets": .bool(false),
            "scheduling_state": .null,
            "effect_id": .integer(0),
            "sending_id": .integer(0),
            "only_preview": .bool(false)
        ])
    }

    public func history(chatID: Int64, limit: Int = 50, fromMessageID: Int64 = 0, isSecretChat: Bool = false) async throws -> [TelegramMessage] {
        let response = try await rpc.request("getChatHistory", [
            "chat_id": .integer(chatID),
            "from_message_id": .integer(fromMessageID),
            "offset": .integer(0),
            "limit": .int(min(max(limit, 1), 100)),
            "only_local": .bool(false)
        ])
        let values = response["messages"]?.arrayValue ?? []
        return try values.compactMap { value in
            try TelegramMapper.message(from: value, isSecretChat: isSecretChat)
        }
        .sorted { $0.id < $1.id }
    }

    @discardableResult
    public func sendText(
        chatID: Int64,
        text: String,
        replyToMessageID: Int64? = nil
    ) async throws -> TelegramMessage {
        let text = try InputValidation.required(text, field: "Message", maxLength: 4_096)
        var parameters: [String: TDLibValue] = [
            "chat_id": .integer(chatID),
            "topic_id": .object([
                "@type": .string("messageTopicThread"),
                "message_thread_id": .integer(0)
            ]),
            "reply_to": replyToMessageID.map { .object([
                "@type": .string("inputMessageReplyToMessage"),
                "message_id": .integer($0),
                "quote": .null,
                "checklist_task_id": .integer(0),
                "poll_option_id": .string("")
            ]) } ?? .null,
            "options": Self.sendOptions(),
            "reply_markup": .null,
            "input_message_content": .object([
                "@type": .string("inputMessageText"),
                "text": .object([
                    "@type": .string("formattedText"),
                    "text": .string(text),
                    "entities": .array([])
                ]),
                "link_preview_options": .object([
                    "@type": .string("linkPreviewOptions"),
                    "is_disabled": .bool(false),
                    "url": .string(""),
                    "force_small_media": .bool(false),
                    "force_large_media": .bool(false),
                    "show_above_text": .bool(false)
                ]),
                "clear_draft": .bool(true)
            ])
        ]
        let response = try await rpc.request("sendMessage", parameters)
        return try TelegramMapper.message(from: response)
    }

    @discardableResult
    public func editText(chatID: Int64, messageID: Int64, text: String) async throws -> TelegramMessage {
        let text = try InputValidation.required(text, field: "Message", maxLength: 4_096)
        let response = try await rpc.request("editMessageText", [
            "chat_id": .integer(chatID),
            "message_id": .integer(messageID),
            "reply_markup": .null,
            "input_message_content": .object([
                "@type": .string("inputMessageText"),
                "text": .object([
                    "@type": .string("formattedText"),
                    "text": .string(text),
                    "entities": .array([])
                ]),
                "link_preview_options": .object([
                    "@type": .string("linkPreviewOptions"),
                    "is_disabled": .bool(false),
                    "url": .string(""),
                    "force_small_media": .bool(false),
                    "force_large_media": .bool(false),
                    "show_above_text": .bool(false)
                ]),
                "clear_draft": .bool(true)
            ])
        ])
        return try TelegramMapper.message(from: response)
    }

    public func deleteMessages(chatID: Int64, messageIDs: [Int64], revoke: Bool = true) async throws {
        guard !messageIDs.isEmpty else { return }
        _ = try await rpc.request("deleteMessages", [
            "chat_id": .integer(chatID),
            "message_ids": .array(messageIDs.map { .integer($0) }),
            "revoke": .bool(revoke)
        ])
    }

    public func forwardMessages(
        fromChatID: Int64,
        messageIDs: [Int64],
        toChatID: Int64
    ) async throws {
        guard !messageIDs.isEmpty else { return }
        _ = try await rpc.request("forwardMessages", [
            "chat_id": .integer(toChatID),
            "from_chat_id": .integer(fromChatID),
            "message_ids": .array(messageIDs.map { .integer($0) }),
            "topic_id": .object([
                "@type": .string("messageTopicThread"),
                "message_thread_id": .integer(0)
            ]),
            "options": Self.sendOptions(),
            "send_copy": .bool(false),
            "remove_caption": .bool(false)
        ])
    }

    public func addReaction(chatID: Int64, messageID: Int64, emoji: String) async throws {
        _ = try await rpc.request("addMessageReaction", [
            "chat_id": .integer(chatID),
            "message_id": .integer(messageID),
            "reaction_type": .object([
                "@type": .string("reactionTypeEmoji"),
                "emoji": .string(emoji)
            ]),
            "is_big": .bool(false),
            "update_recent_reactions": .bool(false)
        ])
    }

    public func markRead(chatID: Int64, messageIDs: [Int64]) async throws {
        guard !messageIDs.isEmpty else { return }
        _ = try await rpc.request("viewMessages", [
            "chat_id": .integer(chatID),
            "message_ids": .array(messageIDs.map { .integer($0) }),
            "source": .object(["@type": .string("messageSourceChatHistory")]),
            "force_read": .bool(false)
        ])
    }

    public func search(chatID: Int64, query: String, limit: Int = 50) async throws -> [TelegramMessage] {
        let query = try InputValidation.required(query, field: "Search", maxLength: 128)
        let response = try await rpc.request("searchChatMessages", [
            "chat_id": .integer(chatID),
            "topic_id": .object([
                "@type": .string("messageTopicThread"),
                "message_thread_id": .integer(0)
            ]),
            "query": .string(query),
            "sender_id": .null,
            "from_message_id": .integer(0),
            "offset": .integer(0),
            "limit": .int(min(max(limit, 1), 100)),
            "filter": .object(["@type": .string("searchMessagesFilterEmpty")])
        ])
        return try (response["messages"]?.arrayValue ?? []).compactMap {
            try TelegramMapper.message(from: $0)
        }
    }
}
