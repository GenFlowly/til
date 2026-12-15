import XCTest

/// The daily loop: the app opens straight into the entry flow, three short steps, then "Noted.".
final class EntryFlowUITests: TILUITestCase {
    /// E1
    func testFirstLaunchOpensTheFlowWithTheCursorInTheFirstField() {
        launch()
        XCTAssertTrue(flowQuestion.exists, "a day with nothing written opens the entry flow")
        XCTAssertEqual(flowQuestion.label, "What went well today?")
        waitForFocus(field("outcome"))
        XCTAssertEqual(element("flow.step").label, "1 of 3")
        XCTAssertEqual(nextButton.label, "Next")
        XCTAssertEqual(element("flow.timer").value as? String, "3:00", "three minutes unless Settings says otherwise")
        XCTAssertEqual(element("flow.day").label, "Day 1")
        XCTAssertFalse(app.buttons["flow.promise.yes"].exists, "no promise to check on a first day")
        screenshot("E1-flow-first-launch")
    }

    /// E2
    func testFullFlowEndsWithNotedAndFillsToday() {
        launch()
        waitForFocus(field("outcome"))
        app.typeText("Shipped the sync retry fix\n")
        waitForFocus(field("helped"))
        app.typeText("Pairing with Mia")
        screenshot("E2-step1-filled")
        nextButton.tap()

        waitFor(element("flow.step"), "label == '2 of 3'")
        XCTAssertEqual(flowQuestion.label, "Where did it fall short?")
        XCTAssertTrue(element("flow.answered.0").label.contains("Shipped the sync retry fix · Pairing with Mia"))
        waitForFocus(field("intended"))
        app.buttons["cause.planning"].tap()
        XCTAssertTrue(app.buttons["cause.planning"].isSelected)
        field("intended").tap()
        app.typeText("Finish the migration\n")
        waitForFocus(field("prevented"))
        app.typeText("Estimated 2h, took 6")
        screenshot("E2-step2-filled")
        nextButton.tap()

        waitFor(element("flow.step"), "label == '3 of 3'")
        XCTAssertEqual(nextButton.label, "Done")
        waitForFocus(field("trigger"))
        app.typeText("standup ends\n")
        waitForFocus(field("action"))
        app.typeText("open the hardest ticket first\n")
        waitForFocus(field("done_when"))
        app.typeText("the ticket has a PR by 3pm")
        screenshot("E2-step3-filled")
        app.typeText("\n")

        XCTAssertTrue(app.staticTexts["saved.title"].waitForExistence(timeout: 6))
        XCTAssertEqual(app.staticTexts["saved.title"].label, "Noted. Your entry is saved.")
        XCTAssertEqual(app.staticTexts["saved.detail"].label, "Day 1 kept. Under a minute.")
        XCTAssertTrue(element("saved.promise").label.contains("If standup ends, I will open the hardest ticket first."))
        sleep(2)
        screenshot("E2-saved")
        app.buttons["saved.close"].tap()

        XCTAssertTrue(todayTitle.waitForExistence(timeout: 6))
        XCTAssertEqual(element("today.week").value as? String, "1 of 7 complete")
        XCTAssertEqual(row("outcome").value as? String, "Shipped the sync retry fix")
        XCTAssertEqual(row("cause").value as? String, "planning")
        XCTAssertEqual(row("promise").value as? String, "If standup ends, I will open the hardest ticket first.")
        XCTAssertEqual(row("done_when").value as? String, "the ticket has a PR by 3pm")
        XCTAssertFalse(app.buttons["today.write"].exists, "every question answered, so nothing left to write")
        XCTAssertEqual(element("today.footnote").label, "Noted. Tap a line to change it.")
        screenshot("E2-today-complete")
    }

    /// E3
    func testYesterdaysPromiseIsCheckedOnTodayBeforeTheFlowOpens() {
        launch(seed: "streak")
        XCTAssertTrue(todayTitle.exists, "yesterday's promise is waiting, so the app opens on Today")
        sleep(1)
        XCTAssertFalse(flowQuestion.exists, "the flow would cover yesterday's promise")
        XCTAssertTrue(element("day.promise").label.contains("I will"))
        screenshot("E3-promise-check")
        app.buttons["day.promise.partly"].tap()
        waitFor(element("day.promiseCheck"), "label == 'Yesterday’s promise: Partly'")
        app.terminate()

        launch(reset: false)
        waitForFocus(field("outcome"))
        XCTAssertEqual(element("flow.day").label, "Day 13")
        XCTAssertTrue(element("flow.answered.0").label.contains("Yesterday’s promise · Partly"))
        XCTAssertFalse(app.buttons["flow.promise.yes"].exists, "checked on Today, not asked again")
        app.typeText("Closed two reviews")
        nextButton.tap()
        waitFor(element("flow.step"), "label == '2 of 3'")
        XCTAssertTrue(element("flow.answered.0").label.contains("Partly"), "the answer stays visible as context")
    }

    /// E4
    func testSwipingTheFlowAwayKeepsWhatWasWritten() {
        launch()
        waitForFocus(field("outcome"))
        app.typeText("Half a thought")
        dismissSheet()
        XCTAssertEqual(row("outcome").value as? String, "Half a thought")
        app.terminate()
        launch(reset: false)
        XCTAssertTrue(todayTitle.exists, "something is written today, so the flow doesn't reopen by itself")
        XCTAssertFalse(flowQuestion.exists)
        XCTAssertEqual(row("outcome").value as? String, "Half a thought")
    }

    /// E5
    func testFinishTodayOpensTheFlowAtTheFirstUnwrittenStep() {
        launch(seed: "partial")
        XCTAssertTrue(todayTitle.exists, "partial day: Today, not the flow")
        XCTAssertFalse(app.buttons["day.add.tomorrow"].exists, "one way in, not one per section")
        let write = app.buttons["today.write"]
        XCTAssertTrue(write.waitForExistence(timeout: 5))
        XCTAssertEqual(write.label, "Finish today")
        write.tap()
        waitFor(element("flow.step"), "label == '3 of 3'")
        waitForFocus(field("trigger"))
        XCTAssertEqual(element("flow.answered.0").label.contains("Shipped the sync retry fix"), true)
        app.typeText("lunch ends\n")
        app.typeText("write the release notes\n")
        app.typeText("the draft is shared by 4pm\n")
        XCTAssertTrue(app.staticTexts["saved.title"].waitForExistence(timeout: 6))
        XCTAssertEqual(app.staticTexts["saved.detail"].label, "Day 13 kept. Under a minute.", "completing today extends the 12-day streak")
        app.buttons["saved.close"].tap()
        waitFor(element("today.week"), "value == '7 of 7 complete'")
    }
}
