import Foundation
import TGVisualCore
import TGVisualData

/// Templates for Demo Studio. Nothing is persisted until the user explicitly taps
/// Save, and every returned object is a `demoObject`.
public struct DemoDataProvider: Sendable {
    public init() {}

    public func starterProfile(accountID: UUID) -> DemoProfile {
        DemoProfile(
            accountID: accountID,
            displayName: "Avery Demo",
            username: "avery_demo",
            bio: "Demonstration profile created in TG VISUAL. Not a Telegram account.",
            showsPremium: true,
            level: 27,
            badgeText: "DEMO"
        )
    }

    public func starterChat(accountID: UUID) -> DemoChat {
        DemoChat(
            accountID: accountID,
            title: "Demo Studio",
            participantName: "Avery Demo",
            participantUsername: "@avery_demo"
        )
    }

    public func starterMessages(chatID: UUID, now: Date = Date()) -> [DemoMessage] {
        [
            DemoMessage(
                chatID: chatID,
                isOutgoing: false,
                senderName: "Avery Demo",
                text: "This is a demonstration conversation. It is stored only on this device.",
                sentAt: now.addingTimeInterval(-3_600),
                attachmentKind: .none
            ),
            DemoMessage(
                chatID: chatID,
                isOutgoing: true,
                senderName: "You",
                text: "Every export keeps the DEMO watermark visible.",
                sentAt: now.addingTimeInterval(-3_480),
                attachmentKind: .none
            )
        ]
    }

    public func giftTemplates(accountID: UUID) -> [VisualGift] {
        [
            VisualGift(
                accountID: accountID,
                title: "Demo Crystal",
                description: "A fictitious collectible used to preview the gift gallery.",
                collection: "Studio Samples",
                rarity: .rare,
                demoValue: 250,
                quantity: 1,
                sortOrder: 0
            ),
            VisualGift(
                accountID: accountID,
                title: "Demo Ember",
                description: "A fictitious animated gift preview.",
                collection: "Studio Samples",
                rarity: .epic,
                demoValue: 900,
                quantity: 2,
                sortOrder: 1
            )
        ]
    }
}
