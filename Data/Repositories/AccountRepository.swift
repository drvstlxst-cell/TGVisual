import Foundation
import TGVisualCore

public final class AccountRepository: @unchecked Sendable {
    private let database: SQLiteDatabase

    public init(database: SQLiteDatabase) {
        self.database = database
    }

    public func activeAccount() throws -> Account? {
        let rows = try database.query("SELECT * FROM accounts WHERE is_active = 1 LIMIT 1;")
        return try rows.first.map(decode)
    }

    public func allAccounts() throws -> [Account] {
        try database.query("SELECT * FROM accounts ORDER BY created_at ASC;").map(decode)
    }

    public func account(id: UUID) throws -> Account? {
        let rows = try database.query("SELECT * FROM accounts WHERE id = ? LIMIT 1;", [.text(id.uuidString.lowercased())])
        return try rows.first.map(decode)
    }

    @discardableResult
    public func ensureLocalAccount(displayName: String = "Local profile") throws -> Account {
        if let active = try activeAccount() { return active }
        let account = Account(displayName: displayName, isActive: true)
        try upsert(account)
        try setActive(account.id)
        return account
    }

    public func upsert(_ account: Account) throws {
        try database.execute("""
        INSERT INTO accounts (id, tdlib_user_id, display_name, phone_masked, username, is_active, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            tdlib_user_id = excluded.tdlib_user_id,
            display_name = excluded.display_name,
            phone_masked = excluded.phone_masked,
            username = excluded.username,
            is_active = excluded.is_active,
            updated_at = excluded.updated_at;
        """, [
            .text(account.id.uuidString.lowercased()),
            account.tdlibUserID.map(SQLValue.integer) ?? .null,
            .text(account.displayName),
            account.phoneMasked.map(SQLValue.text) ?? .null,
            account.username.map(SQLValue.text) ?? .null,
            .bool(account.isActive),
            .date(account.createdAt),
            .date(account.updatedAt)
        ])
    }

    public func setActive(_ id: UUID) throws {
        try database.transaction {
            try database.execute("UPDATE accounts SET is_active = 0, updated_at = ? WHERE is_active = 1;", [.date(Date())])
            try database.execute("UPDATE accounts SET is_active = 1, updated_at = ? WHERE id = ?;", [.date(Date()), .text(id.uuidString.lowercased())])
        }
    }

    public func delete(id: UUID) throws {
        try database.execute("DELETE FROM accounts WHERE id = ?;", [.text(id.uuidString.lowercased())])
    }

    private func decode(_ row: SQLRow) throws -> Account {
        guard let id = row.uuid("id") else {
            throw AppError.database("Account id is malformed.")
        }
        return Account(
            id: id,
            tdlibUserID: row.int64("tdlib_user_id"),
            displayName: row.string("display_name") ?? "Local profile",
            phoneMasked: row.string("phone_masked"),
            username: row.string("username"),
            isActive: row.bool("is_active") ?? false,
            createdAt: row.date("created_at") ?? Date(),
            updatedAt: row.date("updated_at") ?? Date()
        )
    }
}
