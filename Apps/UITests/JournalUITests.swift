import XCTest

final class JournalUITests: XCTestCase {
    @MainActor
    func testFreshLaunchNavigation() {
        let app = XCUIApplication()
        app.launchEnvironment["RHYTHM_LOCAL_ONLY"] = "1"
        app.launchEnvironment["RHYTHM_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["RHYTHM_SKIP_SETUP"] = "1"
        app.launch()

        let log = app.buttons["log-intake"]
        XCTAssertTrue(log.waitForExistence(timeout: 10))

        log.tap()
        XCTAssertTrue(app.staticTexts["Log Intake"].waitForExistence(timeout: 5))
        app.buttons["close-log"].tap()

        app.tabBars.buttons["Review"].tap()
        XCTAssertTrue(app.staticTexts["Weekly Review"].exists)
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(log.exists)
    }

    @MainActor
    func testManualIntakeCanBeEditedAndDeletedAfterRelaunch() {
        let app = XCUIApplication()
        app.launchEnvironment["RHYTHM_LOCAL_ONLY"] = "1"
        app.launchEnvironment["RHYTHM_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["RHYTHM_SKIP_SETUP"] = "1"
        app.launch()

        let log = app.buttons["log-intake"]
        XCTAssertTrue(log.waitForExistence(timeout: 10))
        log.tap()
        let label = app.textFields["intake-label"]
        XCTAssertTrue(label.waitForExistence(timeout: 5))
        label.tap()
        label.typeText("Dal")
        app.buttons["save-intake"].tap()

        let row = app.buttons["intake-row"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Dal"))

        app.terminate()
        app.launch()
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(label.waitForExistence(timeout: 5))

        app.buttons["Snack"].tap()
        label.tap()
        label.typeText(" and rice")
        app.buttons["save-intake"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Dal and rice"))

        row.tap()
        let snack = app.buttons["Snack"]
        XCTAssertTrue(snack.waitForExistence(timeout: 5))
        XCTAssertTrue(snack.isSelected)
        let delete = app.buttons["delete-intake"]
        if !delete.isHittable { app.swipeUp() }
        delete.tap()
        app.sheets["Delete this Intake?"].buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["No Intake logged today."].waitForExistence(timeout: 5))
    }
}
