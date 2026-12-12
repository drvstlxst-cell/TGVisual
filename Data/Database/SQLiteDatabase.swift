import Foundation
import SQLite3
import TGVisualCore

public enum DatabaseError: Error, LocalizedError, Sendable {
    case openFailed(String)
    case prepareFailed(String)
    case stepFailed(String)
    case bindFailed(String)
    case closed
    case transactionFailed(String)
    case integrityCheckFailed(String)
    case corrupt(String)

    public var errorDescription: String? {
        switch self {
        case .openFailed(let message): "Could not open the local database: \(message)"
        case .prepareFailed(let message): "Database statement could not be prepared: \(message)"
        case .stepFailed(let message): "Database operation failed: \(message)"
        case .bindFailed(let message): "Database parameter binding failed: \(message)"
        case .closed: "The local database is closed."
        case .transactionFailed(let message): "The database transaction failed: \(message)"
        case .integrityCheckFailed(let message): "The database failed its integrity check: \(message)"
        case .corrupt(let message): "The local database is corrupted: \(message)"
        }
    }
}

public enum SQLValue: Equatable, Sendable {
    case null
    case integer(Int64)
    case real(Double)
    case text(String)
    case blob(Data)

    public static func int(_ value: Int) -> SQLValue { .integer(Int64(value)) }
    public static func bool(_ value: Bool) -> SQLValue { .integer(value ? 1 : 0) }
    public static func date(_ value: Date) -> SQLValue { .real(value.timeIntervalSince1970) }

    public var stringValue: String? {
        switch self {
        case .text(let value): value
        case .integer(let value): String(value)
        case .real(let value): String(value)
        case .blob(let data): String(data: data, encoding: .utf8)
        case .null: nil
        }
    }
}

public struct SQLRow: Sendable {
    public let values: [String: SQLValue]

    public init(values: [String: SQLValue]) {
        self.values = values
    }

    public subscript(_ column: String) -> SQLValue? {
        values[column]
    }

    public func string(_ column: String) -> String? {
        values[column]?.stringValue
    }

    public func requiredString(_ column: String) throws -> String {
        guard let value = string(column) else { throw DatabaseError.corrupt("Missing column \(column)") }
        return value
    }

    public func int64(_ column: String) -> Int64? {
        switch values[column] {
        case .integer(let value): value
        case .real(let value): Int64(value)
        case .text(let value): Int64(value)
        default: nil
        }
    }

    public func int(_ column: String) -> Int? {
        int64(column).map(Int.init)
    }

    public func double(_ column: String) -> Double? {
        switch values[column] {
        case .real(let value): value
        case .integer(let value): Double(value)
        case .text(let value): Double(value)
        default: nil
        }
    }

    public func bool(_ column: String) -> Bool? {
        int64(column).map { $0 != 0 }
    }

    public func data(_ column: String) -> Data? {
        switch values[column] {
        case .blob(let data): data
        case .text(let string): string.data(using: .utf8)
        default: nil
        }
    }

    public func date(_ column: String) -> Date? {
        if let interval = double(column) {
            return Date(timeIntervalSince1970: interval)
        }
        if let text = string(column) {
            return DateCoding.date(from: text)
        }
        return nil
    }

    public func uuid(_ column: String) -> UUID? {
        guard let text = string(column) else { return nil }
        return UUID(uuidString: text)
    }
}

public final class SQLiteDatabase: @unchecked Sendable {
    public let path: String
    private var handle: OpaquePointer?
    private let lock = NSRecursiveLock()
    private var savepointCounter = 0

    public init(path: String) throws {
        self.path = path
        var database: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let status = path.withCString { sqlite3_open_v2($0, &database, flags, nil) }
        guard status == SQLITE_OK, let database else {
            let message = database.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown SQLite error"
            if let database { sqlite3_close_v2(database) }
            throw DatabaseError.openFailed(message)
        }
        self.handle = database
        try executeScript("""
        PRAGMA foreign_keys = ON;
        PRAGMA busy_timeout = 5000;
        PRAGMA journal_mode = WAL;
        PRAGMA synchronous = NORMAL;
        PRAGMA secure_delete = ON;
        """)
    }

    deinit {
        if let handle {
            sqlite3_close_v2(handle)
        }
    }

    public var isOpen: Bool {
        lock.lock()
        defer { lock.unlock() }
        return handle != nil
    }

    public func close() {
        lock.lock()
        defer { lock.unlock() }
        if let handle {
            sqlite3_close_v2(handle)
            self.handle = nil
        }
    }

    public func execute(_ sql: String, _ bindings: [SQLValue] = []) throws {
        try locked {
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            try bind(bindings, to: statement)
            let status = sqlite3_step(statement)
            guard status == SQLITE_DONE || status == SQLITE_ROW else {
                throw DatabaseError.stepFailed(lastErrorMessage())
            }
        }
    }

    public func executeScript(_ sql: String) throws {
        try locked {
            guard let handle else { throw DatabaseError.closed }
            var errorPointer: UnsafeMutablePointer<CChar>?
            let status = sql.withCString { sqlite3_exec(handle, $0, nil, nil, &errorPointer) }
            if status != SQLITE_OK {
                let message = errorPointer.map { String(cString: $0) } ?? lastErrorMessage()
                sqlite3_free(errorPointer)
                throw DatabaseError.stepFailed(message)
            }
            sqlite3_free(errorPointer)
        }
    }

    public func query(_ sql: String, _ bindings: [SQLValue] = []) throws -> [SQLRow] {
        try locked {
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            try bind(bindings, to: statement)
            var rows: [SQLRow] = []
            while true {
                let status = sqlite3_step(statement)
                if status == SQLITE_DONE { break }
                guard status == SQLITE_ROW else {
                    throw DatabaseError.stepFailed(lastErrorMessage())
                }
                let count = sqlite3_column_count(statement)
                var values: [String: SQLValue] = [:]
                for index in 0..<count {
                    let name = String(cString: sqlite3_column_name(statement, index))
                    values[name] = columnValue(statement, index)
                }
                rows.append(SQLRow(values: values))
            }
            return rows
        }
    }

    public func scalarInt(_ sql: String, _ bindings: [SQLValue] = []) throws -> Int64? {
        try query(sql, bindings).first?.int64("value")
    }

    public func transaction<T>(_ body: () throws -> T) throws -> T {
        lock.lock()
        defer { lock.unlock() }
        savepointCounter += 1
        let name = "tgv_sp_\(savepointCounter)"
        try executeScript("SAVEPOINT \(name);")
        do {
            let value = try body()
            try executeScript("RELEASE SAVEPOINT \(name);")
            return value
        } catch {
            try? executeScript("ROLLBACK TO SAVEPOINT \(name); RELEASE SAVEPOINT \(name);")
            throw error
        }
    }

    /// Runs SQLite's built-in integrity check and `foreign_key_check`.
    public func integrityCheck() throws -> Bool {
        let rows = try query("PRAGMA integrity_check;")
        let values = rows.compactMap { $0.string("integrity_check") }
        guard values == ["ok"] else {
            throw DatabaseError.integrityCheckFailed(values.joined(separator: "; "))
        }
        let foreignKeyRows = try query("PRAGMA foreign_key_check;")
        guard foreignKeyRows.isEmpty else {
            throw DatabaseError.integrityCheckFailed("foreign key violations: \(foreignKeyRows.count)")
        }
        return true
    }

    public func vacuum() throws {
        try executeScript("VACUUM;")
    }

    // MARK: - Private

    private func locked<T>(_ body: () throws -> T) throws -> T {
        lock.lock()
        defer { lock.unlock() }
        guard handle != nil else { throw DatabaseError.closed }
        return try body()
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        guard let handle else { throw DatabaseError.closed }
        var statement: OpaquePointer?
        let status = sql.withCString { sqlite3_prepare_v2(handle, $0, -1, &statement, nil) }
        guard status == SQLITE_OK, let statement else {
            throw DatabaseError.prepareFailed(lastErrorMessage())
        }
        return statement
    }

    private func bind(_ values: [SQLValue], to statement: OpaquePointer) throws {
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            let status: Int32
            switch value {
            case .null:
                status = sqlite3_bind_null(statement, index)
            case .integer(let number):
                status = sqlite3_bind_int64(statement, index, number)
            case .real(let number):
                status = sqlite3_bind_double(statement, index, number)
            case .text(let text):
                status = text.withCString { sqlite3_bind_text(statement, index, $0, -1, sqliteTransient) }
            case .blob(let data):
                status = data.withUnsafeBytes { buffer in
                    sqlite3_bind_blob(statement, index, buffer.baseAddress, Int32(buffer.count), sqliteTransient)
                }
            }
            guard status == SQLITE_OK else {
                throw DatabaseError.bindFailed(lastErrorMessage())
            }
        }
    }

    private var sqliteTransient: sqlite3_destructor_type {
        unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    }

    private func columnValue(_ statement: OpaquePointer, _ index: Int32) -> SQLValue {
        switch sqlite3_column_type(statement, index) {
        case SQLITE_INTEGER:
            return .integer(sqlite3_column_int64(statement, index))
        case SQLITE_FLOAT:
            return .real(sqlite3_column_double(statement, index))
        case SQLITE_TEXT:
            guard let text = sqlite3_column_text(statement, index) else { return .null }
            return .text(String(cString: text))
        case SQLITE_BLOB:
            let count = Int(sqlite3_column_bytes(statement, index))
            guard let bytes = sqlite3_column_blob(statement, index), count > 0 else {
                return .blob(Data())
            }
            return .blob(Data(bytes: bytes, count: count))
        default:
            return .null
        }
    }

    private func lastErrorMessage() -> String {
        guard let handle else { return "database is closed" }
        return String(cString: sqlite3_errmsg(handle))
    }
}

public enum DatabaseLocation {
    public static func applicationSupport(filename: String) throws -> URL {
        let fileManager = FileManager.default
        let base = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = base.appendingPathComponent("TGVisual", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(filename, isDirectory: false)
    }

    public static func temporary(filename: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("TGVisualTests", isDirectory: true)
            .appendingPathComponent("\(UUID().uuidString)-\(filename)", isDirectory: false)
    }
}
