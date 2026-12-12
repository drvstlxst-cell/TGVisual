import Foundation

public protocol DateProviding: Sendable {
    var now: Date { get }
}

public struct SystemDateProvider: DateProviding {
    public init() {}
    public var now: Date { Date() }
}

/// Deterministic clock for tests and previews.
public final class FixedDateProvider: DateProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var date: Date

    public init(_ date: Date) {
        self.date = date
    }

    public var now: Date {
        lock.lock()
        defer { lock.unlock() }
        return date
    }

    public func advance(by interval: TimeInterval) {
        lock.lock()
        date = date.addingTimeInterval(interval)
        lock.unlock()
    }
}

public protocol UUIDProviding: Sendable {
    func makeID() -> UUID
}

public struct SystemUUIDProvider: UUIDProviding {
    public init() {}
    public func makeID() -> UUID { UUID() }
}

public struct SequentialUUIDProvider: UUIDProviding, Sendable {
    private let value: UUID

    public init(value: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!) {
        self.value = value
    }

    public func makeID() -> UUID { value }
}

public enum ID {
    public static func make() -> UUID { UUID() }
    public static func stable(prefix: String) -> String {
        "\(prefix)-\(UUID().uuidString.lowercased())"
    }
}
