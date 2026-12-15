import XCTest

final class LanguageUITests: TILUITestCase {
    /// The tab not showing. Names change with the language and identifiers aren't reliable on tab buttons; there are
    /// two tabs, so from Today this is Calendar and from Calendar it is Today.
    private var otherTab: XCUIElement { app.tabBars.buttons.matching(NSPredicate(format: "isSelected == false")).firstMatch }
    private var todayTab: XCUIElement { otherTab }
    private var calendarTab: XCUIElement { otherTab }

    private func openSettings(titled title: String = "Settings") {
        calendarTab.tap()
        app.buttons["calendar.settings"].tap()
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
    }

    private var languageRow: XCUIElement { app.buttons["settings.language"] }
    private var backButton: XCUIElement { app.navigationBars.buttons.firstMatch }

    /// E24: choosing a language changes every word on the spot, the list included, and the list stays open.
    func testChoosingALanguageTakesEffectAtOnce() {
        launch(seed: "partial", autostart: false)
        openSettings()
        XCTAssertEqual(languageRow.value as? String, "English", "System shows the language in use")
        languageRow.tap()
        XCTAssertTrue(app.navigationBars["Language"].waitForExistence(timeout: 5))
        screenshot("E24-language-picker")

        XCTAssertTrue(app.buttons["language.system"].isSelected, "System until chosen")
        XCTAssertTrue(app.staticTexts["English, from your iPhone"].exists)
        XCTAssertTrue(app.buttons["language.system"].label.hasPrefix("System"))
        let names = app.scrollViews.buttons.allElementsBoundByIndex.compactMap {
            $0.identifier.hasPrefix("language.") && $0.identifier != "language.system" ? $0.label : nil
        }
        XCTAssertEqual(names.count, 33, "every shipped language")
        for name in ["Deutsch", "English", "Español", "Français", "日本語", "العربية"] {
            XCTAssertTrue(names.contains(name), "\(name), in its own name")
        }
        XCTAssertLessThan(names.firstIndex(of: "English")!, names.firstIndex(of: "Español")!, "in alphabetical order")

        app.buttons["language.es"].tap()
        XCTAssertTrue(app.navigationBars["Idioma"].waitForExistence(timeout: 5), "the picker is in Spanish at once")
        XCTAssertTrue(app.buttons["language.es"].isSelected)
        XCTAssertFalse(app.buttons["language.system"].isSelected)
        XCTAssertEqual(backButton.label, "Ajustes")
        screenshot("E24-language-picker-es")

        backButton.tap()
        XCTAssertTrue(app.navigationBars["Ajustes"].waitForExistence(timeout: 5), "the sheet behind it too")
        XCTAssertEqual(languageRow.value as? String, "Español")
        XCTAssertTrue(app.staticTexts["ASPECTO"].exists)
        XCTAssertTrue(app.buttons["Sistema"].isSelected, "the appearance control too")
        screenshot("E24-settings-es")

        app.buttons["settings.done"].tap()
        todayTab.tap()
        XCTAssertEqual(todayTitle.label, "Hoy", "and the screens underneath")
        screenshot("E24-today-es")
    }

    /// E25: the choice is iOS's own setting, so a relaunch comes up in it by itself; System puts the iPhone's
    /// language back at once, relaunch included.
    func testTheChoiceSurvivesARelaunchAndSystemPutsTheIPhonesLanguageBack() {
        launch(seed: "partial", autostart: false)
        openSettings()
        languageRow.tap()
        app.buttons["language.es"].tap()
        XCTAssertTrue(app.navigationBars["Idioma"].waitForExistence(timeout: 5))

        app.terminate()
        launch(reset: false, autostart: false, language: nil)
        XCTAssertEqual(todayTitle.label, "Hoy", "launched in Spanish without being told")
        openSettings(titled: "Ajustes")
        XCTAssertEqual(languageRow.value as? String, "Español")

        languageRow.tap()
        XCTAssertTrue(app.navigationBars["Idioma"].waitForExistence(timeout: 5))
        app.buttons["language.system"].tap()
        XCTAssertTrue(app.navigationBars["Language"].waitForExistence(timeout: 5), "English again, at once")
        XCTAssertTrue(app.buttons["language.system"].isSelected)
        app.buttons["settings.done"].tap()
        todayTab.tap()
        XCTAssertEqual(todayTitle.label, "Today")

        app.terminate()
        launch(reset: false, autostart: false, language: nil)
        XCTAssertEqual(todayTitle.label, "Today", "and after a relaunch")
    }

    /// E27: an iPhone in Spanish with nothing chosen: the app is in Spanish, Settings says so, and System is checked.
    func testAnIPhoneInSpanishGetsSpanishUnderSystem() {
        launch(seed: "partial", autostart: false, language: "es")
        XCTAssertEqual(todayTitle.label, "Hoy")
        openSettings(titled: "Ajustes")
        XCTAssertEqual(languageRow.value as? String, "Español")
        languageRow.tap()
        XCTAssertTrue(app.navigationBars["Idioma"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["language.system"].isSelected)
        XCTAssertTrue(app.staticTexts["Español, de tu iPhone"].exists)
        XCTAssertTrue(app.buttons["language.en"].exists)
        XCTAssertEqual(app.buttons["language.en"].label, "English", "still in its own name")
        screenshot("E27-spanish-iphone")
    }

    /// E26: the longest language and a right-to-left one, through every screen a day touches, with Apple's audit on each
    /// (clipped text, contrast, hit areas). In Arabic the layout mirrors: the first tab, Today, sits on the right.
    private func walkInLanguage(_ language: String) throws {
        // German compounds ("Einstellungen", the Settings app it points to) are hyphenated at the largest sizes.
        let hyphenates = language == "de"
        func audit(_ screen: String) throws { try self.audit("\(screen) (\(language))", longWordsHyphenate: hyphenates) }
        launch(seed: "partial", autostart: false, language: language)
        XCTAssertTrue(app.buttons["today.write"].waitForExistence(timeout: 5))
        screenshot("E26-\(language)-today")
        try audit("Today")

        app.buttons["today.write"].tap()
        waitForFocus(field("trigger"))
        screenshot("E26-\(language)-flow-step3")
        try audit("Flow step 3")
        dismissSheet()

        calendarTab.tap()
        XCTAssertTrue(app.staticTexts["calendar.title"].waitForExistence(timeout: 5))
        screenshot("E26-\(language)-calendar")
        try audit("Calendar")

        app.buttons["calendar.settings"].tap()
        XCTAssertTrue(languageRow.waitForExistence(timeout: 5))
        screenshot("E26-\(language)-settings")
        try audit("Settings")

        languageRow.tap()
        XCTAssertTrue(app.buttons["language.system"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["language.system"].isSelected, "the iPhone's language, under System")
        screenshot("E26-\(language)-picker")
        try audit("Language picker")
    }

    /// Settings at the largest text size, for the eye: labels and values stack, long words hyphenate.
    private func settingsAtTheLargestSize(_ language: String) {
        launch(seed: "partial", autostart: false, language: language,
               extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        calendarTab.tap()
        app.buttons["calendar.settings"].tap()
        XCTAssertTrue(languageRow.waitForExistence(timeout: 5))
        screenshot("E26-\(language)-settings-ax-xxxl-top")
        app.swipeUp()
        screenshot("E26-\(language)-settings-ax-xxxl-bottom")
        app.terminate()
    }

    func testGermanFitsEveryScreen() throws {
        settingsAtTheLargestSize("de")
        try walkInLanguage("de")
    }

    func testArabicMirrorsAndFitsEveryScreen() throws {
        launch(seed: "partial", autostart: false, language: "ar")
        // Launched on Today, so the selected tab is Today.
        let today = app.tabBars.buttons.matching(NSPredicate(format: "isSelected == true")).firstMatch, calendar = otherTab
        XCTAssertTrue(today.exists && calendar.exists)
        XCTAssertGreaterThan(today.frame.minX, calendar.frame.minX, "right to left: Today, the first tab, is on the right")
        screenshot("E26-ar-tabs")
        app.terminate()
        try walkInLanguage("ar")
    }
}
