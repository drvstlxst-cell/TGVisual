import CoreFoundation
import Foundation
import TGVisualCore

/// A JSON value used at the TDLib boundary. Keeping this type separate from the
/// domain models prevents TDLib's wire format from leaking into the UI.
public enum TDLibValue: Sendable, Equatable {
    case null
    case bool(Bool)
    case integer(Int64)
    case double(Double)
    case string(String)
    case array([TDLibValue])
    case object([String: TDLibValue])

    public static func int(_ value: Int) -> TDLibValue {
        .integer(Int64(value))
    }

    public static func from(_ any: Any) -> TDLibValue {
        switch any {
        case is NSNull:
            return .null
        case let value as Bool:
            return .bool(value)
        case let value as Int:
            return .integer(Int64(value))
        case let value as Int64:
            return .integer(value)
        case let value as NSNumber:
            if CFGetTypeID(value) == CFBooleanGetTypeID() { return .bool(value.boolValue) }
            let double = value.doubleValue
            if double.rounded() == double, double >= Double(Int64.min), double <= Double(Int64.max) {
                return .integer(value.int64Value)
            }
            return .double(double)
        case let value as Double:
            return .double(value)
        case let value as String:
            return .string(value)
        case let value as [Any]:
            return .array(value.map(TDLibValue.from))
        case let value as [String: Any]:
            return .object(value.mapValues(TDLibValue.from))
        default:
            return .string(String(describing: any))
        }
    }

    public func toJSONObject() -> Any {
        switch self {
        case .null: NSNull()
        case .bool(let value): value
        case .integer(let value): NSNumber(value: value)
        case .double(let value): NSNumber(value: value)
        case .string(let value): value
        case .array(let values): values.map { $0.toJSONObject() }
        case .object(let values): values.mapValues { $0.toJSONObject() }
        }
    }

    public subscript(_ key: String) -> TDLibValue? {
        guard case .object(let values) = self else { return nil }
        return values[key]
    }

    public var objectValue: [String: TDLibValue]? {
        guard case .object(let value) = self else { return nil }
        return value
    }

    public var arrayValue: [TDLibValue]? {
        guard case .array(let value) = self else { return nil }
        return value
    }

    public var stringValue: String? {
        guard case .string(let value) = self else { return nil }
        return value
    }

    public var int64Value: Int64? {
        switch self {
        case .integer(let value): value
        case .double(let value): Int64(value)
        case .string(let value): Int64(value)
        default: nil
        }
    }

    public var intValue: Int? {
        int64Value.map(Int.init)
    }

    public var doubleValue: Double? {
        switch self {
        case .double(let value): value
        case .integer(let value): Double(value)
        case .string(let value): Double(value)
        default: nil
        }
    }

    public var boolValue: Bool? {
        switch self {
        case .bool(let value): value
        case .integer(let value): value != 0
        default: nil
        }
    }

    public func typeName() -> String? {
        self["@type"]?.stringValue
    }
}

public enum TDLibJSON {
    public static func encode(_ object: [String: TDLibValue]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: object.mapValues { $0.toJSONObject() }, options: [])
        guard let string = String(data: data, encoding: .utf8) else {
            throw AppError.telegram("TDLib request could not be encoded.")
        }
        return string
    }

    public static func decode(_ string: String) throws -> TDLibValue {
        guard let data = string.data(using: .utf8) else {
            throw AppError.telegram("TDLib returned a non-UTF-8 response.")
        }
        return TDLibValue.from(try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]))
    }
}
