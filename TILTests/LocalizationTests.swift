import Foundation
import Testing
@testable import TIL

/// Plural forms live in the string catalog, so a count of one is the case that proves they are wired up.
@Suite("Localization")
struct LocalizationTests {
    @Test func countsInWordsAgreeWithTheirNoun() {
        #expect(NumberWords.minutes(1) == "one minute")
        #expect(NumberWords.minutes(5) == "five minutes")
        #expect(NumberWords.minutes(1, capitalized: true) == "One minute")
        #expect(NumberWords.questions(1) == "One question")
        #expect(NumberWords.questionsLeft(3) == "Three questions left")
    }

    @Test func countsInDigitsAgreeWithTheirNoun() {
        #expect(String(localized: "\(1) days restored from iCloud") == "1 day restored from iCloud")
        #expect(String(localized: "\(41) days restored from iCloud") == "41 days restored from iCloud")
        #expect(String(localized: "Blocker · \(1) days") == "Blocker · 1 day")
    }

    @Test func numbersAreSpelledInTheAppsLanguageNotTheRegions() {
        #expect(NumberWords.language.language.languageCode == .english)
        #expect(NumberWords.spelled(3) == "three")
    }
}
