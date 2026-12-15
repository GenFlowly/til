import XCTest

/// E14–E18: iCloud as the screens show it, with the sync state fixed by `-til-cloud`. Real iCloud needs a signed-in
/// device and is checked by hand (TEST_PLAN, manual checks).
final class CloudSyncUITests: TILUITestCase {
    private func openSettings() {
        tab("Calendar").tap()
        app.buttons["calendar.settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    private func revealDeleteAll() -> XCUIElement {
        let delete = app.buttons["settings.deleteAll"]
        for _ in 0..<4 where !delete.isHittable { app.swipeUp() }
        XCTAssertTrue(delete.isHittable)
        return delete
    }

    /// E14: Settings says where entries are, as a status line rather than a switch.
    func testSettingsSaysEntriesAreSavedToICloud() throws {
        launch(seed: "streak", autostart: false, extra: ["-til-cloud", "saved"])
        openSettings()
        let status = element("settings.icloud")
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertTrue(status.label.contains("Saved · just now"), status.label)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'encrypted'")).firstMatch.exists, "no explanatory notes")
        XCTAssertFalse(app.switches.matching(NSPredicate(format: "label CONTAINS 'iCloud'")).firstMatch.exists, "no second iCloud switch")
        screenshot("E14-settings-icloud-saved")
        try audit("Settings (iCloud saved)")
    }

    /// E15: with iCloud off, nothing is lost and Settings says where to turn it on.
    func testICloudOffSaysEntriesStayOnThisIPhone() {
        launch(seed: "streak", autostart: false, extra: ["-til-cloud", "off"])
        openSettings()
        XCTAssertTrue(element("settings.icloud").waitForExistence(timeout: 5))
        XCTAssertTrue(element("settings.icloud").label.contains("Off"))
        XCTAssertTrue(app.staticTexts["iCloud is off for TIL, so entries are only on this iPhone. Turn it on in the Settings app › your name › iCloud."].exists)
        screenshot("E15-settings-icloud-off")
    }

    /// E16: Delete all entries asks first, says it reaches iCloud, and Cancel keeps everything.
    func testDeleteAllAsksFirstThenRemovesEveryDay() {
        launch(seed: "streak", autostart: false, extra: ["-til-cloud", "saved"])
        openSettings()
        revealDeleteAll().tap()
        let alert = app.alerts["Delete all entries?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS 'from this iPhone and from iCloud'")).firstMatch.exists)
        screenshot("E16-delete-all-alert")
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["settings.export"].waitForExistence(timeout: 5), "Cancel keeps every entry")

        revealDeleteAll().tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["Nothing to export yet"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["settings.deleteAll"].exists, "nothing left to delete")
        app.buttons["settings.done"].tap()
        XCTAssertTrue(app.staticTexts["calendar.streaks"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["calendar.streaks"].label, "Complete a day to start a streak")
    }

    /// E17: on a new iPhone the daily question waits for the download, and offline it can be written anyway.
    func testANewIPhoneWaitsForTheDownloadBeforeAsking() throws {
        launch(extra: ["-til-cloud", "downloading"])
        XCTAssertTrue(element("restore.title").waitForExistence(timeout: 5))
        XCTAssertEqual(element("restore.detail").label, "41 days so far")
        XCTAssertTrue(app.staticTexts["Today’s question opens once they’re here."].exists)
        sleep(1)
        XCTAssertFalse(flowQuestion.exists, "the daily question waits for the download")
        screenshot("E17-new-iphone-downloading")
        try audit("New iPhone (downloading)")
    }

    func testOfflineOnANewIPhoneStillLetsYouWriteToday() throws {
        launch(extra: ["-til-cloud", "offline"])
        XCTAssertTrue(app.staticTexts["Can’t reach iCloud right now"].waitForExistence(timeout: 5))
        screenshot("E17-new-iphone-offline")
        try audit("New iPhone (offline)")
        app.buttons["restore.write"].tap()
        XCTAssertTrue(flowQuestion.waitForExistence(timeout: 5))
    }

    /// E18: when the download finishes, a quiet note says how many days came back, then Today asks about the promise
    /// the restored days hold, before any question opens.
    func testRestoredDaysAreAnnouncedThenYesterdaysPromiseIsAsked() {
        launch(seed: "streak", extra: ["-til-cloud", "restore"])
        XCTAssertTrue(element("restore.title").waitForExistence(timeout: 3), "the download shows first")
        XCTAssertFalse(flowQuestion.exists)
        let note = app.staticTexts["toast.message"]
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        XCTAssertEqual(note.label, "33 days restored from iCloud")
        screenshot("E18-restored")
        XCTAssertTrue(element("day.promise").waitForExistence(timeout: 8), "yesterday's promise came back with the days")
        waitGone(note)
        sleep(1)
        XCTAssertFalse(flowQuestion.exists, "the flow would cover yesterday's promise")
    }
}
