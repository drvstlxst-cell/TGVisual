import XCTest
import TGVisualCore
import TGVisualSecurity

final class SecurityTests: XCTestCase {
    func testEncryptionRoundTrip() throws {
        let manager = EncryptionManager()
        let key = try manager.randomKey()
        let plaintext = Data("visual profile data".utf8)
        let sealed = try manager.seal(plaintext, key: key)
        XCTAssertNotEqual(sealed, plaintext)
        XCTAssertEqual(try manager.open(sealed, key: key), plaintext)
    }

    func testPasswordEnvelopeRejectsWrongPassword() throws {
        let manager = EncryptionManager()
        let plaintext = Data(repeating: 0xAB, count: 4096)
        let sealed = try manager.sealWithPassword(plaintext, password: "correct horse battery staple")
        XCTAssertEqual(try manager.openWithPassword(sealed, password: "correct horse battery staple"), plaintext)
        XCTAssertThrowsError(try manager.openWithPassword(sealed, password: "wrong"))
    }

    func testPasswordDerivationIsDeterministic() throws {
        let manager = EncryptionManager()
        let salt = Data(repeating: 0x11, count: 16)
        let first = try manager.deriveKey(password: Data("pass".utf8), salt: salt, rounds: 10_000)
        let second = try manager.deriveKey(password: Data("pass".utf8), salt: salt, rounds: 10_000)
        XCTAssertEqual(first.withUnsafeBytes { Data($0) }, second.withUnsafeBytes { Data($0) })
    }

    func testRedactorMasksSensitiveValues() {
        let redactor = DefaultLogRedactor()
        let text = "phone +1 555 010 1000 api_hash=abcdef123456 code 123456 email a@b.com"
        let redacted = redactor.redact(text)
        XCTAssertFalse(redacted.contains("555 010 1000"))
        XCTAssertFalse(redacted.contains("abcdef123456"))
        XCTAssertFalse(redacted.contains("123456"))
        XCTAssertFalse(redacted.contains("a@b.com"))
        XCTAssertTrue(redacted.contains("<phone-redacted>"))
    }

    func testInputValidationRejectsTraversal() {
        XCTAssertTrue(InputValidation.safeRelativePath("media/file.png"))
        XCTAssertFalse(InputValidation.safeRelativePath("../file.png"))
        XCTAssertFalse(InputValidation.safeRelativePath("/etc/passwd"))
        XCTAssertFalse(InputValidation.safeRelativePath("media/../../file"))
        XCTAssertEqual(InputValidation.filenameComponent("a b/c.png"), "a_b_c.png")
    }

    func testStableIdentifierIsDeterministicAndVersioned() {
        let one = StableIdentifier.telegramChat(-100123456)
        let two = StableIdentifier.telegramChat(-100123456)
        XCTAssertEqual(one, two)
        XCTAssertEqual(one.uuidString.count, 36)
        let bytes = withUnsafeBytes(of: one.uuid) { Array($0) }
        XCTAssertEqual(bytes[6] & 0xF0, 0x50)
        XCTAssertEqual(bytes[8] & 0xC0, 0x80)
    }

    func testPhoneNormalization() {
        XCTAssertEqual(InputValidation.phoneNumber("+1 (555) 010-1000"), "+15550101000")
        XCTAssertNil(InputValidation.phoneNumber("123"))
        XCTAssertNil(InputValidation.phoneNumber("1234567890123456"))
    }
}
