import CryptoKit
import Foundation
import LocalAuthentication
import SwiftUI
import TGVisualCore
import UniformTypeIdentifiers

@MainActor
public final class PrivacyManager: ObservableObject {
    @Published public private(set) var isLocked = false
    @Published public private(set) var isObscured = false
    @Published public private(set) var biometricsAvailable = false
    @Published public private(set) var lastError: String?

    private let defaults: UserDefaults
    private let lockKey = "tgvisual.privacy.applock"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.isLocked = defaults.bool(forKey: lockKey)
        refreshBiometrics()
    }

    public var appLockEnabled: Bool {
        get { defaults.bool(forKey: lockKey) }
        set {
            defaults.set(newValue, forKey: lockKey)
            // Enabling the lock does not immediately cover the current screen; the
            // next background transition calls lockIfNeeded().
            isLocked = false
        }
    }

    public func refreshBiometrics() {
        let context = LAContext()
        var error: NSError?
        biometricsAvailable = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    public func lockIfNeeded() {
        guard appLockEnabled else { return }
        isLocked = true
    }

    public func unlock() async -> Bool {
        guard biometricsAvailable else {
            isLocked = false
            return true
        }
        let context = LAContext()
        context.localizedCancelTitle = "Cancel"
        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Unlock TG VISUAL and your local visual data"
            )
            isLocked = !success
            return success
        } catch {
            lastError = "Authentication was cancelled."
            return false
        }
    }

    public func setObscured(_ value: Bool) {
        isObscured = value
    }
}

public struct InspectedMedia: Sendable, Equatable {
    public let kind: AttachmentKind
    public let contentTypeIdentifier: String
    public let byteSize: Int
    public let sha256: String
    public let suggestedExtension: String

    public init(kind: AttachmentKind, contentTypeIdentifier: String, byteSize: Int, sha256: String, suggestedExtension: String) {
        self.kind = kind
        self.contentTypeIdentifier = contentTypeIdentifier
        self.byteSize = byteSize
        self.sha256 = sha256
        self.suggestedExtension = suggestedExtension
    }
}

public enum MediaFileInspector {
    public static let maximumBytes = 25 * 1_024 * 1_024

    public static func inspect(
        url: URL,
        maximumBytes: Int = maximumBytes,
        declaredKind: AttachmentKind? = nil,
        declaredContentType: String? = nil
    ) throws -> InspectedMedia {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        let resourceValues = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .contentTypeKey])
        guard resourceValues.isRegularFile == true else {
            throw ValidationError.unsupportedFileType("not a regular file")
        }
        let size = resourceValues.fileSize ?? 0
        guard size > 0 else { throw ValidationError.unsupportedFileType("empty file") }
        guard size <= maximumBytes else { throw ValidationError.fileTooLarge(maxBytes: maximumBytes) }

        let type = resourceValues.contentType
            ?? UTType(filenameExtension: url.pathExtension)
            ?? declaredContentType.flatMap { UTType($0) }
            ?? .data
        if type == .data, declaredKind == nil {
            throw ValidationError.unsupportedFileType(type.identifier)
        }
        guard type.conforms(to: .image)
            || type.conforms(to: .movie)
            || type.conforms(to: .audiovisualContent)
            || declaredKind != nil else {
            throw ValidationError.unsupportedFileType(type.identifier)
        }
        if type.identifier == "public.svg-image" || type.conforms(to: .html) || type.conforms(to: .pdf) {
            throw ValidationError.unsupportedFileType(type.identifier)
        }

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let header = try handle.read(upToCount: 32) ?? Data()
        let kind = try classify(type: type, header: header, declaredKind: declaredKind)

        let digest = try sha256(url: url)
        let ext = url.pathExtension.lowercased().isEmpty ? defaultExtension(for: kind) : url.pathExtension.lowercased()
        return InspectedMedia(
            kind: kind,
            contentTypeIdentifier: type.identifier,
            byteSize: size,
            sha256: digest,
            suggestedExtension: ext
        )
    }

    public static func sha256(url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            guard let chunk = try handle.read(upToCount: 1_024 * 1_024), !chunk.isEmpty else { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func classify(
        type: UTType,
        header: Data,
        declaredKind: AttachmentKind? = nil
    ) throws -> AttachmentKind {
        let bytes = [UInt8](header.prefix(16))
        if type == .data, let declaredKind {
            switch declaredKind {
            case .image, .animation:
                if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return .image }
                if bytes.starts(with: [0xFF, 0xD8, 0xFF]) { return .image }
                if bytes.starts(with: Array("GIF8".utf8)) { return .animation }
                if bytes.count >= 12,
                   String(bytes: bytes[0..<4], encoding: .ascii) == "RIFF",
                   String(bytes: bytes[8..<12], encoding: .ascii) == "WEBP" { return .image }
                return declaredKind
            case .video:
                return .video
            case .audio, .voice:
                return declaredKind
            case .document, .none:
                return declaredKind
            }
        }
        if type.conforms(to: .image) {
            if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return .image }
            if bytes.starts(with: [0xFF, 0xD8, 0xFF]) { return .image }
            if bytes.starts(with: Array("GIF8".utf8)) { return .animation }
            if bytes.count >= 12,
               String(bytes: bytes[0..<4], encoding: .ascii) == "RIFF",
               String(bytes: bytes[8..<12], encoding: .ascii) == "WEBP" { return .image }
            // HEIC/HEIF: ....ftypheic / heix / mif1 / msf1
            if bytes.count >= 12,
               String(bytes: bytes[4..<8], encoding: .ascii) == "ftyp" {
                return .image
            }
            throw ValidationError.unsupportedFileType("image signature")
        }
        if type.conforms(to: .movie) {
            if bytes.count >= 8, String(bytes: bytes[4..<8], encoding: .ascii) == "ftyp" { return .video }
            if bytes.starts(with: [0x1A, 0x45, 0xDF, 0xA3]) { return .video }
            throw ValidationError.unsupportedFileType("video signature")
        }
        if type.conforms(to: .audio) { return .audio }
        return .document
    }

    private static func defaultExtension(for kind: AttachmentKind) -> String {
        switch kind {
        case .image: "jpg"
        case .animation: "gif"
        case .video: "mp4"
        case .audio: "m4a"
        case .voice: "m4a"
        case .document: "bin"
        case .none: "bin"
        }
    }
}
