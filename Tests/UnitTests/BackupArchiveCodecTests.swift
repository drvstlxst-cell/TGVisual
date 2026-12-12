import XCTest
import TGVisualCore
import TGVisualEngine

final class BackupArchiveCodecTests: XCTestCase {
    private func entries() -> [BackupArchiveEntry] {
        [
            BackupArchiveEntry(path: "manifest.json", data: Data("{\"ok\":true}".utf8)),
            BackupArchiveEntry(path: "data.json", data: Data("{\"profiles\":[]}".utf8)),
            BackupArchiveEntry(path: "media/example.png", data: Data([0x89, 0x50, 0x4E, 0x47, 0x00, 0x01]))
        ]
    }

    func testUnencryptedRoundTrip() throws {
        let data = try BackupArchiveCodec.encode(entries: entries(), password: nil)
        let decoded = try BackupArchiveCodec.decode(data, password: nil)
        XCTAssertEqual(decoded, entries())
    }

    func testEncryptedRoundTrip() throws {
        let data = try BackupArchiveCodec.encode(entries: entries(), password: "secret phrase")
        let decoded = try BackupArchiveCodec.decode(data, password: "secret phrase")
        XCTAssertEqual(decoded, entries())
        XCTAssertThrowsError(try BackupArchiveCodec.decode(data, password: "wrong"))
        XCTAssertThrowsError(try BackupArchiveCodec.decode(data, password: nil))
    }

    func testUnsafePathRejectedOnEncode() {
        let bad = [BackupArchiveEntry(path: "../escape", data: Data("x".utf8))]
        XCTAssertThrowsError(try BackupArchiveCodec.encode(entries: bad, password: nil))
    }

    func testDuplicatePathRejectedOnEncode() {
        let bad = [
            BackupArchiveEntry(path: "data.json", data: Data("a".utf8)),
            BackupArchiveEntry(path: "data.json", data: Data("b".utf8))
        ]
        XCTAssertThrowsError(try BackupArchiveCodec.encode(entries: bad, password: nil))
    }

    func testTruncatedArchiveRejected() throws {
        let data = try BackupArchiveCodec.encode(entries: entries(), password: nil)
        XCTAssertThrowsError(try BackupArchiveCodec.decode(data.prefix(data.count - 3), password: nil))
    }

    func testManifestEncodingUsesProjectJSONDates() throws {
        let manifest = BackupManifest(
            schemaVersion: 1,
            appVersion: "1.0 (1)",
            includesArchive: true,
            encrypted: false,
            files: [BackupFileRecord(path: "data.json", byteSize: 10, sha256: "abc")]
        )
        let data = try JSONCoding.encode(manifest, prettyPrinted: true)
        let decoded = try JSONCoding.decode(BackupManifest.self, from: data)
        XCTAssertEqual(decoded.schemaVersion, 1)
        XCTAssertEqual(decoded.files.first?.path, "data.json")
    }
}
