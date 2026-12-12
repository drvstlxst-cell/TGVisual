import Foundation
import TGVisualCore

public actor TelegramChatRepository {
    private nonisolated let rpc: any TDLibRequesting
    private var cache: [Int64: TelegramChat] = [:]

    public init(rpc: any TDLibRequesting) {
        self.rpc = rpc
    }

    public func loadChats(limit: Int = 100, archived: Bool = false) async throws -> [TelegramChat] {
        let list: TDLibValue = .object([
            "@type": .string(archived ? "chatListArchive" : "chatListMain")
        ])
        do {
            _ = try await rpc.request("loadChats", ["chat_list": list, "limit": .int(min(max(limit, 1), 500))])
        } catch let error as TelegramError where error.code == 404 {
            // 404 means "the list is already fully loaded" for loadChats.
        }
        let response = try await rpc.request("getChats", ["chat_list": list, "limit": .int(min(max(limit, 1), 500))])
        let ids = response["chat_ids"]?.arrayValue?.compactMap { $0.int64Value } ?? []
        let chats = try await fetch(ids: ids)
        for chat in chats {
            cache[chat.id] = chat
        }
        return chats.sorted(by: Self.sort)
    }

    public func chat(id: Int64) async throws -> TelegramChat {
        if let cached = cache[id] { return cached }
        let response = try await rpc.request("getChat", ["chat_id": .integer(id)])
        let chat = try TelegramMapper.chat(from: response)
        cache[id] = chat
        return chat
    }

    public func search(query: String, limit: Int = 50) async throws -> [TelegramChat] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return try await loadChats(limit: limit) }
        let response = try await rpc.request("searchChats", [
            "query": .string(trimmed),
            "type_filter": .null,
            "limit": .int(min(max(limit, 1), 100))
        ])
        let ids = response["chat_ids"]?.arrayValue?.compactMap { $0.int64Value } ?? []
        let chats = try await fetch(ids: ids)
        for chat in chats { cache[chat.id] = chat }
        return chats
    }

    public func cachedChats() -> [TelegramChat] {
        cache.values.sorted(by: Self.sort)
    }

    public func clearCache() {
        cache.removeAll()
    }

    private func fetch(ids: [Int64]) async throws -> [TelegramChat] {
        guard !ids.isEmpty else { return [] }
        var result: [TelegramChat] = []
        let chunkSize = 8
        var index = 0
        while index < ids.count {
            let end = min(index + chunkSize, ids.count)
            let chunk = Array(ids[index..<end])
            let chats = try await withThrowingTaskGroup(of: TelegramChat.self) { group in
                for id in chunk {
                    group.addTask { [rpc] in
                        let response = try await rpc.request("getChat", ["chat_id": .integer(id)])
                        return try TelegramMapper.chat(from: response)
                    }
                }
                var values: [TelegramChat] = []
                for try await chat in group {
                    values.append(chat)
                }
                return values
            }
            result.append(contentsOf: chats)
            index = end
        }
        return result
    }

    private static func sort(_ lhs: TelegramChat, _ rhs: TelegramChat) -> Bool {
        if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
        return (lhs.lastMessageDate ?? .distantPast) > (rhs.lastMessageDate ?? .distantPast)
    }
}
