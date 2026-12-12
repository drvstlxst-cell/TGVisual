import Foundation

public protocol TDLibRequesting: Sendable {
    func request(_ method: String, _ parameters: [String: TDLibValue]) async throws -> TDLibValue
}

extension TDLibManager: TDLibRequesting {}
extension TDLibClient: TDLibRequesting {}
