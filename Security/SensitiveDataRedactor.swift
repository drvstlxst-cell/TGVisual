import Foundation
import TGVisualCore

public struct SensitiveDataRedactor: LogRedacting, Sendable {
    private let redactor: DefaultLogRedactor

    public init() {
        self.redactor = DefaultLogRedactor()
    }

    public func redact(_ text: String) -> String {
        redactor.redact(text)
    }

    public func redactMetadata(_ metadata: [String: String]) -> [String: String] {
        metadata.mapValues(redact)
    }

    public func safeDescription(of error: Error) -> String {
        let raw = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
        return redact(raw)
    }
}
