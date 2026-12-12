import XCTest

final class CalendarUITests: TILUITestCase {
    func testStreakAndStatsFromHistory() {
        launch(seed: "partial")
        XCTAssertEqual(element("today.streak").label, "12-day streak")
        progress("2 of 3")
        tab("Calendar").tap()
        XCTAssertEqual(app.staticTexts["calendar.month"].label, "December")
        let stats = element("calendar.stats")
        XCTAssertTrue(stats.staticTexts["12"].exists && stats.staticTexts["21"].exists && stats.staticTexts["10"].exists)
        XCTAssertEqual(app.buttons["calendar.day.2026-12-10"].value as? String, "Complete")
        XCTAssertEqual(app.buttons["calendar.day.2026-12-11"].value as? String, "2 of 3")
        XCTAssertFalse(app.buttons["calendar.day.2026-12-12"].isEnabled, "future days can't be opened")
        XCTAssertFalse(app.buttons["calendar.next"].isEnabled, "no months in the future")
        screenshot("calendar")
        app.buttons["calendar.previous"].tap()
        waitFor(app.staticTexts["calendar.month"], "label == 'November'")
        XCTAssertTrue(app.buttons["calendar.next"].isEnabled)
        app.buttons["calendar.next"].tap()
        waitFor(app.staticTexts["calendar.month"], "label == 'December'")
    }

    func testPastDaysAreReadOnlyButTodayIsEditable() {
        launch(seed: "streak")
        tab("Calendar").tap()
        app.buttons["calendar.day.2026-12-10"].tap()
        XCTAssertTrue(app.buttons["calendar.day.2026-12-10"].isSelected)
        app.buttons["calendar.selected"].tap()
        XCTAssertTrue(app.staticTexts["detail.title"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["detail.title"].label, "Thursday, Dec 10")
        screenshot("past-day")

        let locked = element("detail.section.accomplished")
        XCTAssertTrue(locked.exists)
        XCTAssertFalse(app.buttons["detail.section.accomplished"].exists, "past days are locked, so their sections are not buttons")
        locked.tap()
        XCTAssertFalse(saveButton.waitForExistence(timeout: 2), "tapping a past day's notes does not open the editor")

        app.buttons["detail.previous"].tap()
        waitFor(app.staticTexts["detail.title"], "label == 'Wednesday, Dec 9'")
        app.buttons["detail.next"].tap()
        app.buttons["detail.next"].tap()
        waitFor(app.staticTexts["detail.title"], "label == 'Friday, Dec 11'")
        XCTAssertFalse(app.buttons["detail.next"].exists, "no paging past today")

        XCTAssertTrue(app.buttons["detail.section.learnt"].exists, "today can still be written from the calendar")
        app.buttons["detail.section.learnt"].tap()
        waitForFocus(bullet("learnt", 0))
        app.typeText("Written from the calendar")
        saveButton.tap()
        waitFor(app.buttons["detail.section.learnt"], "value == 'Written from the calendar'")

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["calendar.month"].waitForExistence(timeout: 5))
    }

    func testCompletingTodayAfterAStreakCelebratesAndExtendsIt() {
        launch(seed: "streak")
        XCTAssertEqual(element("today.streak").label, "12-day streak")
        write("learnt", ["l"]); nextButton.tap(); app.typeText("a"); nextButton.tap(); app.typeText("i")
        saveButton.tap()
        XCTAssertTrue(app.staticTexts["complete.title"].waitForExistence(timeout: 5))
        app.buttons["complete.done"].tap()
        waitFor(element("today.streak"), "label == '13-day streak'")
        tab("Calendar").tap()
        XCTAssertTrue(element("calendar.stats").staticTexts["13"].waitForExistence(timeout: 5), "calendar picks up the save made on Today")
    }
}
