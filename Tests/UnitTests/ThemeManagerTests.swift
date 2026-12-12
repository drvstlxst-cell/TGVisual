import XCTest
import TGVisualCore

@MainActor
final class ThemeManagerTests: XCTestCase {
    func testBuiltInThemesAreComplete() {
        XCTAssertEqual(AppTheme.builtIns.count, 4)
        for theme in AppTheme.builtIns {
            XCTAssertTrue(theme.isBuiltIn)
            XCTAssertTrue(theme.colors.isValid(), "\(theme.name) has invalid colors")
            XCTAssertNoThrow(try theme.validated())
        }
        XCTAssertEqual(AppTheme.darkPurple.id, "dark-purple")
        XCTAssertEqual(AppTheme.pureBlack.id, "pure-black")
        XCTAssertEqual(AppTheme.minimalLight.appearance, .light)
        XCTAssertEqual(AppTheme.graphite.id, "graphite")
    }

    func testThemeSelectionAndPersistence() async throws {
        let store = InMemoryThemeStore()
        let manager = ThemeManager(store: store)
        await manager.bootstrap()
        XCTAssertEqual(manager.theme.id, AppTheme.darkPurple.id)

        manager.select(AppTheme.minimalLight)
        XCTAssertEqual(manager.theme.id, AppTheme.minimalLight.id)
        try await Task.sleep(nanoseconds: 50_000_000)
        let stored = try await store.selectedThemeID()
        XCTAssertEqual(stored, AppTheme.minimalLight.id)
    }

    func testCustomThemeSaveAndDelete() async throws {
        let store = InMemoryThemeStore()
        let manager = ThemeManager(store: store)
        await manager.bootstrap()
        var custom = AppTheme.darkPurple
        custom.id = "custom-test"
        custom.name = "Test Custom"
        custom.isBuiltIn = false
        custom.colors.accent = "#00FF00"

        let saved = await manager.saveCustomTheme(custom)
        XCTAssertTrue(saved)
        XCTAssertEqual(manager.theme.id, "custom-test")
        XCTAssertEqual(manager.customThemes.count, 1)

        await manager.deleteCustomTheme(id: "custom-test")
        XCTAssertEqual(manager.customThemes.count, 0)
        XCTAssertEqual(manager.theme.id, AppTheme.darkPurple.id)
    }

    func testInvalidCustomThemeIsRejected() async {
        let manager = ThemeManager(store: InMemoryThemeStore())
        var custom = AppTheme.darkPurple
        custom.id = "custom-invalid"
        custom.name = " "
        custom.isBuiltIn = false
        let saved = await manager.saveCustomTheme(custom)
        XCTAssertFalse(saved)
        XCTAssertNotNil(manager.lastError)
    }

    func testHexColorValidation() {
        XCTAssertTrue(HexColor.isValid("#AABBCC"))
        XCTAssertTrue(HexColor.isValid("#AABBCCDD"))
        XCTAssertFalse(HexColor.isValid("AABBCC"))
        XCTAssertFalse(HexColor.isValid("#GGGGGG"))
        XCTAssertFalse(HexColor.isValid("#ABC"))
        XCTAssertEqual(HexColor.normalized("aabbcc"), "#AABBCC")
    }
}
