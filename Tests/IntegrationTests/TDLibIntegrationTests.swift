import XCTest
import TGVisualConfig
import TGVisualCore
import TGVisualTelegram

final class TDLibIntegrationTests: XCTestCase {
    func testTDLibAvailabilityIsExplicit() {
        if TDLibBuildInfo.isLinked {
            XCTAssertFalse(TDLibBuildInfo.statusMessage.isEmpty)
        } else {
            XCTAssertTrue(TDLibBuildInfo.statusMessage.contains("not linked"))
        }
    }

    func testConfigurationValidatesCredentials() throws {
        XCTAssertThrowsError(try TelegramAPICredentials(apiID: 0, apiHash: "0123456789abcdef"))
        XCTAssertThrowsError(try TelegramAPICredentials(apiID: 123, apiHash: "YOUR_API_HASH"))
        let credentials = try TelegramAPICredentials(apiID: 123, apiHash: "0123456789abcdef")
        XCTAssertEqual(credentials.apiID, 123)
        XCTAssertTrue(credentials.redactedDescription.contains("<redacted>"))
        XCTAssertFalse(credentials.redactedDescription.contains("0123456789abcdef"))
    }

    func testUnlinkedClientFailsInsteadOfFakingSuccess() async throws {
        if TDLibBuildInfo.isLinked {
            throw XCTSkip("TDLib is linked in this environment; the unlinked path is not exercised.")
        }
        let client = TDLibClient()
        do {
            _ = try await client.request("getMe", [:])
            XCTFail("An unlinked TDLib must never return a fake profile")
        } catch let error as AppError {
            guard case .unavailable = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func testUnlinkedManagerReportsUnavailable() async throws {
        if TDLibBuildInfo.isLinked {
            throw XCTSkip("TDLib is linked in this environment.")
        }
        let credentials = try TelegramAPICredentials(apiID: 123, apiHash: "0123456789abcdef")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("TGVisualTDLibTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let configuration = TDLibConfiguration(
            credentials: credentials,
            databaseDirectory: root.appendingPathComponent("db"),
            filesDirectory: root.appendingPathComponent("files"),
            databaseEncryptionKey: "test-key"
        )
        let manager = TDLibManager()
        do {
            try await manager.start(configuration: configuration)
            XCTFail("Expected an unavailable TDLib")
        } catch {
            let state = await manager.authorizationState
            guard case .unavailable = state else {
                return XCTFail("Expected .unavailable, got \(state)")
            }
        }
    }

    func testErrorMapping() {
        let flood = TelegramErrorMapper.map(TelegramError(code: 429, message: "Too Many Requests"), operation: "test")
        XCTAssertEqual(flood.errorDescription, "Telegram rate limit reached. Wait before trying again.")
        let auth = TelegramErrorMapper.map(TelegramError(code: 401, message: "Unauthorized"), operation: "test")
        XCTAssertTrue(auth.errorDescription?.contains("authorization") ?? false)
        let network = TelegramErrorMapper.map(URLError(.notConnectedToInternet), operation: "test")
        XCTAssertTrue(network.errorDescription?.contains("network") ?? false)
    }
}
