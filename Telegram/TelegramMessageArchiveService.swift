import Foundation
import TGVisualCore
import TGVisualData

public struct ArchiveSaveReport: Sendable, Equatable {
    public let archived: Int
    public let skipped: Int
    public let mediaSaved: Int
    public let failures: [String]

    public init(archived: Int, skipped: Int, mediaSaved: Int, failures: [String]) {
        self.archived = archived
        self.skipped = skipped
        self.mediaSaved = mediaSaved
        self.failures = failures
    }
}

/// Transparent, user-initiated archive of ordinary messages. Secret chats, protected
/// content, and messages TDLib marks as non-saveable are rejected.
public actor TelegramMessageArchiveService {
    private let archive: ArchiveRepository
    private let media: MediaStorage
    private let mediaManager: TelegramMediaManager

    public init(archive: ArchiveRepository, media: MediaStorage, mediaManager: TelegramMediaManager) {
        self.archive = archive
        self.media = media
        self.mediaManager = mediaManager
    }

    public func archive(
        messages: [TelegramMessage],
        chat: TelegramChat,
        accountID: UUID,
        senderNames: [Int64: String] = [:],
        includeMedia: Bool = false
    ) async -> ArchiveSaveReport {
        var archived = 0
        var skipped = 0
        var mediaSaved = 0
        var failures: [String] = []

        for message in messages {
            guard message.isArchiveEligible, !chat.hasProtectedContent else {
                skipped += 1
                continue
            }
            var mediaAssetID: UUID?
            if includeMedia, let attachment = message.attachment, let fileID = attachment.fileID {
                do {
                    let downloaded = try await mediaManager.download(fileID: fileID)
                    let (asset, _) = try media.importFile(
                        at: downloaded.url,
                        declaredKind: attachment.kind,
                        declaredContentType: attachment.mimeType
                    )
                    mediaAssetID = asset.id
                    mediaSaved += 1
                } catch {
                    failures.append("Media for message \(message.id) was not archived: \(error.localizedDescription)")
                }
            }
            let senderName = senderNames[message.senderID]
                ?? (message.senderName.isEmpty ? (message.isOutgoing ? "You" : chat.title) : message.senderName)
            let record = ArchivedMessage(
                accountID: accountID,
                chatID: message.chatID,
                messageID: message.id,
                chatTitle: chat.title,
                senderID: message.senderID,
                senderName: senderName,
                text: message.text,
                sentAt: message.date,
                attachmentKind: message.attachment?.kind ?? .none,
                mediaAssetID: mediaAssetID
            )
            do {
                _ = try archive.save(record)
                archived += 1
            } catch {
                failures.append("Message \(message.id) was not archived: \(error.localizedDescription)")
            }
        }
        return ArchiveSaveReport(archived: archived, skipped: skipped, mediaSaved: mediaSaved, failures: failures)
    }

    public func enforce(settings: ArchiveSettings, accountID: UUID) throws -> Int {
        var removed = 0
        if settings.retentionDays > 0 {
            removed += try archive.deleteExpired(accountID: accountID, retentionDays: settings.retentionDays)
        }
        if settings.maxBytes > 0 {
            removed += try archive.enforceLimit(accountID: accountID, maxBytes: settings.maxBytes)
        }
        return removed
    }
}
