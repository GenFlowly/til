import XCTest

/// E19–E23: the Today tab shows one next action, one card of answers, and the last seven days.
final class TodayUITests: TILUITestCase {
    private var writeRow: XCUIElement { app.buttons["today.write"] }

    private func setTimebox(_ option: String) {
        tab("Calendar").tap()
        app.buttons["calendar.settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        app.buttons["settings.timebox"].tap()
        app.buttons[option].tap()
        app.buttons["settings.done"].tap()
        tab("Today").tap()
    }

    /// E19
    func testBeforeWritingShowsOneNextAction() throws {
        launch(seed: "streak", autostart: false)
        XCTAssertEqual(element("today.week").value as? String, "6 of 7 complete")
        XCTAssertTrue(element("day.promise").label.contains("I will"), "yesterday's promise comes first")
        XCTAssertTrue(writeRow.waitForExistence(timeout: 5))
        XCTAssertEqual(writeRow.label, "Then write today")
        XCTAssertEqual(writeRow.value as? String, "Three questions, about three minutes")
        for section in ["accomplished", "fellShort", "tomorrow"] {
            XCTAssertFalse(app.buttons["day.add.\(section)"].exists, "one Write row instead of an Add row per section")
            XCTAssertFalse(element("day.section.\(section)").exists, "no empty section cards")
        }
        XCTAssertFalse(element("today.streak").exists, "the week replaces the streak pill")
        XCTAssertFalse(element("today.footnote").exists)
        screenshot("E19-today-before-writing")
        try audit("Today before writing")

        app.buttons["day.promise.partly"].tap()
        waitFor(element("day.promiseCheck"), "label == 'Yesterday’s promise: Partly'")
        waitFor(writeRow, "label == 'Write today'")
        screenshot("E19-today-checked")
        writeRow.tap()
        waitFor(element("flow.step"), "label == '1 of 3'")
        waitForFocus(field("outcome"))
        XCTAssertFalse(app.buttons["flow.promise.yes"].exists, "the promise was already checked on Today")
    }

    /// E20
    func testPartlyWrittenSaysWhatIsLeft() throws {
        launch(seed: "partial")
        XCTAssertTrue(writeRow.waitForExistence(timeout: 5))
        XCTAssertEqual(writeRow.label, "Finish today")
        XCTAssertEqual(writeRow.value as? String, "One question left")
        XCTAssertEqual(element("today.week").value as? String, "6 of 7 complete")
        XCTAssertEqual(element("day.promiseCheck").label, "Yesterday’s promise: Kept")
        XCTAssertTrue(element("day.section.accomplished").exists)
        XCTAssertTrue(element("day.section.fellShort").exists)
        XCTAssertFalse(element("day.section.tomorrow").exists, "nothing written there yet")
        XCTAssertEqual(row("outcome").value as? String, "Shipped the sync retry fix")
        XCTAssertEqual(row("outcome").label, "Outcome", "VoiceOver still names the field")
        XCTAssertEqual(row("cause").value as? String, "planning")
        XCTAssertEqual(element("today.footnote").label, "Tap a line to change it.")
        screenshot("E20-today-partly-written")
        try audit("Today partly written")

        writeRow.tap()
        waitFor(element("flow.step"), "label == '3 of 3'")
        waitForFocus(field("trigger"))
    }

    /// E21
    func testACompleteDayShowsAllThreeAndNoWriteRow() {
        launch(seed: "partial")
        writeRow.tap()
        waitForFocus(field("trigger"))
        // One field at a time: a Return typed before focus has moved on is lost.
        app.typeText("lunch ends\n")
        waitForFocus(field("action"))
        app.typeText("write the release notes\n")
        waitForFocus(field("done_when"))
        app.typeText("the draft is shared by 4pm\n")
        XCTAssertTrue(app.staticTexts["saved.title"].waitForExistence(timeout: 6))
        app.buttons["saved.close"].tap()

        XCTAssertTrue(todayTitle.waitForExistence(timeout: 6))
        waitFor(element("today.week"), "value == '7 of 7 complete'")
        waitGone(writeRow)
        XCTAssertTrue(element("day.section.tomorrow").exists)
        XCTAssertEqual(row("promise").value as? String, "If lunch ends, I will write the release notes.")
        XCTAssertEqual(row("done_when").value as? String, "the draft is shared by 4pm")
        XCTAssertEqual(element("today.footnote").label, "Noted. Tap a line to change it.")
        screenshot("E21-today-complete")
    }

    /// E22
    func testRemovingASectionsLastAnswerBringsTheWriteRowBack() {
        launch(seed: "partial", autostart: false)
        for id in ["prevented", "cause", "intended"] {
            let answer = row(id)
            XCTAssertTrue(answer.waitForExistence(timeout: 5))
            fullSwipe(answer)
            waitGone(answer)
        }
        waitGone(element("day.section.fellShort"))
        waitFor(writeRow, "value == 'Two questions left'")
        screenshot("E22-section-removed")

        app.buttons["toast.action"].tap()
        XCTAssertTrue(row("intended").waitForExistence(timeout: 5), "Undo brings the last answer back")
        XCTAssertTrue(element("day.section.fellShort").exists)
        waitFor(writeRow, "value == 'One question left'")
    }

    /// E23
    func testTheTimeboxReachesTheWriteRow() {
        launch(seed: "streak", autostart: false)
        XCTAssertTrue(writeRow.waitForExistence(timeout: 5))
        XCTAssertEqual(writeRow.value as? String, "Three questions, about three minutes", "the default")
        setTimebox("Off")
        waitFor(writeRow, "value == 'Three questions'")
        setTimebox("10 min")
        waitFor(writeRow, "value == 'Three questions, about ten minutes'")
    }
}
