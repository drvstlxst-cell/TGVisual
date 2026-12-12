import Foundation
import TGVisualCore

public actor TelegramMediaManager {
    private let rpc: any TDLibRequesting

    public init(rpc: any TDLibRequesting) {
        self.rpc = rpc
    }

    public struct DownloadedFile: Sendable, Equatable {
        public let fileID: Int32
        public let url: URL
        public let byteSize: Int64

        public init(fileID: Int32, url: URL, byteSize: Int64) {
            self.fileID = fileID
            self.url = url
            self.byteSize = byteSize
        }
    }

    /// Downloads on demand. Media is never fetched eagerly for a whole chat.
    public func download(fileID: Int32, timeout: TimeInterval = 120) async throws -> DownloadedFile {
        _ = try await rpc.request("downloadFile", [
            "file_id": .integer(Int64(fileID)),
            "priority": .integer(8),
            "offset": .integer(0),
            "limit": .integer(0),
            "synchronous": .bool(false)
        ])
        let deadline = Date().addingTimeInterval(max(timeout, 10))
        while Date() < deadline {
            try Task.checkCancellation()
            let response = try await rpc.request("getFile", ["file_id": .integer(Int64(fileID))])
            let local = response["local"]
            if local?["is_downloading_completed"]?.boolValue == true {
                guard let path = local?["path"]?.stringValue, !path.isEmpty else {
                    throw AppError.media("TDLib finished downloading without a local path.")
                }
                return DownloadedFile(
                    fileID: fileID,
                    url: URL(fileURLWithPath: path),
                    byteSize: local?["downloaded_size"]?.int64Value ?? 0
                )
            }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        throw AppError.media("The download timed out.")
    }

    public func cancel(fileID: Int32) async {
        _ = try? await rpc.request("cancelDownloadFile", [
            "file_id": .integer(Int64(fileID)),
            "only_if_pending": .bool(true)
        ])
    }

    public func localPath(fileID: Int32) async throws -> URL? {
        let response = try await rpc.request("getFile", ["file_id": .integer(Int64(fileID))])
        guard response["local"]?["is_downloading_completed"]?.boolValue == true,
              let path = response["local"]?["path"]?.stringValue,
              !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path)
    }
}
