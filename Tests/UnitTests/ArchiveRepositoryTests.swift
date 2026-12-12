import XCTest
import TGVisualCore
import TGVisualData
import TGVisualEngine

final class ArchiveRepositoryTests: XCTestCase {
    private var env: TestDatabase!
    private var archive: ArchiveRepository!

    override func setUpWithError() throws {
        env = try TestDatabase()
        archive = ArchiveRepository(database: env.database)
    }

    override func tearDownWithError() throws {
        env.tearDown()
        env = nil
        archive = nil
    }

    private func message(
        id: Int64,
        text: String,
        kind: AttachmentKind = .none,
        sender: String = "Alice",
        date: Date = Date(),
        savedAt: Date? = nil
    ) -> ArchivedMessage {
        ArchivedMessage(
            accountID: env.account.id,
            chatID: 42,
            messageID: id,
            chatTitle: "Archive Chat",
            senderID: 7,
            senderName: sender,
            text: text,
            sentAt: date,
            savedAt: savedAt ?? date,
            attachmentKind: kind
        )
    }

    func testSaveIsIdempotentByTelegramMessageID() throws {
        _ = try archive.save(message(id: 1, text: "first"))
        _ = try archive.save(message(id: 1, text: "updated"))
        let messages = try archive.messages(accountID: env.account.id)
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages.first?.text, "updated")
    }

    func testFilterBySenderAndAttachment() throws {
        _ = try archive.save(message(id: 1, text: "photo", kind: .image, sender: "Alice"))
        _ = try archive.save(message(id: 2, text: "voice", kind: .voice, sender: "Bob"))
        let alice = try archive.messages(
            accountID: env.account.id,
            filter: ArchiveFilter(senderName: "Alice")
        )
        XCTAssertEqual(alice.map(\.messageID), [1])
        let images = try archive.messages(
            accountID: env.account.id,
            filter: ArchiveFilter(attachmentKind: .image)
        )
        XCTAssertEqual(images.map(\.messageID), [1])
    }

    func testSearchEscapesLikeWildcards() throws {
        _ = try archive.save(message(id: 1, text: "100% real"))
        _ = try archive.save(message(id: 2, text: "ordinary"))
        let results = try archive.messages(
            accountID: env.account.id,
            filter: ArchiveFilter(searchText: "100%")
        )
        XCTAssertEqual(results.map(\.messageID), [1])
    }

    func testRetentionRemovesOldEntries() throws {
        let old = Date().addingTimeInterval(-400 * 86_400)
        _ = try archive.save(message(id: 1, text: "old", date: old, savedAt: old))
        _ = try archive.save(message(id: 2, text: "new"))
        let removed = try archive.deleteExpired(accountID: env.account.id, retentionDays: 365)
        XCTAssertEqual(removed, 1)
        XCTAssertEqual(try archive.messages(accountID: env.account.id).map(\.messageID), [2])
    }

    func testSizeLimitRemovesOldestFirst() throws {
        _ = try archive.save(message(id: 1, text: String(repeating: "a", count: 800), date: Date().addingTimeInterval(-100)))
        _ = try archive.save(message(id: 2, text: String(repeating: "b", count: 800), date: Date()))
        _ = try archive.enforceLimit(accountID: env.account.id, maxBytes: 900)
        let remaining = try archive.messages(accountID: env.account.id)
        XCTAssertEqual(remaining.map(\.messageID), [2])
    }

    func testDeleteAllOnlyDeletesThisAccount() throws {
        _ = try archive.save(message(id: 1, text: "one"))
        let other = try env.accountRepository.ensureLocalAccount()
        // `ensureLocalAccount` returns the existing active account, so create a second
        // explicit account to verify account isolation.
        let second = Account(displayName: "Second")
        try env.accountRepository.upsert(second)
        let otherMessage = ArchivedMessage(
            accountID: second.id,
            chatID: 99,
            messageID: 5,
            chatTitle: "Other",
            senderID: 1,
            senderName: "Other",
            text: "keep me",
            sentAt: Date()
        )
        _ = try archive.save(otherMessage)
        try archive.deleteAll(accountID: env.account.id)
        XCTAssertEqual(try archive.messages(accountID: second.id).count, 1)
        XCTAssertEqual(other.id, env.account.id)
    }
}
