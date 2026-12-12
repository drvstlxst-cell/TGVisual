import XCTest

final class TGVisualUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testOnboardingScreenIsReachable() {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestOnboarding"]
        app.launch()
        XCTAssertTrue(app.staticTexts["A Telegram client with its own visual layer."].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Connect Telegram"].exists)
        XCTAssertTrue(app.buttons["Explore local studio"].exists)
    }

    func testMainNavigationInLocalMode() {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestLocalMode"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Chats"].waitForExistence(timeout: 10))
        app.buttons["Contacts"].tap()
        XCTAssertTrue(app.staticTexts["Contacts"].waitForExistence(timeout: 5))
        app.buttons["Gifts"].tap()
        XCTAssertTrue(app.staticTexts["Gifts"].waitForExistence(timeout: 5))
        app.buttons["Profile"].tap()
        XCTAssertTrue(app.staticTexts["Visual Studio"].waitForExistence(timeout: 5))
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 5))
    }

    func testThemeGalleryAndSelection() {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestLocalMode"]
        app.launch()
        app.buttons["Settings"].tap()
        let themes = app.staticTexts["Themes"]
        XCTAssertTrue(themes.waitForExistence(timeout: 5))
        themes.tap()
        XCTAssertTrue(app.staticTexts["Dark Purple"].waitForExistence(timeout: 5))
        app.staticTexts["Minimal Light"].tap()
        XCTAssertTrue(app.staticTexts["Minimal Light"].exists)
    }

    func testCreateDemoGift() {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestLocalMode"]
        app.launch()
        app.buttons["Gifts"].tap()
        let create = app.buttons["Create demonstration gift"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.tap()
        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("UI Demo Gift")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["UI Demo Gift"].waitForExistence(timeout: 5))
    }

    func testDemoStudioStarterSet() {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestLocalMode"]
        app.launch()
        app.buttons["Settings"].tap()
        let demo = app.staticTexts["Demo Studio"]
        XCTAssertTrue(demo.waitForExistence(timeout: 5))
        demo.tap()
        let create = app.buttons["Create starter demo"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.tap()
        XCTAssertTrue(app.staticTexts["Demo Studio"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Demo conversations"].exists || app.staticTexts["Demo chats"].exists)
    }

    func testVisualEditorOpens() {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestLocalMode"]
        app.launch()
        app.buttons["Settings"].tap()
        let editor = app.staticTexts["Visual Editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        XCTAssertTrue(app.staticTexts["Visual Studio"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["History"].exists)
    }
}
