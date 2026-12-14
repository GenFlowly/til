import XCTest

/// E13: Apple's automated accessibility audit on every screen, in light, dark and the largest text size.
final class AccessibilityUITests: TILUITestCase {
    private func walkAllScreens(_ label: String) throws {
        // The streak seed leaves today empty, so the flow opens by itself with yesterday's promise.
        waitForFocus(field("outcome"))
        screenshot("flow-step1-\(label)")
        try audit("Flow step 1 (\(label))")
        app.buttons["flow.promise.yes"].tap()
        app.typeText("Shipped the fix\nPairing")
        nextButton.tap()
        waitForFocus(field("intended"))
        screenshot("flow-step2-\(label)")
        try audit("Flow step 2 (\(label))")
        app.buttons["cause.energy"].tap()
        nextButton.tap()
        waitForFocus(field("trigger"))
        app.typeText("standup ends\nopen the hardest ticket first")
        screenshot("flow-step3-\(label)")
        try audit("Flow step 3 (\(label))")
        nextButton.tap()
        XCTAssertTrue(app.staticTexts["saved.title"].waitForExistence(timeout: 6))
        sleep(2)
        screenshot("saved-\(label)")
        try audit("Saved (\(label))")
        app.buttons["saved.close"].tap()

        XCTAssertTrue(todayTitle.waitForExistence(timeout: 6))
        screenshot("today-\(label)")
        try audit("Today (\(label))")

        tab("Calendar").tap()
        XCTAssertTrue(app.staticTexts["calendar.title"].waitForExistence(timeout: 5))
        screenshot("calendar-\(label)")
        try audit("Calendar (\(label))")

        app.buttons["calendar.day.2026-12-10"].tap()
        XCTAssertTrue(app.staticTexts["day.title"].waitForExistence(timeout: 5))
        screenshot("day-\(label)")
        try audit("Day (\(label))")
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["calendar.settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        screenshot("settings-\(label)")
        try audit("Settings (\(label))")
    }

    /// Today before anything is written (the check card and the Write row), in a launch of its own: closing the flow
    /// to reach it would change the keyboard state the walk's flow audits run in.
    private func auditTodayBeforeWriting(_ label: String, appearance: String?, extra: [String] = []) throws {
        launch(seed: "streak", appearance: appearance, autostart: false, extra: extra)
        XCTAssertTrue(app.buttons["today.write"].waitForExistence(timeout: 5))
        screenshot("today-before-writing-\(label)")
        try audit("Today before writing (\(label))")
        app.terminate()
    }

    func testLightAppearance() throws {
        try auditTodayBeforeWriting("light", appearance: "light")
        launch(seed: "streak", appearance: "light")
        try walkAllScreens("light")
    }

    func testDarkAppearance() throws {
        try auditTodayBeforeWriting("dark", appearance: "dark")
        launch(seed: "streak", appearance: "dark")
        try walkAllScreens("dark")
    }

    func testLargestAccessibilityTextSize() throws {
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        try auditTodayBeforeWriting("ax-xxxl", appearance: nil, extra: largest)
        launch(seed: "streak", extra: largest)
        try walkAllScreens("ax-xxxl")
    }
}
