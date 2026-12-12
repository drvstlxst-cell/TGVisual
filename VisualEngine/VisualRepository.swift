import Foundation
import TGVisualCore
import TGVisualData

/// The only write path for display-only visual data. This repository never calls
/// Telegram and never mutates TDLib objects.
public actor VisualRepository {
    private let database: SQLiteDatabase
    public private(set) var accountID: UUID

    public init(database: SQLiteDatabase, accountID: UUID) {
        self.database = database
        self.accountID = accountID
    }

    public func switchAccount(_ id: UUID) {
        accountID = id
    }

    // MARK: - Profile

    public func profile() throws -> VisualProfile? {
        try database.query("SELECT * FROM visual_profiles WHERE account_id = ? LIMIT 1;", [accountKey])
            .first
            .map { try RepositorySupport.decode(VisualProfile.self, from: $0) }
    }

    @discardableResult
    public func saveProfile(_ profile: VisualProfile) throws -> VisualProfile {
        var profile = try profile.validated()
        profile.accountID = accountID
        profile.updatedAt = Date()
        if profile.createdAt > profile.updatedAt { profile.createdAt = profile.updatedAt }
        let payload = try RepositorySupport.payload(profile)
        try database.execute("""
        INSERT INTO visual_profiles (id, account_id, display_name, is_demo, payload, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(account_id) DO UPDATE SET
            id = excluded.id,
            display_name = excluded.display_name,
            is_demo = excluded.is_demo,
            payload = excluded.payload,
            updated_at = excluded.updated_at;
        """, [
            .text(profile.id.uuidString.lowercased()), accountKey, .text(profile.displayName),
            .bool(profile.isDemo), .text(payload), .date(profile.createdAt), .date(profile.updatedAt)
        ])
        return profile
    }

    public func deleteProfile() throws {
        try database.execute("DELETE FROM visual_profiles WHERE account_id = ?;", [accountKey])
    }

    // MARK: - Gifts

    public func gifts() throws -> [VisualGift] {
        try database.query("""
        SELECT * FROM visual_gifts WHERE account_id = ? ORDER BY sort_order ASC, created_at ASC;
        """, [accountKey]).map { try RepositorySupport.decode(VisualGift.self, from: $0) }
    }

    @discardableResult
    public func saveGift(_ gift: VisualGift) throws -> VisualGift {
        var gift = try gift.validated()
        gift.accountID = accountID
        gift.updatedAt = Date()
        let payload = try RepositorySupport.payload(gift)
        try database.execute("""
        INSERT INTO visual_gifts (
            id, account_id, title, collection, rarity, sort_order, media_asset_id,
            is_demo, payload, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            title = excluded.title,
            collection = excluded.collection,
            rarity = excluded.rarity,
            sort_order = excluded.sort_order,
            media_asset_id = excluded.media_asset_id,
            is_demo = excluded.is_demo,
            payload = excluded.payload,
            updated_at = excluded.updated_at;
        """, [
            .text(gift.id.uuidString.lowercased()), accountKey, .text(gift.title),
            .text(gift.collection), .text(gift.rarity.rawValue), .int(gift.sortOrder),
            gift.mediaAssetID.map { .text($0.uuidString.lowercased()) } ?? .null,
            .bool(gift.isDemo), .text(payload), .date(gift.createdAt), .date(gift.updatedAt)
        ])
        return gift
    }

    public func deleteGift(id: UUID) throws {
        try database.execute("DELETE FROM visual_gifts WHERE id = ? AND account_id = ?;", [
            .text(id.uuidString.lowercased()), accountKey
        ])
    }

    public func reorderGifts(_ ordered: [VisualGift]) throws {
        try database.transaction {
            for (index, gift) in ordered.enumerated() {
                try database.execute("""
                UPDATE visual_gifts SET sort_order = ?, updated_at = ? WHERE id = ? AND account_id = ?;
                """, [.int(index), .date(Date()), .text(gift.id.uuidString.lowercased()), accountKey])
            }
        }
    }

    // MARK: - Balance & transactions

    public func balance(currency: String = "DEMO_STARS") throws -> VisualBalance? {
        try database.query("""
        SELECT * FROM visual_balances WHERE account_id = ? AND currency = ? AND is_demo = 1 LIMIT 1;
        """, [accountKey, .text(currency)])
            .first
            .map { try RepositorySupport.decode(VisualBalance.self, from: $0) }
    }

    @discardableResult
    public func saveBalance(_ balance: VisualBalance) throws -> VisualBalance {
        var balance = try balance.validated()
        balance.accountID = accountID
        balance.updatedAt = Date()
        let payload = try RepositorySupport.payload(balance)
        try database.execute("""
        INSERT INTO visual_balances (id, account_id, currency, amount, is_demo, payload, created_at, updated_at)
        VALUES (?, ?, ?, ?, 1, ?, ?, ?)
        ON CONFLICT(account_id, currency, is_demo) DO UPDATE SET
            id = excluded.id,
            amount = excluded.amount,
            payload = excluded.payload,
            updated_at = excluded.updated_at;
        """, [
            .text(balance.id.uuidString.lowercased()), accountKey, .text(balance.currency),
            .int(balance.amount), .text(payload), .date(balance.createdAt), .date(balance.updatedAt)
        ])
        return balance
    }

    public func transactions(limit: Int = 200) throws -> [VisualTransaction] {
        try database.query("""
        SELECT * FROM visual_transactions WHERE account_id = ? ORDER BY occurred_at DESC LIMIT ?;
        """, [accountKey, .int(min(max(limit, 1), 2_000))])
            .map { try RepositorySupport.decode(VisualTransaction.self, from: $0) }
    }

    /// Applies a demonstration transaction atomically. A debit can never make the
    /// demonstration balance negative.
    @discardableResult
    public func applyTransaction(_ transaction: VisualTransaction) throws -> (VisualTransaction, VisualBalance) {
        var transaction = try transaction.validated()
        transaction.accountID = accountID
        guard var current = try balance(currency: "DEMO_STARS") else {
            throw AppError.notFound("Demonstration balance")
        }
        guard transaction.balanceID == current.id else {
            throw AppError.conflict("The transaction belongs to a different demonstration balance.")
        }
        let delta: Int
        switch transaction.kind {
        case .credit: delta = transaction.amount
        case .debit: delta = -transaction.amount
        case .adjustment: delta = transaction.amount
        }
        let newAmount = current.amount + delta
        guard newAmount >= 0, newAmount <= 1_000_000_000 else {
            throw ValidationError.outOfRange("Demonstration balance", 0, 1_000_000_000)
        }
        current.amount = newAmount
        current.updatedAt = Date()
        transaction.updatedAt = transaction.createdAt
        let balancePayload = try RepositorySupport.payload(current)
        let txPayload = try RepositorySupport.payload(transaction)

        try database.transaction {
            try database.execute("""
            UPDATE visual_balances SET amount = ?, payload = ?, updated_at = ? WHERE id = ? AND account_id = ?;
            """, [.int(current.amount), .text(balancePayload), .date(current.updatedAt),
                  .text(current.id.uuidString.lowercased()), accountKey])
            try database.execute("""
            INSERT INTO visual_transactions (
                id, account_id, balance_id, kind, amount, occurred_at, is_demo, payload, created_at, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, 1, ?, ?, ?);
            """, [
                .text(transaction.id.uuidString.lowercased()), accountKey,
                .text(current.id.uuidString.lowercased()), .text(transaction.kind.rawValue),
                .int(transaction.amount), .date(transaction.occurredAt), .text(txPayload),
                .date(transaction.createdAt), .date(transaction.updatedAt)
            ])
        }
        return (transaction, current)
    }

    public func deleteTransaction(id: UUID) throws {
        guard let row = try database.query("""
        SELECT * FROM visual_transactions WHERE id = ? AND account_id = ? LIMIT 1;
        """, [.text(id.uuidString.lowercased()), accountKey]).first else {
            throw AppError.notFound("Demonstration transaction")
        }
        let transaction = try RepositorySupport.decode(VisualTransaction.self, from: row)
        guard var current = try balance(currency: "DEMO_STARS") else {
            throw AppError.notFound("Demonstration balance")
        }
        if transaction.kind == .credit {
            current.amount = max(0, current.amount - transaction.amount)
        } else if transaction.kind == .debit {
            current.amount = min(1_000_000_000, current.amount + transaction.amount)
        }
        current.updatedAt = Date()
        let payload = try RepositorySupport.payload(current)
        try database.transaction {
            try database.execute("DELETE FROM visual_transactions WHERE id = ? AND account_id = ?;", [
                .text(id.uuidString.lowercased()), accountKey
            ])
            try database.execute("""
            UPDATE visual_balances SET amount = ?, payload = ?, updated_at = ? WHERE id = ? AND account_id = ?;
            """, [.int(current.amount), .text(payload), .date(current.updatedAt),
                  .text(current.id.uuidString.lowercased()), accountKey])
        }
    }

    public func resetBalance() throws {
        let current = try balance()
        var reset = current ?? VisualBalance(accountID: accountID)
        reset.amount = 0
        reset.updatedAt = Date()
        let payload = try RepositorySupport.payload(reset)
        try database.transaction {
            try database.execute("DELETE FROM visual_transactions WHERE account_id = ?;", [accountKey])
            try database.execute("""
            INSERT INTO visual_balances (id, account_id, currency, amount, is_demo, payload, created_at, updated_at)
            VALUES (?, ?, ?, 0, 1, ?, ?, ?)
            ON CONFLICT(account_id, currency, is_demo) DO UPDATE SET
                amount = 0,
                payload = excluded.payload,
                updated_at = excluded.updated_at;
            """, [
                .text(reset.id.uuidString.lowercased()), accountKey, .text(reset.currency),
                .text(payload), .date(reset.createdAt), .date(reset.updatedAt)
            ])
        }
    }

    // MARK: - Badges & levels

    public func badges() throws -> [VisualBadge] {
        try database.query("SELECT * FROM visual_badges WHERE account_id = ? ORDER BY sort_order ASC;", [accountKey])
            .map { try RepositorySupport.decode(VisualBadge.self, from: $0) }
    }

    @discardableResult
    public func saveBadge(_ badge: VisualBadge) throws -> VisualBadge {
        var badge = try badge.validated()
        badge.accountID = accountID
        badge.updatedAt = Date()
        let payload = try RepositorySupport.payload(badge)
        try database.execute("""
        INSERT INTO visual_badges (id, account_id, sort_order, is_demo, payload, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            sort_order = excluded.sort_order,
            payload = excluded.payload,
            updated_at = excluded.updated_at;
        """, [
            .text(badge.id.uuidString.lowercased()), accountKey, .int(badge.sortOrder),
            .bool(badge.isDemo), .text(payload), .date(badge.createdAt), .date(badge.updatedAt)
        ])
        return badge
    }

    public func deleteBadge(id: UUID) throws {
        try database.execute("DELETE FROM visual_badges WHERE id = ? AND account_id = ?;", [
            .text(id.uuidString.lowercased()), accountKey
        ])
    }

    public func level() throws -> VisualLevel? {
        try database.query("SELECT * FROM visual_levels WHERE account_id = ? LIMIT 1;", [accountKey])
            .first
            .map { try RepositorySupport.decode(VisualLevel.self, from: $0) }
    }

    @discardableResult
    public func saveLevel(_ level: VisualLevel) throws -> VisualLevel {
        var level = try level.validated()
        level.accountID = accountID
        level.updatedAt = Date()
        let payload = try RepositorySupport.payload(level)
        try database.execute("""
        INSERT INTO visual_levels (id, account_id, level, is_demo, payload, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(account_id) DO UPDATE SET
            id = excluded.id,
            level = excluded.level,
            payload = excluded.payload,
            updated_at = excluded.updated_at;
        """, [
            .text(level.id.uuidString.lowercased()), accountKey, .int(level.level),
            .bool(level.isDemo), .text(payload), .date(level.createdAt), .date(level.updatedAt)
        ])
        return level
    }

    public func deleteLevel() throws {
        try database.execute("DELETE FROM visual_levels WHERE account_id = ?;", [accountKey])
    }

    // MARK: - Overrides

    public func overrides(entityType: VisualEntityType? = nil, entityID: UUID? = nil) throws -> [VisualOverride] {
        var sql = "SELECT * FROM visual_overrides WHERE account_id = ?"
        var bindings: [SQLValue] = [accountKey]
        if let entityType {
            sql += " AND entity_type = ?"
            bindings.append(.text(entityType.rawValue))
        }
        if let entityID {
            sql += " AND entity_id = ?"
            bindings.append(.text(entityID.uuidString.lowercased()))
        }
        sql += " ORDER BY created_at ASC;"
        return try database.query(sql, bindings).map { try RepositorySupport.decode(VisualOverride.self, from: $0) }
    }

    @discardableResult
    public func setOverride(_ override: VisualOverride) throws -> VisualOverride {
        var override = override
        override.accountID = accountID
        override.updatedAt = Date()
        let payload = try RepositorySupport.payload(override)
        try database.execute("""
        INSERT INTO visual_overrides (
            id, account_id, entity_type, entity_id, field, value_json, source_type, payload, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(account_id, entity_type, entity_id, field) DO UPDATE SET
            id = excluded.id,
            value_json = excluded.value_json,
            source_type = excluded.source_type,
            payload = excluded.payload,
            updated_at = excluded.updated_at;
        """, [
            .text(override.id.uuidString.lowercased()), accountKey, .text(override.entityType.rawValue),
            .text(override.entityID.uuidString.lowercased()), .text(override.field),
            .text(override.value.jsonString), .text(override.sourceType.rawValue),
            .text(payload), .date(override.createdAt), .date(override.updatedAt)
        ])
        return override
    }

    public func removeOverride(id: UUID) throws {
        try database.execute("DELETE FROM visual_overrides WHERE id = ? AND account_id = ?;", [
            .text(id.uuidString.lowercased()), accountKey
        ])
    }

    public func removeOverrides(entityType: VisualEntityType, entityID: UUID) throws {
        try database.execute("""
        DELETE FROM visual_overrides WHERE account_id = ? AND entity_type = ? AND entity_id = ?;
        """, [accountKey, .text(entityType.rawValue), .text(entityID.uuidString.lowercased())])
    }

    public func clearOverrides() throws {
        try database.execute("DELETE FROM visual_overrides WHERE account_id = ?;", [accountKey])
    }

    // MARK: - History

    @discardableResult
    public func recordHistory(_ entry: VisualHistoryEntry) throws -> VisualHistoryEntry {
        var entry = entry
        entry.accountID = accountID
        let payload = try RepositorySupport.payload(entry)
        try database.execute("""
        INSERT INTO visual_history (
            id, account_id, operation, target_entity_type, entity_id, summary,
            before_json, after_json, payload, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """, [
            .text(entry.id.uuidString.lowercased()), accountKey, .text(entry.operation.rawValue),
            .text(entry.targetEntityType.rawValue), .text(entry.entityID.uuidString.lowercased()),
            .text(entry.summary), entry.beforeJSON.map(SQLValue.text) ?? .null,
            entry.afterJSON.map(SQLValue.text) ?? .null, .text(payload), .date(entry.createdAt)
        ])
        return entry
    }

    public func history(limit: Int = 200) throws -> [VisualHistoryEntry] {
        try database.query("""
        SELECT * FROM visual_history WHERE account_id = ? ORDER BY created_at DESC LIMIT ?;
        """, [accountKey, .int(min(max(limit, 1), 2_000))])
            .map { try RepositorySupport.decode(VisualHistoryEntry.self, from: $0) }
    }

    public func clearHistory() throws {
        try database.execute("DELETE FROM visual_history WHERE account_id = ?;", [accountKey])
    }

    /// Imports already-validated transactions from a backup without recalculating the
    /// balance. The balance row must be restored first.
    public func restoreTransactions(_ transactions: [VisualTransaction]) throws {
        try database.transaction {
            for transaction in transactions {
                var transaction = try transaction.validated()
                transaction.accountID = accountID
                let payload = try RepositorySupport.payload(transaction)
                try database.execute("""
                INSERT OR REPLACE INTO visual_transactions (
                    id, account_id, balance_id, kind, amount, occurred_at, is_demo, payload, created_at, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, 1, ?, ?, ?);
                """, [
                    .text(transaction.id.uuidString.lowercased()), accountKey,
                    .text(transaction.balanceID.uuidString.lowercased()),
                    .text(transaction.kind.rawValue), .int(transaction.amount),
                    .date(transaction.occurredAt), .text(payload),
                    .date(transaction.createdAt), .date(transaction.updatedAt)
                ])
            }
        }
    }

    public func restoreHistory(_ entries: [VisualHistoryEntry]) throws {
        for entry in entries {
            _ = try recordHistory(entry)
        }
    }

    // MARK: - Reset

    /// Resets only display-layer data. Telegram data, settings, themes, presets and
    /// the message archive are untouched.
    public func resetVisualData() throws {
        try database.transaction {
            try database.execute("DELETE FROM visual_overrides WHERE account_id = ?;", [accountKey])
            try database.execute("DELETE FROM visual_history WHERE account_id = ?;", [accountKey])
            try database.execute("DELETE FROM visual_transactions WHERE account_id = ?;", [accountKey])
            try database.execute("DELETE FROM visual_balances WHERE account_id = ?;", [accountKey])
            try database.execute("DELETE FROM visual_gifts WHERE account_id = ?;", [accountKey])
            try database.execute("DELETE FROM visual_badges WHERE account_id = ?;", [accountKey])
            try database.execute("DELETE FROM visual_levels WHERE account_id = ?;", [accountKey])
            try database.execute("DELETE FROM visual_profiles WHERE account_id = ?;", [accountKey])
        }
    }

    public func resetDemoData() throws {
        try database.transaction {
            try database.execute("""
            DELETE FROM demo_messages WHERE chat_id IN (SELECT id FROM demo_chats WHERE account_id = ?);
            """, [accountKey])
            try database.execute("DELETE FROM demo_chats WHERE account_id = ?;", [accountKey])
            try database.execute("DELETE FROM demo_profiles WHERE account_id = ?;", [accountKey])
        }
    }

    private var accountKey: SQLValue {
        .text(accountID.uuidString.lowercased())
    }
}
