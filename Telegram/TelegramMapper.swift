import Foundation
import TGVisualCore

public enum TelegramMapper {
    public static func user(from value: TDLibValue) -> TelegramUser? {
        guard let id = value["id"]?.int64Value else { return nil }
        let photo = value["profile_photo"]?["small"]?["id"]?.intValue
        return TelegramUser(
            id: id,
            firstName: value["first_name"]?.stringValue ?? "",
            lastName: value["last_name"]?.stringValue ?? "",
            username: value["username"]?.stringValue?.nilIfBlank,
            phoneNumber: value["phone_number"]?.stringValue?.nilIfBlank,
            bio: value["bio"]?.stringValue ?? "",
            profilePhotoFileID: photo.map(Int32.init),
            isPremium: value["is_premium"]?.boolValue ?? false
        )
    }

    public static func chat(from value: TDLibValue) throws -> TelegramChat {
        guard let id = value["id"]?.int64Value else {
            throw AppError.telegram("TDLib returned a chat without an id.")
        }
        let type = value["type"]
        let typeName = type?.typeName() ?? ""
        let kind: TelegramChatKind
        switch typeName {
        case "chatTypePrivate":
            kind = .privateChat
        case "chatTypeBasicGroup":
            kind = .group
        case "chatTypeSupergroup":
            kind = type?["is_channel"]?.boolValue == true ? .channel : .group
        case "chatTypeSecret":
            kind = .secret
        default:
            kind = .unknown
        }

        let positions = value["positions"]?.arrayValue ?? []
        let isArchived = positions.contains { $0["list"]?.typeName() == "chatListArchive" }
        let isPinned = positions.contains { $0["is_pinned"]?.boolValue == true }

        let lastMessage = value["last_message"].flatMap {
            try? message(from: $0, isSecretChat: kind == .secret)
        }
        let preview: String
        if let lastMessage {
            if !lastMessage.text.isEmpty {
                preview = lastMessage.text.replacingOccurrences(of: "\n", with: " ")
            } else if let attachment = lastMessage.attachment {
                preview = attachment.kind.label
            } else {
                preview = ""
            }
        } else {
            preview = ""
        }

        return TelegramChat(
            id: id,
            title: value["title"]?.stringValue ?? "Chat",
            kind: kind,
            unreadCount: value["unread_count"]?.intValue ?? 0,
            isPinned: isPinned,
            isArchived: isArchived,
            isMuted: (value["notification_settings"]?["mute_for"]?.intValue ?? 0) > 0,
            hasProtectedContent: value["has_protected_content"]?.boolValue ?? false,
            photoFileID: value["photo"]?["small"]?["id"]?.intValue.map(Int32.init),
            lastMessagePreview: preview,
            lastMessageDate: lastMessage?.date
        )
    }

    public static func message(from value: TDLibValue, isSecretChat: Bool = false) throws -> TelegramMessage {
        guard let id = value["id"]?.int64Value, let chatID = value["chat_id"]?.int64Value else {
            throw AppError.telegram("TDLib returned a message without identifiers.")
        }
        let content = value["content"] ?? .null
        let contentName = content.typeName() ?? ""
        let text = extractText(from: content)
        let attachment = extractAttachment(from: content)
        let sender = value["sender_id"]
        let senderID: Int64
        switch sender?.typeName() {
        case "messageSenderUser":
            senderID = sender?["user_id"]?.int64Value ?? 0
        case "messageSenderChat":
            senderID = sender?["chat_id"]?.int64Value ?? 0
        default:
            senderID = 0
        }
        let date = Date(timeIntervalSince1970: value["date"]?.doubleValue ?? 0)
        let editDate = value["edit_date"]?.doubleValue.map { Date(timeIntervalSince1970: $0) }
        return TelegramMessage(
            id: id,
            chatID: chatID,
            senderID: senderID,
            isOutgoing: value["is_outgoing"]?.boolValue ?? false,
            date: date,
            editDate: editDate,
            text: text,
            attachment: attachment,
            canBeSaved: value["can_be_saved"]?.boolValue ?? false,
            hasProtectedContent: value["has_protected_content"]?.boolValue ?? false,
            isSecretChat: isSecretChat,
            isEdited: editDate != nil,
            replyToMessageID: value["reply_to"]?["message_id"]?.int64Value,
            reactions: reactions(from: value["reactions"])
        )
    }

    public static func authorizationState(from value: TDLibValue) -> TelegramAuthorizationState? {
        guard let type = value["authorization_state"]?.typeName() else { return nil }
        switch type {
        case "authorizationStateClosed":
            return .closed
        case "authorizationStateClosing":
            return .loggingOut
        case "authorizationStateLoggingOut":
            return .loggingOut
        case "authorizationStateReady":
            return .ready(TelegramUser(id: 0, firstName: "", lastName: ""))
        case "authorizationStateWaitTdlibParameters":
            return .waitTdlibParameters
        case "authorizationStateWaitPhoneNumber":
            return .waitPhoneNumber
        case "authorizationStateWaitCode":
            let info = value["authorization_state"]?["code_info"]
            let code = TelegramCodeInfo(
                phoneNumber: info?["phone_number"]?.stringValue ?? "",
                isViaApp: info?["type"]?.typeName() != "authenticationCodeTypeSms",
                timeout: info?["timeout"]?.intValue ?? 0
            )
            return .waitCode(code)
        case "authorizationStateWaitPassword":
            return .waitPassword(hint: value["authorization_state"]?["password_hint"]?.stringValue ?? "")
        case "authorizationStateWaitRegistration":
            return .waitRegistration
        default:
            return nil
        }
    }

    public static func connectionState(from value: TDLibValue) -> TelegramConnectionState? {
        switch value["state"]?.typeName() {
        case "connectionStateWaitingForNetwork": return .waitingForNetwork
        case "connectionStateConnecting": return .connecting
        case "connectionStateConnectingToProxy": return .connecting
        case "connectionStateUpdating": return .updating
        case "connectionStateReady": return .ready
        default: return nil
        }
    }

    private static func extractText(from content: TDLibValue) -> String {
        if let text = content["text"]?["text"]?.stringValue { return text }
        if let caption = content["caption"]?["text"]?.stringValue { return caption }
        return ""
    }

    private static func extractAttachment(from content: TDLibValue) -> TelegramAttachment? {
        switch content.typeName() {
        case "messagePhoto":
            let sizes = content["photo"]?["sizes"]?.arrayValue ?? []
            let largest = sizes.last?["photo"]
            return TelegramAttachment(
                kind: .image,
                fileID: largest?["id"]?.intValue.map(Int32.init),
                mimeType: "image/jpeg",
                byteSize: largest?["size"]?.int64Value ?? 0,
                width: sizes.last?["width"]?.intValue ?? 0,
                height: sizes.last?["height"]?.intValue ?? 0
            )
        case "messageVideo":
            let video = content["video"]
            return TelegramAttachment(
                kind: .video,
                fileID: video?["video"]?["id"]?.intValue.map(Int32.init),
                fileName: video?["file_name"]?.stringValue ?? "",
                mimeType: video?["mime_type"]?.stringValue ?? "video/mp4",
                byteSize: video?["video"]?["size"]?.int64Value ?? 0,
                width: video?["width"]?.intValue ?? 0,
                height: video?["height"]?.intValue ?? 0,
                duration: video?["duration"]?.intValue ?? 0
            )
        case "messageAnimation":
            let animation = content["animation"]
            return TelegramAttachment(
                kind: .animation,
                fileID: animation?["animation"]?["id"]?.intValue.map(Int32.init),
                fileName: animation?["file_name"]?.stringValue ?? "",
                mimeType: animation?["mime_type"]?.stringValue ?? "image/gif",
                byteSize: animation?["animation"]?["size"]?.int64Value ?? 0,
                width: animation?["width"]?.intValue ?? 0,
                height: animation?["height"]?.intValue ?? 0,
                duration: animation?["duration"]?.intValue ?? 0
            )
        case "messageDocument":
            let document = content["document"]
            return TelegramAttachment(
                kind: .document,
                fileID: document?["document"]?["id"]?.intValue.map(Int32.init),
                fileName: document?["file_name"]?.stringValue ?? "",
                mimeType: document?["mime_type"]?.stringValue ?? "application/octet-stream",
                byteSize: document?["document"]?["size"]?.int64Value ?? 0
            )
        case "messageVoiceNote":
            let voice = content["voice_note"]
            return TelegramAttachment(
                kind: .voice,
                fileID: voice?["voice"]?["id"]?.intValue.map(Int32.init),
                mimeType: voice?["mime_type"]?.stringValue ?? "audio/ogg",
                byteSize: voice?["voice"]?["size"]?.int64Value ?? 0,
                duration: voice?["duration"]?.intValue ?? 0
            )
        case "messageAudio":
            let audio = content["audio"]
            return TelegramAttachment(
                kind: .audio,
                fileID: audio?["audio"]?["id"]?.intValue.map(Int32.init),
                fileName: audio?["file_name"]?.stringValue ?? "",
                mimeType: audio?["mime_type"]?.stringValue ?? "audio/mpeg",
                byteSize: audio?["audio"]?["size"]?.int64Value ?? 0,
                duration: audio?["duration"]?.intValue ?? 0
            )
        case "messageSticker":
            let sticker = content["sticker"]
            return TelegramAttachment(
                kind: .image,
                fileID: sticker?["sticker"]?["id"]?.intValue.map(Int32.init),
                mimeType: sticker?["mime_type"]?.stringValue ?? "image/webp",
                byteSize: sticker?["sticker"]?["size"]?.int64Value ?? 0,
                width: sticker?["width"]?.intValue ?? 0,
                height: sticker?["height"]?.intValue ?? 0
            )
        default:
            return nil
        }
    }

    private static func reactions(from value: TDLibValue?) -> [String: Int] {
        let values = value?["reactions"]?.arrayValue ?? []
        var result: [String: Int] = [:]
        for reaction in values {
            let type = reaction["type"]
            let label: String?
            switch type?.typeName() {
            case "reactionTypeEmoji":
                label = type?["emoji"]?.stringValue
            case "reactionTypeCustomEmoji":
                label = type?["custom_emoji_id"]?.stringValue
            default:
                label = nil
            }
            if let label {
                result[label] = reaction["total_count"]?.intValue ?? 0
            }
        }
        return result
    }
}
