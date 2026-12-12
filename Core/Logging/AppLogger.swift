import Foundation
import os

public enum LogLevel: Int, Codable, CaseIterable, Sendable {
    case trace = 0
    case debug
    case info
    case notice
    case warning
    case error
    case critical
}

public enum LogCategory: String, CaseIterable, Sendable {
    case app
    case database
    case visualEngine
    case telegram
    case auth
    case media
    case archive
    case backup
    case security
    case ui
    case performance
}

public protocol LogRedacting: Sendable {
    func redact(_ text: String) -> String
}

/// Conservative redaction for logs. It is deliberately applied to every message,
/// including debug builds. Secret values must never be interpolated into a log
/// message in the first place; this is defence in depth.
public struct DefaultLogRedactor: LogRedacting, Sendable {
    public init() {}

    public func redact(_ text: String) -> String {
        var output = text
        let replacements: [(String, String)] = [
            (#"(?i)(api[_-]?hash|auth[_-]?key|token|password|passcode|secret)\s*[:=]\s*[^\s,;]+"#, "$1=<redacted>"),
            (#"\+?\d[\d\s\-()]{7,}\d"#, "<phone-redacted>"),
            (#"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#, "<email-redacted>"),
            (#"\b\d{5,6}\b"#, "<code-redacted>")
        ]
        for (pattern, template) in replacements {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let range = NSRange(output.startIndex..<output.endIndex, in: output)
            output = regex.stringByReplacingMatches(in: output, range: range, withTemplate: template)
        }
        return output
    }
}

public struct NoOpLogRedactor: LogRedacting, Sendable {
    public init() {}
    public func redact(_ text: String) -> String { text }
}

public final class AppLogger: @unchecked Sendable {
    public static let shared = AppLogger()

    private let subsystem: String
    private let redactor: any LogRedacting

    public init(
        subsystem: String = Bundle.main.bundleIdentifier ?? "com.tgvisual.app",
        redactor: any LogRedacting = DefaultLogRedactor()
    ) {
        self.subsystem = subsystem
        self.redactor = redactor
    }

    public func log(
        _ level: LogLevel,
        _ category: LogCategory,
        _ message: @autoclosure () -> String,
        metadata: [String: String] = [:]
    ) {
        guard level != .trace else { return }
        let logger = Logger(subsystem: subsystem, category: category.rawValue)
        let safeMessage = redactor.redact(message())
        let safeMetadata = metadata
            .map { "\($0.key)=\(redactor.redact($0.value))" }
            .sorted()
            .joined(separator: " ")
        let line = safeMetadata.isEmpty ? safeMessage : "\(safeMessage) | \(safeMetadata)"

        switch level {
        case .trace, .debug:
            logger.debug("\(line, privacy: .public)")
        case .info:
            logger.info("\(line, privacy: .public)")
        case .notice:
            logger.notice("\(line, privacy: .public)")
        case .warning:
            logger.warning("\(line, privacy: .public)")
        case .error:
            logger.error("\(line, privacy: .public)")
        case .critical:
            logger.critical("\(line, privacy: .public)")
        }
    }

    public func error(_ category: LogCategory, _ error: Error, context: String = "") {
        let description = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
        log(.error, category, "\(context.isEmpty ? "" : context + ": ")\(description)")
    }
}
