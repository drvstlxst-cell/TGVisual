import XCTest
import TGVisualCore
import TGVisualTelegram

final class TelegramMapperTests: XCTestCase {
    func testChatParsing() throws {
        let value = try FixtureLoader.value("chat")
        let chat = try TelegramMapper.chat(from: value)
        XCTAssertEqual(chat.id, 424242)
        XCTAssertEqual(chat.title, "Test Chat")
        XCTAssertEqual(chat.kind, .privateChat)
        XCTAssertEqual(chat.unreadCount, 3)
        XCTAssertTrue(chat.isPinned)
        XCTAssertTrue(chat.isArchived)
        XCTAssertEqual(chat.lastMessagePreview, "Hello from a fixture")
        XCTAssertNotNil(chat.lastMessageDate)
    }

    func testMessageParsingAndAttachment() throws {
        let value = try FixtureLoader.value("message")
        let message = try TelegramMapper.message(from: value)
        XCTAssertEqual(message.id, 9002)
        XCTAssertEqual(message.chatID, 424242)
        XCTAssertTrue(message.isOutgoing)
        XCTAssertEqual(message.text, "A fixture photo")
        XCTAssertEqual(message.attachment?.kind, .image)
        XCTAssertEqual(message.attachment?.fileID, 11)
        XCTAssertTrue(message.isArchiveEligible)
    }

    func testProtectedMessageIsNotArchiveEligible() throws {
        let update = try FixtureLoader.value("protected_update")
        let messageValue = try XCTUnwrap(update["message"])
        let message = try TelegramMapper.message(from: messageValue)
        XCTAssertFalse(message.canBeSaved)
        XCTAssertTrue(message.hasProtectedContent)
        XCTAssertFalse(message.isArchiveEligible)
    }

    func testSecretMessageIsNotArchiveEligible() throws {
        let value = try FixtureLoader.value("message")
        let message = try TelegramMapper.message(from: value, isSecretChat: true)
        XCTAssertFalse(message.isArchiveEligible)
    }

    func testTDLibValueArrayAndObjectHelpers() throws {
        let value = TDLibValue.object([
            "list": .array([.integer(1), .string("two"), .bool(true)]),
            "nested": .object(["x": .double(2.5)])
        ])
        XCTAssertEqual(value["list"]?.arrayValue?.count, 3)
        XCTAssertEqual(value["nested"]?["x"]?.doubleValue, 2.5)
        XCTAssertEqual(value["list"]?.arrayValue?[1].stringValue, "two")
    }

    func testAuthorizationStateParsing() throws {
        let value = TDLibValue.object([
            "authorization_state": .object([
                "@type": .string("authorizationStateWaitPhoneNumber")
            ])
        ])
        XCTAssertEqual(TelegramMapper.authorizationState(from: value), .waitPhoneNumber)
    }

    func testConnectionStateParsing() throws {
        let value = TDLibValue.object([
            "state": .object(["@type": .string("connectionStateReady")])
        ])
        XCTAssertEqual(TelegramMapper.connectionState(from: value), .ready)
    }
}
