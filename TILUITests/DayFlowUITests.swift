import XCTest

/// The daily loop: open Today, write the three prompts, celebrate, see progress.
final class DayFlowUITests: TILUITestCase {
    func testEmptyDayOnFirstLaunch() {
        launch()
        XCTAssertEqual(app.staticTexts["today.date"].label, "Friday, December 11")
        progress("0 of 3")
        XCTAssertFalse(element("today.streak").exists, "no streak pill before the first complete day")
        for prompt in ["learnt", "accomplished", "improvement"] {
            XCTAssertEqual(row(prompt).value as? String, "Empty")
        }
        screenshot("today-empty")
    }

    func testCompletingAllThreePromptsCelebratesOnceAndUpdatesToday() {
        launch()
        write("learnt", ["Previews need the model container", "@Query refreshes the view on its own"])
        XCTAssertTrue(bullet("learnt", 1).exists, "Return started a second bullet")
        screenshot("editor-typing")
        nextButton.tap()
        waitForFocus(bullet("accomplished", 0))
        app.typeText("Shipped the calendar view")
        nextButton.tap()
        waitForFocus(bullet("improvement", 0))
        XCTAssertEqual(nextButton.label, "Done")
        app.typeText("Start with the hardest task")
        screenshot("editor-filled")
        saveButton.tap()

        XCTAssertTrue(app.staticTexts["complete.title"].waitForExistence(timeout: 5), "Day complete should follow the save that completes the day")
        XCTAssertTrue(app.staticTexts["Friday, December 11"].exists)
        screenshot("day-complete")
        app.buttons["complete.done"].tap()

        progress("3 of 3")
        XCTAssertEqual(element("today.streak").label, "1-day streak")
        XCTAssertEqual(row("learnt").value as? String, "Previews need the model container. @Query refreshes the view on its own")
        screenshot("today-complete")

        row("improvement").tap()
        waitForFocus(bullet("improvement", 1))
        app.typeText("Stop at 6")
        saveButton.tap()
        XCTAssertTrue(app.staticTexts["today.title"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["complete.title"].waitForExistence(timeout: 2), "a day is celebrated only once")
        XCTAssertEqual(row("improvement").value as? String, "Start with the hardest task. Stop at 6")
    }

    func testPartialSaveShowsProgressWithoutCelebrating() {
        launch()
        write("accomplished", ["Closed two review comments"])
        saveButton.tap()
        progress("1 of 3")
        XCTAssertFalse(app.staticTexts["complete.title"].exists)
        XCTAssertEqual(row("accomplished").value as? String, "Closed two review comments")
    }

    func testReturnAndBackspaceShapeTheBulletList() {
        launch()
        write("learnt", ["one", "two", ""])
        waitForFocus(bullet("learnt", 2))
        app.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertFalse(bullet("learnt", 2).exists, "backspace on an empty bullet removes it")
        waitForFocus(bullet("learnt", 1))
        XCTAssertEqual(bullet("learnt", 1).value as? String, "two")
        app.typeText("\n\n")
        waitForFocus(bullet("accomplished", 0))
        XCTAssertFalse(bullet("learnt", 2).exists, "Return on an empty bullet moves on without leaving a blank behind")
        saveButton.tap()
        XCTAssertEqual(row("learnt").value as? String, "one. two")
    }

    func testCancelAsksBeforeThrowingAwayWriting() {
        launch()
        write("learnt", ["A thought worth keeping"])
        app.buttons["editor.cancel"].tap()
        XCTAssertTrue(app.buttons["Discard changes"].waitForExistence(timeout: 5))
        // iOS 26 shows the confirmation as a popover; tapping outside it keeps editing.
        let outside = app.otherElements["PopoverDismissRegion"]
        if outside.exists { outside.tap() } else { app.buttons["Keep editing"].tap() }
        XCTAssertTrue(bullet("learnt", 0).waitForExistence(timeout: 5), "still editing")
        XCTAssertEqual(bullet("learnt", 0).value as? String, "A thought worth keeping")
        app.buttons["editor.cancel"].tap()
        app.buttons["Discard changes"].firstMatch.tap()
        progress("0 of 3")
        XCTAssertEqual(row("learnt").value as? String, "Empty")
    }

    func testCancelWithoutChangesClosesStraightAway() {
        launch()
        row("learnt").tap()
        waitForFocus(bullet("learnt", 0))
        app.buttons["editor.cancel"].tap()
        XCTAssertTrue(row("learnt").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Discard changes"].exists)
    }

    func testPromptSwitcherJumpsBetweenPrompts() {
        launch()
        row("learnt").tap()
        waitForFocus(bullet("learnt", 0))
        app.buttons["editor.jump.improvement"].tap()
        waitForFocus(bullet("improvement", 0))
        XCTAssertTrue(app.buttons["editor.jump.improvement"].isSelected)
        app.buttons["editor.jump.learnt"].tap()
        waitForFocus(bullet("learnt", 0))
    }

    func testWritingSurvivesARelaunch() {
        launch()
        write("learnt", ["Survives a relaunch"])
        saveButton.tap()
        progress("1 of 3")
        app.terminate()
        launch(reset: false)
        progress("1 of 3")
        XCTAssertEqual(row("learnt").value as? String, "Survives a relaunch")
    }
}
