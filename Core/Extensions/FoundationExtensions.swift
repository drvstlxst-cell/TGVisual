import Foundation

public extension Date {
    var tgRelativeDescription: String {
        let calendar = Calendar.current
        let now = Date()
        if calendar.isDateInToday(self) {
            return formatted(date: .omitted, time: .shortened)
        }
        if calendar.isDateInYesterday(self) {
            return "Yesterday"
        }
        if let days = calendar.dateComponents([.day], from: self, to: now).day, days < 7 {
            return formatted(.dateTime.weekday(.abbreviated))
        }
        if calendar.component(.year, from: self) == calendar.component(.year, from: now) {
            return formatted(.dateTime.day().month(.abbreviated))
        }
        return formatted(date: .numeric, time: .omitted)
    }

    var tgFullDescription: String {
        formatted(date: .long, time: .shortened)
    }

    var tgArchiveTimestamp: String {
        ISO8601DateFormatter().string(from: self)
    }
}

public extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    var nilIfBlank: String? {
        let value = trimmed
        return value.isEmpty ? nil : value
    }

    func truncated(_ limit: Int) -> String {
        count <= limit ? self : String(prefix(max(0, limit - 1))) + "…"
    }
}
