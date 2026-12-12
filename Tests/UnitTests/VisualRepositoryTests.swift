import XCTest
import TGVisualCore
import TGVisualData
import TGVisualEngine

final class VisualRepositoryTests: XCTestCase {
    private var env: TestDatabase!
    private var repository: VisualRepository!

    override func setUpWithError() throws {
        env = try TestDatabase()
        repository = VisualRepository(database: env.database, accountID: env.account.id)
    }

    override func tearDownWithError() throws {
        env.tearDown()
        env = nil
        repository = nil
    }

    func testProfileRoundTrip() async throws {
        let profile = VisualProfile(
            accountID: env.account.id,
            displayName: "Local Alice",
            bio: "A local display layer",
            showsVisualPremium: true,
            visualLevel: 12
        )
        _ = try await repository.saveProfile(profile)
        let fetched = try await repository.profile()
        XCTAssertEqual(fetched?.displayName, "Local Alice")
        XCTAssertEqual(fetched?.bio, "A local display layer")
        XCTAssertEqual(fetched?.showsVisualPremium, true)
        XCTAssertEqual(fetched?.sourceType, .localOverride)
    }

    func testGiftOrderingAndDeletion() async throws {
        let first = VisualGift(accountID: env.account.id, title: "First", sortOrder: 2)
        let second = VisualGift(accountID: env.account.id, title: "Second", sortOrder: 1)
        _ = try await repository.saveGift(first)
        _ = try await repository.saveGift(second)
        var gifts = try await repository.gifts()
        XCTAssertEqual(gifts.map(\.title), ["Second", "First"])

        try await repository.deleteGift(id: first.id)
        gifts = try await repository.gifts()
        XCTAssertEqual(gifts.map(\.title), ["Second"])
    }

    func testDemoBalanceTransactionsAreAtomic() async throws {
        let balance = try await repository.saveBalance(VisualBalance(accountID: env.account.id))
        let credit = VisualTransaction(
            accountID: env.account.id,
            balanceID: balance.id,
            kind: .credit,
            amount: 500,
            note: "demo credit"
        )
        let (_, afterCredit) = try await repository.applyTransaction(credit)
        XCTAssertEqual(afterCredit.amount, 500)

        let debit = VisualTransaction(
            accountID: env.account.id,
            balanceID: balance.id,
            kind: .debit,
            amount: 200,
            note: "demo debit"
        )
        let (_, afterDebit) = try await repository.applyTransaction(debit)
        XCTAssertEqual(afterDebit.amount, 300)

        try await repository.deleteTransaction(id: debit.id)
        let afterDelete = try await repository.balance()
        XCTAssertEqual(afterDelete?.amount, 500)
    }

    func testDebitCannotMakeBalanceNegative() async throws {
        let balance = try await repository.saveBalance(VisualBalance(accountID: env.account.id, amount: 10))
        let debit = VisualTransaction(
            accountID: env.account.id,
            balanceID: balance.id,
            kind: .debit,
            amount: 11
        )
        do {
            _ = try await repository.applyTransaction(debit)
            XCTFail("Expected validation to reject an overdraw")
        } catch {
            let current = try await repository.balance()
            XCTAssertEqual(current?.amount, 10)
        }
    }

    func testResetVisualDataLeavesDemoData() async throws {
        _ = try await repository.saveProfile(VisualProfile(accountID: env.account.id, displayName: "X"))
        let demo = DemoRepository(database: env.database, accountID: env.account.id)
        _ = try await demo.saveChat(DemoChat(accountID: env.account.id, title: "Demo"))
        try await repository.resetVisualData()
        let profile = try await repository.profile()
        XCTAssertNil(profile)
        let remaining = try await demo.chats()
        XCTAssertEqual(remaining.count, 1)
    }

    func testHistoryIsPersisted() async throws {
        let entry = VisualHistoryEntry(
            accountID: env.account.id,
            operation: .create,
            entityType: .gift,
            entityID: UUID(),
            afterJSON: "{}",
            summary: "Test"
        )
        _ = try await repository.recordHistory(entry)
        let history = try await repository.history()
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?.operation, .create)
        XCTAssertEqual(history.first?.targetEntityType, .gift)
    }
}
