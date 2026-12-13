import XCTest

final class TodaySmokeUITests: XCTestCase {
    @MainActor
    func testLogIntakeAndUrgeWithLinkedIntakeShowsIntakeCountOfTwo() {
        let app = XCUIApplication()
        app.launchEnvironment["RHYTHM_LOCAL_ONLY"] = "1"
        app.launchEnvironment["RHYTHM_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["RHYTHM_SKIP_SETUP"] = "1"
        app.launch()

        let logEating = app.buttons["log-eating"]
        XCTAssertTrue(logEating.waitForExistence(timeout: 10))
        logEating.tap()

        let asPlanned = app.buttons["portion-rating-as_planned"]
        XCTAssertTrue(asPlanned.waitForExistence(timeout: 5))
        asPlanned.tap()
        app.buttons["save-intake"].tap()

        let intakeCount = app.staticTexts["today-intake-count"]
        XCTAssertTrue(intakeCount.waitForExistence(timeout: 5))
        XCTAssertEqual(intakeCount.label, "1")

        let logUrge = app.buttons["log-urge"]
        XCTAssertTrue(logUrge.waitForExistence(timeout: 5))
        logUrge.tap()

        let cravedFood = app.textViews["urge-craved-food"].exists
            ? app.textViews["urge-craved-food"]
            : app.textFields["urge-craved-food"]
        XCTAssertTrue(cravedFood.waitForExistence(timeout: 5))
        cravedFood.tap()
        cravedFood.typeText("Chocolate")

        let intensity4 = app.buttons["urge-intensity-4"]
        if !intensity4.isHittable { app.swipeUp() }
        XCTAssertTrue(intensity4.waitForExistence(timeout: 5))
        intensity4.tap()

        let stressed = app.buttons["urge-trigger-stressed"]
        if !stressed.isHittable { app.swipeUp() }
        XCTAssertTrue(stressed.waitForExistence(timeout: 5))
        stressed.tap()

        let ateSomething = app.buttons["urge-outcome-ate-something"]
        if !ateSomething.isHittable { app.swipeUp() }
        XCTAssertTrue(ateSomething.waitForExistence(timeout: 5))
        ateSomething.tap()

        app.buttons["save-urge"].tap()

        let linkedAsPlanned = app.buttons["linked-portion-rating-as_planned"]
        XCTAssertTrue(linkedAsPlanned.waitForExistence(timeout: 5))
        linkedAsPlanned.tap()

        XCTAssertTrue(intakeCount.waitForExistence(timeout: 5))
        let countBecomesTwo = NSPredicate(format: "label == '2'")
        let expectation = XCTNSPredicateExpectation(predicate: countBecomesTwo, object: intakeCount)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: 5), .completed)
    }
}
