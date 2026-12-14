import XCTest

final class CalendarUITests: TILUITestCase {
    /// E11
    func testPinnedPatternsAndScrollingMonths() {
        launch(seed: "partial")
        XCTAssertEqual(element("today.week").value as? String, "6 of 7 complete")
        tab("Calendar").tap()
        XCTAssertTrue(app.staticTexts["calendar.title"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["calendar.streaks"].label, "12-day streak · longest 21")
        XCTAssertEqual(element("calendar.stat.days").value as? String, "10 of 11")
        XCTAssertTrue((element("calendar.stat.promises").value as? String)?.hasSuffix("of 11") ?? false)
        XCTAssertEqual(element("calendar.stat.blocker").value as? String, "planning")
        XCTAssertTrue(app.staticTexts["calendar.month.2026-12-01"].exists)
        XCTAssertEqual(app.buttons["calendar.day.2026-12-10"].value as? String, "Complete")
        XCTAssertEqual(app.buttons["calendar.day.2026-12-11"].value as? String, "2 of 3")
        XCTAssertFalse(app.buttons["calendar.day.2026-12-12"].isEnabled, "future days can't be opened")
        XCTAssertFalse(element("calendar.selected").exists, "no day-summary card")
        screenshot("E11-calendar")

        let strip = element("calendar.strip")
        let stripTop = strip.frame.minY
        let november = app.staticTexts["calendar.month.2026-11-01"]
        scrollTo(november, in: app.scrollViews.firstMatch)
        XCTAssertEqual(strip.frame.minY, stripTop, accuracy: 1, "the strip stays pinned while months scroll")
        screenshot("E11-calendar-scrolled")
        app.buttons["calendar.today"].tap()
        waitFor(app.buttons["calendar.day.2026-12-10"], "isHittable == true")

        app.buttons["calendar.day.2026-12-11"].tap()
        XCTAssertTrue(app.staticTexts["day.title"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["day.title"].label, "Friday, Dec 11")
        XCTAssertTrue(app.buttons["day.add.tomorrow"].exists, "today opened from the calendar can still be added to")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["calendar.title"].waitForExistence(timeout: 5))
    }

    func testSavingOnTodayShowsUpInTheCalendar() {
        launch(seed: "partial")
        app.buttons["today.write"].tap()
        waitForFocus(field("trigger"))
        // One field at a time: a Return typed before focus has moved on is lost.
        app.typeText("lunch ends\n")
        waitForFocus(field("action"))
        app.typeText("write the release notes\n")
        waitForFocus(field("done_when"))
        app.typeText("\n")
        XCTAssertTrue(app.staticTexts["saved.title"].waitForExistence(timeout: 6))
        app.buttons["saved.close"].tap()
        tab("Calendar").tap()
        waitFor(app.staticTexts["calendar.streaks"], "label == '13-day streak · longest 21'")
        XCTAssertEqual(element("calendar.stat.days").value as? String, "11 of 11")
        XCTAssertEqual(app.buttons["calendar.day.2026-12-11"].value as? String, "Complete")
    }
}
