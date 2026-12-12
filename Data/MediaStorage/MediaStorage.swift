import CryptoKit
import Foundation
import TGVisualCore
import TGVisualSecurity

public final class MediaStorage: @unchecked Sendable {
    public let rootURL: URL
    private let assets: MediaAssetRepository
    private let fileManager: FileManager
    private let maximumBytes: Int

    public init(
        rootURL: URL,
        assets: MediaAssetRepository,
        maximumBytes: Int = 25 * 1_024 * 1_024,
        fileManager: FileManager = .default
    ) throws {
        self.rootURL = rootURL
        self.assets = assets
        self.maximumBytes = maximumBytes
        self.fileManager = fileManager
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
    }

    public func importFile(
        at sourceURL: URL,
        declaredKind: AttachmentKind? = nil,
        declaredContentType: String? = nil
    ) throws -> (MediaAsset, URL) {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        let inspected = try MediaFileInspector.inspect(
            url: sourceURL,
            maximumBytes: maximumBytes,
            declaredKind: declaredKind,
            declaredContentType: declaredContentType
        )
        let id = UUID()
        let filename = "\(id.uuidString.lowercased()).\(InputValidation.filenameComponent(inspected.suggestedExtension))"
        let destination = rootURL.appendingPathComponent(filename, isDirectory: false)
        guard destination.standardizedFileURL.path.hasPrefix(rootURL.standardizedFileURL.path) else {
            throw ValidationError.filenameUnsafe
        }
        do {
            try fileManager.copyItem(at: sourceURL, to: destination)
            let copiedSize = (try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard copiedSize == inspected.byteSize else {
                throw AppError.media("The imported file changed while it was being copied.")
            }
            #if os(iOS)
            try? fileManager.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: destination.path
            )
            #endif
            let asset = MediaAsset(
                id: id,
                kind: inspected.kind,
                relativePath: filename,
                contentTypeIdentifier: inspected.contentTypeIdentifier,
                byteSize: inspected.byteSize,
                sha256: inspected.sha256
            )
            do {
                try assets.upsert(asset)
            } catch {
                try? fileManager.removeItem(at: destination)
                throw error
            }
            return (asset, destination)
        } catch {
            try? fileManager.removeItem(at: destination)
            throw error
        }
    }

    public func url(for asset: MediaAsset) throws -> URL {
        guard InputValidation.safeRelativePath(asset.relativePath) else {
            throw ValidationError.filenameUnsafe
        }
        let url = rootURL.appendingPathComponent(asset.relativePath, isDirectory: false)
        guard url.standardizedFileURL.path.hasPrefix(rootURL.standardizedFileURL.path) else {
            throw ValidationError.filenameUnsafe
        }
        return url
    }

    public func delete(_ asset: MediaAsset) throws {
        let url = try url(for: asset)
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
        try assets.delete(id: asset.id)
    }

    public func deleteAll() throws {
        if fileManager.fileExists(atPath: rootURL.path) {
            try fileManager.removeItem(at: rootURL)
        }
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
    }

    /// Installs a media file from a verified backup. The checksum and size in the
    /// backup manifest must match the asset metadata before anything is written.
    public func installBackupFile(data: Data, asset: MediaAsset) throws {
        guard InputValidation.safeRelativePath(asset.relativePath) else {
            throw ValidationError.filenameUnsafe
        }
        guard data.count == asset.byteSize, data.count > 0, data.count <= maximumBytes else {
            throw AppError.backup("A media file in the backup has an invalid size.")
        }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == asset.sha256 else {
            throw AppError.backup("A media file in the backup failed its checksum.")
        }
        let destination = rootURL.appendingPathComponent(asset.relativePath, isDirectory: false)
        guard destination.standardizedFileURL.path.hasPrefix(rootURL.standardizedFileURL.path) else {
            throw ValidationError.filenameUnsafe
        }
        #if os(iOS)
        try data.write(to: destination, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: destination, options: .atomic)
        #endif
        #if os(iOS)
        try? fileManager.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: destination.path
        )
        #endif
        try assets.upsert(asset)
    }

    public func totalBytes() throws -> Int {
        try assets.totalBytes()
    }
}
