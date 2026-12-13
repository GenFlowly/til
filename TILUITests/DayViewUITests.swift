import XCTest

/// A saved day: tap to edit, swipe to delete (with undo), long press for Copy and Delete.
final class DayViewUITests: TILUITestCase {
    /// Opens Thursday 10 December from the calendar (the streak seed wrote every field the flow asks, bar a few).
    private func openThursday() {
        launch(seed: "streak", autostart: false)
        tab("Calendar").tap()
        app.buttons["calendar.day.2026-12-10"].tap()
        XCTAssertTrue(app.staticTexts["day.title"].waitForExistence(timeout: 6))
        XCTAssertEqual(app.staticTexts["day.title"].label, "Thursday, Dec 10")
    }

    /// E6
    func testSwipeRevealsDeleteAndUndoBringsTheRowBack() {
        openThursday()
        let helped = row("helped")
        XCTAssertTrue(helped.waitForExistence(timeout: 5))
        let text = helped.value as? String
        shortSwipe(helped)
        let delete = app.buttons["Delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 4), "a short swipe reveals Delete")
        screenshot("E6-swipe-reveal")
        delete.tap()
        waitGone(helped)
        XCTAssertEqual(app.staticTexts["toast.message"].label, "Removed “What helped”")
        screenshot("E6-removed-toast")
        app.buttons["toast.action"].tap()
        XCTAssertTrue(helped.waitForExistence(timeout: 5), "Undo puts the row back")
        XCTAssertEqual(helped.value as? String, text)
        waitGone(app.staticTexts["toast.message"])
    }

    /// E7
    func testFullSwipeDeletesStraightAway() {
        openThursday()
        let intended = row("intended")
        XCTAssertTrue(intended.waitForExistence(timeout: 5))
        fullSwipe(intended)
        waitGone(intended)
        XCTAssertTrue(app.staticTexts["toast.message"].waitForExistence(timeout: 4))
    }

    /// E8
    func testLongPressOffersCopyAndDelete() {
        openThursday()
        let outcome = row("outcome")
        XCTAssertTrue(outcome.waitForExistence(timeout: 5))
        outcome.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Copy"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Delete"].exists)
        XCTAssertFalse(app.buttons["Edit"].exists, "tapping already edits, so the menu doesn't repeat it")
        screenshot("E8-long-press")
        app.buttons["Delete"].tap()
        waitGone(outcome)
    }

    /// E9
    func testTapEditsInPlaceAndSurvivesARelaunch() {
        launch(seed: "partial", autostart: false)
        let outcome = row("outcome")
        XCTAssertTrue(outcome.waitForExistence(timeout: 5))
        outcome.tap()
        let editor = element("day.edit.outcome")
        waitForFocus(editor)
        app.typeText(" today")
        screenshot("E9-inline-edit")
        app.typeText("\n")
        waitFor(outcome, "value == 'Shipped the sync retry fix today'")
        app.terminate()
        launch(reset: false, autostart: false)
        XCTAssertEqual(row("outcome").value as? String, "Shipped the sync retry fix today")
    }

    /// E10
    func testPastDaysOfferNoAddRowsAndMissedDaysSaySo() {
        openThursday()
        for section in ["accomplished", "fellShort", "tomorrow"] {
            XCTAssertFalse(app.buttons["day.add.\(section)"].exists, "past days can be corrected, not filled in")
        }
        app.navigationBars.buttons.firstMatch.tap()
        let missed = app.buttons["calendar.day.2026-11-15"]
        scrollTo(missed, in: app.scrollViews.firstMatch)
        missed.tap()
        XCTAssertTrue(element("day.missed").waitForExistence(timeout: 5))
        screenshot("E10-missed-day")
    }
}
