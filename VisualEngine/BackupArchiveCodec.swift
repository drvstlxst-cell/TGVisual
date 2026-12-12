import CryptoKit
import Foundation
import TGVisualCore
import TGVisualSecurity

public struct BackupFileRecord: Codable, Hashable, Sendable {
    public let path: String
    public let byteSize: Int
    public let sha256: String

    public init(path: String, byteSize: Int, sha256: String) {
        self.path = path
        self.byteSize = byteSize
        self.sha256 = sha256
    }
}

public struct BackupManifest: Codable, Sendable {
    public static let currentFormatVersion = 1
    public static let manifestPath = "manifest.json"

    public let formatVersion: Int
    public let schemaVersion: Int
    public let createdAt: Date
    public let appVersion: String
    public let includesArchive: Bool
    public let encrypted: Bool
    public let files: [BackupFileRecord]

    public init(
        formatVersion: Int = BackupManifest.currentFormatVersion,
        schemaVersion: Int,
        createdAt: Date = Date(),
        appVersion: String,
        includesArchive: Bool,
        encrypted: Bool,
        files: [BackupFileRecord]
    ) {
        self.formatVersion = formatVersion
        self.schemaVersion = schemaVersion
        self.createdAt = createdAt
        self.appVersion = appVersion
        self.includesArchive = includesArchive
        self.encrypted = encrypted
        self.files = files
    }
}

public struct BackupArchiveEntry: Sendable, Equatable {
    public let path: String
    public let data: Data

    public init(path: String, data: Data) {
        self.path = path
        self.data = data
    }
}

public enum BackupArchiveCodec {
    public static let magic = Data("TGVBACK1".utf8)
    public static let version: UInt8 = 1
    public static let maximumArchiveBytes = 1_024 * 1_024 * 1_024

    public static func encode(entries: [BackupArchiveEntry], password: String?) throws -> Data {
        guard !entries.isEmpty else { throw AppError.backup("The archive has no entries.") }
        guard entries.count <= 20_000 else { throw AppError.backup("The archive contains too many files.") }
        var paths = Set<String>()
        for entry in entries {
            guard InputValidation.safeRelativePath(entry.path), paths.insert(entry.path).inserted else {
                throw AppError.backup("The archive contains an unsafe or duplicate path.")
            }
        }

        var writer = ByteWriter()
        writer.write(UInt32(entries.count))
        for entry in entries {
            guard let pathData = entry.path.data(using: .utf8), pathData.count <= 4_096 else {
                throw AppError.backup("An archive path is invalid.")
            }
            writer.write(UInt32(pathData.count))
            writer.write(pathData)
            writer.write(UInt64(entry.data.count))
            writer.write(entry.data)
        }
        let body = writer.data
        guard body.count <= maximumArchiveBytes else {
            throw AppError.backup("The archive is larger than the supported limit.")
        }

        var output = magic
        output.append(version)
        if let password, !password.isEmpty {
            output.append(1)
            let sealed = try EncryptionManager().sealWithPassword(body, password: password)
            output.append(sealed)
        } else {
            output.append(0)
            output.append(body)
        }
        guard output.count <= maximumArchiveBytes else {
            throw AppError.backup("The archive is larger than the supported limit.")
        }
        return output
    }

    public static func decode(_ data: Data, password: String?) throws -> [BackupArchiveEntry] {
        guard data.count >= magic.count + 2, data.count <= maximumArchiveBytes else {
            throw AppError.backup("The archive size is invalid.")
        }
        guard data.starts(with: magic) else {
            throw AppError.backup("This is not a TG VISUAL backup.")
        }
        var reader = ByteReader(data: data)
        try reader.skip(magic.count)
        let fileVersion = try reader.readUInt8()
        guard fileVersion == version else {
            throw AppError.backup("The backup format version is not supported.")
        }
        let flags = try reader.readUInt8()
        let remainder = data.subdata(in: reader.offset..<data.count)
        let body: Data
        if flags & 1 == 1 {
            guard let password, !password.isEmpty else {
                throw AppError.backup("This backup is encrypted. Enter its passphrase.")
            }
            body = try EncryptionManager().openWithPassword(remainder, password: password)
        } else {
            body = remainder
        }

        var bodyReader = ByteReader(data: body)
        let count = Int(try bodyReader.readUInt32())
        guard count > 0, count <= 20_000 else {
            throw AppError.backup("The backup entry count is invalid.")
        }
        var entries: [BackupArchiveEntry] = []
        var paths = Set<String>()
        for _ in 0..<count {
            let pathLength = Int(try bodyReader.readUInt32())
            guard pathLength > 0, pathLength <= 4_096 else {
                throw AppError.backup("A backup path is invalid.")
            }
            let pathData = try bodyReader.read(pathLength)
            guard let path = String(data: pathData, encoding: .utf8),
                  InputValidation.safeRelativePath(path),
                  paths.insert(path).inserted else {
                throw AppError.backup("A backup path is unsafe.")
            }
            let rawSize = try bodyReader.readUInt64()
            guard rawSize <= UInt64(maximumArchiveBytes) else {
                throw AppError.backup("A backup entry size is invalid.")
            }
            let size = Int(rawSize)
            let payload = try bodyReader.read(size)
            entries.append(BackupArchiveEntry(path: path, data: payload))
        }
        guard bodyReader.isAtEnd else {
            throw AppError.backup("The backup contains trailing data.")
        }
        return entries
    }

    public static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

private struct ByteWriter {
    var data = Data()

    mutating func write(_ value: UInt8) {
        data.append(value)
    }

    mutating func write(_ value: UInt32) {
        var bigEndian = value.bigEndian
        withUnsafeBytes(of: &bigEndian) { data.append(contentsOf: $0) }
    }

    mutating func write(_ value: UInt64) {
        var bigEndian = value.bigEndian
        withUnsafeBytes(of: &bigEndian) { data.append(contentsOf: $0) }
    }

    mutating func write(_ value: Data) {
        data.append(value)
    }
}

private struct ByteReader {
    let data: Data
    private(set) var offset = 0

    init(data: Data) {
        self.data = data
    }

    var isAtEnd: Bool { offset == data.count }

    mutating func skip(_ count: Int) throws {
        try advance(count)
    }

    mutating func readUInt8() throws -> UInt8 {
        let value = try read(1)
        return value[value.startIndex]
    }

    mutating func readUInt32() throws -> UInt32 {
        let value = try read(4)
        return value.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    mutating func readUInt64() throws -> UInt64 {
        let value = try read(8)
        return value.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
    }

    mutating func read(_ count: Int) throws -> Data {
        guard count >= 0 else { throw AppError.backup("Negative data length.") }
        let start = offset
        try advance(count)
        return data.subdata(in: start..<offset)
    }

    private mutating func advance(_ count: Int) throws {
        guard count >= 0, offset + count <= data.count else {
            throw AppError.backup("The backup is truncated.")
        }
        offset += count
    }
}
