import Foundation
import TGVisualCore

public enum RepositorySupport {
    public static func payload<T: Encodable>(_ value: T) throws -> String {
        do {
            return try JSONCoding.string(value)
        } catch {
            throw AppError.database("Could not encode local data: \(error.localizedDescription)")
        }
    }

    public static func decode<T: Decodable>(_ type: T.Type, from row: SQLRow, column: String = "payload") throws -> T {
        guard let text = row.string(column) else {
            throw AppError.database("A required local-data column is missing.")
        }
        do {
            return try JSONCoding.decodeString(type, from: text)
        } catch {
            throw AppError.database("Stored local data is unreadable: \(error.localizedDescription)")
        }
    }

    static func date(_ date: Date) -> SQLValue { .date(date) }

    static func bound(_ value: Int, _ lower: Int, _ upper: Int) -> Int {
        min(max(value, lower), upper)
    }
}
