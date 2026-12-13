import XCTest

final class SettingsUITests: TILUITestCase {
    private func openSettings() {
        tab("Calendar").tap()
        app.buttons["calendar.settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    /// E12
    func testAppearanceIsRememberedAndTimeboxReachesTheFlow() {
        launch(seed: "partial")
        openSettings()
        screenshot("E12-settings")
        XCTAssertTrue(app.buttons["System"].isSelected, "System by default")
        app.buttons["Dark"].tap()
        waitFor(app.buttons["Dark"], "isSelected == true")
        screenshot("E12-settings-dark")

        app.buttons["settings.timebox"].tap()
        app.buttons["3 min"].tap()
        waitFor(app.buttons["settings.timebox"], "value CONTAINS '3 min'")
        XCTAssertTrue(app.buttons["settings.export"].exists, "there is something to export")
        app.buttons["settings.done"].tap()

        tab("Today").tap()
        app.buttons["day.add.tomorrow"].tap()
        waitFor(element("flow.timer"), "value == '3:00'")
        dismissSheet()

        app.terminate()
        launch(reset: false)
        openSettings()
        XCTAssertTrue(app.buttons["Dark"].isSelected, "the appearance survives a relaunch")
        XCTAssertEqual(app.buttons["settings.timebox"].value as? String, "3 min")
        app.buttons["System"].tap()
        waitFor(app.buttons["System"], "isSelected == true")
    }

    func testTimeboxOffHidesTheCountdown() {
        launch(seed: "partial")
        openSettings()
        app.buttons["settings.timebox"].tap()
        app.buttons["Off"].tap()
        app.buttons["settings.done"].tap()
        tab("Today").tap()
        app.buttons["day.add.tomorrow"].tap()
        waitForFocus(field("trigger"))
        XCTAssertFalse(element("flow.timer").exists)
    }
}
