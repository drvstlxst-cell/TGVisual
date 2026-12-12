import XCTest
import TGVisualCore
import TGVisualData

final class DatabaseSchemaTests: XCTestCase {
    func testAllRequiredTablesExist() throws {
        let database = try SQLiteDatabase(path: ":memory:")
        defer { database.close() }
        try DatabaseMigrator(database: database).migrate()

        let required = [
            "accounts", "visual_profiles", "visual_gifts", "visual_balances",
            "visual_transactions", "visual_badges", "visual_levels", "visual_overrides",
            "visual_history", "message_archive", "demo_chats", "demo_messages",
            "themes", "presets", "media_assets", "app_settings", "demo_profiles"
        ]
        let rows = try database.query("SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name;")
        let names = Set(rows.compactMap { $0.string("name") })
        for table in required {
            XCTAssertTrue(names.contains(table), "Missing table \(table)")
        }
        let integrityOK = try database.integrityCheck()
        XCTAssertTrue(integrityOK)
    }

    func testMigrationIsIdempotent() throws {
        let database = try SQLiteDatabase(path: ":memory:")
        defer { database.close() }
        let migrator = DatabaseMigrator(database: database)
        XCTAssertEqual(try migrator.migrate(), DatabaseSchema.currentVersion)
        XCTAssertEqual(try migrator.migrate(), DatabaseSchema.currentVersion)
        XCTAssertEqual(try migrator.currentVersion(), DatabaseSchema.currentVersion)
    }

    func testRollbackRestoresPreviousState() throws {
        let database = try SQLiteDatabase(path: ":memory:")
        defer { database.close() }
        try DatabaseMigrator(database: database).migrate()
        let accounts = AccountRepository(database: database)
        let account = try accounts.ensureLocalAccount()
        do {
            try database.transaction {
                try database.execute("UPDATE accounts SET display_name = 'Changed' WHERE id = ?;", [
                    .text(account.id.uuidString.lowercased())
                ])
                throw AppError.database("force rollback")
            }
            XCTFail("Expected the transaction to throw")
        } catch {
            let current = try accounts.account(id: account.id)
            XCTAssertEqual(current?.displayName, account.displayName)
        }
    }

    func testForeignKeysRejectOrphanGift() throws {
        let database = try SQLiteDatabase(path: ":memory:")
        defer { database.close() }
        try DatabaseMigrator(database: database).migrate()
        XCTAssertThrowsError(try database.execute("""
        INSERT INTO visual_gifts (id, account_id, title, collection, rarity, sort_order, is_demo, payload, created_at, updated_at)
        VALUES ('00000000-0000-0000-0000-000000000099', 'missing-account', 'Orphan', 'x', 'common', 0, 1, '{}', 0, 0);
        """))
    }
}
