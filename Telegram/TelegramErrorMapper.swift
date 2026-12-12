import Foundation
import TGVisualCore

public enum TelegramErrorMapper {
    public static func map(_ error: Error, operation: String) -> AppError {
        if let appError = error as? AppError {
            return appError
        }
        if let telegram = error as? TelegramError {
            if telegram.isFloodWait {
                return .telegram("Telegram rate limit reached. Wait before trying again.")
            }
            if telegram.code == 401 {
                return .telegram("Telegram rejected the authorization. Check the code or password and try again.")
            }
            if telegram.code == 404 {
                return .notFound(operation)
            }
            return .telegram(telegram.message)
        }
        if error is URLError {
            return .telegram("The network is unavailable. Check your connection and retry.")
        }
        if error is CancellationError {
            return .cancelled
        }
        return .telegram("\(operation) failed: \(error.localizedDescription)")
    }

    public static func userMessage(for error: Error) -> String {
        map(error, operation: "Telegram request").errorDescription ?? "Telegram request failed."
    }
}
