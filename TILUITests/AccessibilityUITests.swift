import XCTest

/// Apple's automated accessibility audit on every screen, in light, dark and the largest text size.
final class AccessibilityUITests: TILUITestCase {
    private func walkAllScreens(_ label: String) throws {
        screenshot("today-\(label)")
        try audit("Today (\(label))")

        row("improvement").tap()
        waitForFocus(bullet("improvement", 0))
        screenshot("editor-\(label)")
        try audit("Editor (\(label))")
        app.typeText("Finish")
        saveButton.tap()
        XCTAssertTrue(app.staticTexts["complete.title"].waitForExistence(timeout: 5))
        sleep(2)
        screenshot("complete-\(label)")
        try audit("Day complete (\(label))")
        app.buttons["complete.done"].tap()

        tab("Calendar").tap()
        XCTAssertTrue(app.staticTexts["calendar.month"].waitForExistence(timeout: 5))
        screenshot("calendar-\(label)")
        try audit("Calendar (\(label))")

        app.buttons["calendar.day.2026-12-10"].tap()
        app.buttons["calendar.selected"].tap()
        XCTAssertTrue(app.staticTexts["detail.title"].waitForExistence(timeout: 5))
        screenshot("past-day-\(label)")
        try audit("Past day (\(label))")
    }

    func testLightAppearance() throws {
        launch(seed: "partial", appearance: "light")
        try walkAllScreens("light")
    }

    func testDarkAppearance() throws {
        launch(seed: "partial", appearance: "dark")
        try walkAllScreens("dark")
    }

    func testLargestAccessibilityTextSize() throws {
        launch(seed: "partial", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        try walkAllScreens("ax-xxxl")
    }
}
