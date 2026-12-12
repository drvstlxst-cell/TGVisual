import Foundation
import TGVisualCore

public enum TelegramEvent: Sendable {
    case authorization(TelegramAuthorizationState)
    case connection(TelegramConnectionState)
    case update(TelegramUpdate)
    case error(String)
}

/// Pure update classification. It does not perform requests and does not invent any
/// Telegram state, which makes it straightforward to test deterministically.
public struct TDLibUpdateHandler: Sendable {
    public init() {}

    public func classify(_ update: TelegramUpdate) -> TelegramEvent? {
        switch update.type {
        case "updateAuthorizationState":
            if let state = TelegramMapper.authorizationState(from: update.value) {
                return .authorization(state)
            }
            return nil
        case "updateConnectionState":
            if let state = TelegramMapper.connectionState(from: update.value) {
                return .connection(state)
            }
            return nil
        case "updateNewMessage",
             "updateMessageContent",
             "updateMessageEdited",
             "updateDeleteMessages",
             "updateChatAction",
             "updateChatReadInbox",
             "updateChatReadOutbox",
             "updateChatPosition",
             "updateChatTitle",
             "updateChatPhoto",
             "updateChatLastMessage",
             "updateUser",
             "updateUserFullInfo",
             "updateFile",
             "updateMessageReactions",
             "updateChatUnreadMentionCount",
             "updateChatUnreadReactionCount",
             "updateChatDraftMessage",
             "updateMessageSendSucceeded",
             "updateMessageSendFailed":
            return .update(update)
        case "updateOption":
            return .update(update)
        default:
            return nil
        }
    }
}
