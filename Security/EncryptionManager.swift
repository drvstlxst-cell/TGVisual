import CryptoKit
import Foundation
import Security

public enum EncryptionError: Error, LocalizedError, Sendable {
    case invalidEnvelope
    case keyDerivationFailed
    case authenticationFailed
    case randomGenerationFailed
    case unsupportedVersion

    public var errorDescription: String? {
        switch self {
        case .invalidEnvelope: "The encrypted file is malformed."
        case .keyDerivationFailed: "The encryption key could not be derived."
        case .authenticationFailed: "The file could not be decrypted. The passphrase is wrong or the file was modified."
        case .randomGenerationFailed: "A secure random value could not be generated."
        case .unsupportedVersion: "This encrypted file version is not supported."
        }
    }
}

public struct EncryptedEnvelope: Sendable {
    public static let magic = Data("TGVENC1".utf8)
    public static let version: UInt8 = 1
}

public struct EncryptionManager: Sendable {
    public static let defaultPBKDF2Rounds: UInt32 = 120_000
    public static let saltLength = 16

    public init() {}

    public func randomKey() throws -> SymmetricKey {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else { throw EncryptionError.randomGenerationFailed }
        return SymmetricKey(data: Data(bytes))
    }

    public func randomSalt(length: Int = saltLength) throws -> Data {
        var bytes = [UInt8](repeating: 0, count: length)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else { throw EncryptionError.randomGenerationFailed }
        return Data(bytes)
    }

    public func seal(_ plaintext: Data, key: SymmetricKey) throws -> Data {
        let sealed = try AES.GCM.seal(plaintext, using: key)
        guard let combined = sealed.combined else { throw EncryptionError.invalidEnvelope }
        return combined
    }

    public func open(_ ciphertext: Data, key: SymmetricKey) throws -> Data {
        do {
            let box = try AES.GCM.SealedBox(combined: ciphertext)
            return try AES.GCM.open(box, using: key)
        } catch {
            throw EncryptionError.authenticationFailed
        }
    }

    /// Password-based envelope:
    /// magic (7) | version (1) | rounds (4, big-endian) | salt (16) | AES-GCM combined
    public func sealWithPassword(_ plaintext: Data, password: String) throws -> Data {
        guard let passwordData = password.data(using: .utf8), !passwordData.isEmpty else {
            throw EncryptionError.keyDerivationFailed
        }
        let salt = try randomSalt()
        let rounds = Self.defaultPBKDF2Rounds
        let key = try deriveKey(password: passwordData, salt: salt, rounds: rounds)

        var envelope = EncryptedEnvelope.magic
        envelope.append(EncryptedEnvelope.version)
        var bigEndianRounds = rounds.bigEndian
        withUnsafeBytes(of: &bigEndianRounds) { envelope.append(contentsOf: $0) }
        envelope.append(salt)
        envelope.append(try seal(plaintext, key: key))
        return envelope
    }

    public func openWithPassword(_ envelope: Data, password: String) throws -> Data {
        let headerLength = EncryptedEnvelope.magic.count + 1 + 4 + Self.saltLength
        guard envelope.count > headerLength else { throw EncryptionError.invalidEnvelope }
        guard envelope.prefix(EncryptedEnvelope.magic.count) == EncryptedEnvelope.magic else {
            throw EncryptionError.invalidEnvelope
        }
        let versionIndex = envelope.startIndex + EncryptedEnvelope.magic.count
        guard envelope[versionIndex] == EncryptedEnvelope.version else {
            throw EncryptionError.unsupportedVersion
        }
        let roundsStart = versionIndex + 1
        let roundsEnd = roundsStart + 4
        let rounds = envelope[roundsStart..<roundsEnd].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        guard rounds >= 10_000, rounds <= 2_000_000 else { throw EncryptionError.invalidEnvelope }
        let saltStart = roundsEnd
        let saltEnd = saltStart + Self.saltLength
        let salt = envelope[saltStart..<saltEnd]
        guard let passwordData = password.data(using: .utf8), !passwordData.isEmpty else {
            throw EncryptionError.keyDerivationFailed
        }
        let key = try deriveKey(password: passwordData, salt: Data(salt), rounds: rounds)
        return try open(Data(envelope[saltEnd...]), key: key)
    }

    /// PBKDF2-HMAC-SHA256 implemented with CryptoKit. The iteration count is stored
    /// in the envelope so old backups remain readable if the default changes.
    public func deriveKey(password: Data, salt: Data, rounds: UInt32) throws -> SymmetricKey {
        guard rounds > 0 else { throw EncryptionError.keyDerivationFailed }
        let passwordKey = SymmetricKey(data: password)
        var blockIndex = UInt32(1).bigEndian
        var block = salt
        withUnsafeBytes(of: &blockIndex) { block.append(contentsOf: $0) }

        var u = Data(HMAC<SHA256>.authenticationCode(for: block, using: passwordKey))
        var derived = u
        if rounds > 1 {
            for _ in 1..<rounds {
                u = Data(HMAC<SHA256>.authenticationCode(for: u, using: passwordKey))
                for index in derived.indices {
                    derived[index] ^= u[index]
                }
            }
        }
        return SymmetricKey(data: derived)
    }
}
