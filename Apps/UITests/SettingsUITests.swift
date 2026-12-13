import XCTest

final class SettingsUITests: XCTestCase {
    @MainActor
    func testFreshSetupCanFinishAndSettingsOpensAfterRelaunch() {
        let app = XCUIApplication()
        app.launchEnvironment["RHYTHM_TEST_STORE"] = UUID().uuidString
        app.launch()

        let skip = app.buttons["setup-skip-health"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()

        let settings = app.buttons["open-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        app.terminate()
        app.launch()
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        XCTAssertFalse(skip.exists)
        settings.tap()
        XCTAssertTrue(app.buttons["settings-data-backup"].waitForExistence(timeout: 8))
    }
}
