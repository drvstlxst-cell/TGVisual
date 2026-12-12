import Foundation

public enum InputValidation {
    public static func required(_ value: String, field: String, maxLength: Int = 512) throws -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ValidationError.emptyField(field) }
        guard trimmed.count <= maxLength else { throw ValidationError.tooLong(field, max: maxLength) }
        return trimmed
    }

    public static func optional(_ value: String, field: String, maxLength: Int) throws -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard trimmed.count <= maxLength else { throw ValidationError.tooLong(field, max: maxLength) }
        return trimmed
    }

    public static func positiveInt(_ text: String, field: String, max: Int = 1_000_000_000) throws -> Int {
        let normalized = text.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: "")
        guard let value = Int(normalized), value > 0, value <= max else {
            throw ValidationError.invalidAmount
        }
        return value
    }

    public static func nonNegativeInt(_ text: String, field: String, max: Int = 1_000_000_000) throws -> Int {
        let normalized = text.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: "")
        guard let value = Int(normalized), value >= 0, value <= max else {
            throw ValidationError.invalidAmount
        }
        return value
    }

    public static func filenameComponent(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let scalars = value.unicodeScalars.map { allowed.contains($0) ? Character(String($0)) : "_" }
        let result = String(scalars).trimmingCharacters(in: CharacterSet(charactersIn: "._"))
        return result.isEmpty ? "file" : String(result.prefix(96))
    }

    public static func safeRelativePath(_ path: String) -> Bool {
        guard !path.isEmpty, !path.hasPrefix("/") else { return false }
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        return components.allSatisfy { $0 != ".." && $0 != "." && !$0.isEmpty }
    }

    public static func phoneNumber(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let plus = trimmed.hasPrefix("+")
        let digits = trimmed.filter(\.isNumber)
        guard digits.count >= 7, digits.count <= 15 else { return nil }
        return (plus ? "+" : "") + digits
    }
}
