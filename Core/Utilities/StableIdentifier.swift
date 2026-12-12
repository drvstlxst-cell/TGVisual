import CryptoKit
import Foundation

public enum StableIdentifier {
    /// Deterministic UUID for overriding a real Telegram entity (for example a chat
    /// or message) without mixing TDLib identifiers into the local database.
    public static func uuid(for key: String) -> UUID {
        let digest = SHA256.hash(data: Data(key.utf8))
        var bytes = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    public static func telegramUser(_ id: Int64) -> UUID { uuid(for: "telegram.user.\(id)") }
    public static func telegramChat(_ id: Int64) -> UUID { uuid(for: "telegram.chat.\(id)") }
    public static func telegramMessage(chatID: Int64, messageID: Int64) -> UUID {
        uuid(for: "telegram.message.\(chatID).\(messageID)")
    }
}
