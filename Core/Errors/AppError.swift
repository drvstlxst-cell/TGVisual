import Foundation

public enum ValidationError: Error, Equatable, LocalizedError, Sendable {
    case emptyField(String)
    case tooLong(String, max: Int)
    case outOfRange(String, Double, Double)
    case invalidColor
    case invalidAmount
    case invalidPhone
    case invalidURL
    case unsupportedFileType(String)
    case fileTooLarge(maxBytes: Int)
    case filenameUnsafe
    case invalidBackup(String)

    public var errorDescription: String? {
        switch self {
        case .emptyField(let field): "\(field) cannot be empty."
        case .tooLong(let field, let max): "\(field) must be at most \(max) characters."
        case .outOfRange(let field, let min, let max): "\(field) must be between \(min) and \(max)."
        case .invalidColor: "The color must be a valid #RRGGBB or #RRGGBBAA value."
        case .invalidAmount: "Enter a valid whole-number amount."
        case .invalidPhone: "Enter a valid international phone number."
        case .invalidURL: "The URL is invalid."
        case .unsupportedFileType(let type): "The file type \(type) is not supported."
        case .fileTooLarge(let maxBytes): "The file exceeds the \(maxBytes / 1_024 / 1_024) MiB limit."
        case .filenameUnsafe: "The filename contains unsupported characters."
        case .invalidBackup(let reason): "The backup is invalid: \(reason)"
        }
    }
}

public enum AppError: Error, LocalizedError, Sendable {
    case configuration(String)
    case database(String)
    case notFound(String)
    case conflict(String)
    case validation(ValidationError)
    case security(String)
    case media(String)
    case archive(String)
    case backup(String)
    case telegram(String)
    case unavailable(String)
    case cancelled
    case unknown(String)

    public var errorDescription: String? {
        switch self {
        case .configuration(let message): "Configuration error: \(message)"
        case .database(let message): "Local database error: \(message)"
        case .notFound(let what): "\(what) was not found."
        case .conflict(let message): "Conflict: \(message)"
        case .validation(let error): error.errorDescription
        case .security(let message): "Security error: \(message)"
        case .media(let message): "Media error: \(message)"
        case .archive(let message): "Archive error: \(message)"
        case .backup(let message): "Backup error: \(message)"
        case .telegram(let message): message
        case .unavailable(let message): message
        case .cancelled: "The operation was cancelled."
        case .unknown(let message): "Unexpected error: \(message)"
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .configuration:
            "Review README.md and Config/Local.xcconfig."
        case .database:
            "Relaunch the app. If the problem persists, export a diagnostic report and reset local data from Settings."
        case .security:
            "Check device passcode and Keychain availability."
        case .backup:
            "Verify the file was produced by TG VISUAL and was not modified."
        case .telegram:
            "Check your connection and try again."
        case .unavailable:
            "This feature is not available in the current build."
        default:
            nil
        }
    }
}

public struct AppErrorPayload: Error, LocalizedError, Sendable {
    public let code: String
    public let message: String
    public let underlying: String?

    public init(code: String, message: String, underlying: String? = nil) {
        self.code = code
        self.message = message
        self.underlying = underlying
    }

    public var errorDescription: String? { message }
}
