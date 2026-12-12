import Foundation
import TGVisualCore
import TGVisualData
import TGVisualTelegram
import XCTest

struct TestDatabase {
    let database: SQLiteDatabase
    let account: Account
    let accountRepository: AccountRepository

    init() throws {
        database = try SQLiteDatabase(path: ":memory:")
        try DatabaseMigrator(database: database).migrate()
        accountRepository = AccountRepository(database: database)
        account = try accountRepository.ensureLocalAccount(displayName: "Test account")
    }

    func tearDown() {
        database.close()
    }
}

private final class FixtureBundleToken {}

enum FixtureLoader {
    static func data(_ name: String) throws -> Data {
        let bundle: Bundle
        #if SWIFT_PACKAGE
        bundle = Bundle.module
        #else
        bundle = Bundle(for: FixtureBundleToken.self)
        #endif
        let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")
            ?? bundle.url(forResource: name, withExtension: "json")
        guard let url else {
            throw AppError.notFound("fixture \(name).json")
        }
        return try Data(contentsOf: url)
    }

    static func value(_ name: String) throws -> TDLibValue {
        try TDLibJSON.decode(String(decoding: data(name), as: UTF8.self))
    }
}
