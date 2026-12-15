import Foundation
import Testing
@testable import TIL

@Suite("Language catalog")
struct LanguageCatalogTests {
    @Test func listsWhatTheBundleShipsNamedInItself() {
        let codes = LanguageCatalog.shipped.map(\.code)
        #expect(!codes.contains("Base"))
        #expect(codes.contains("en") && codes.contains("es"))
        #expect(Set(codes) == Set(Bundle.main.localizations.filter { $0 != "Base" }), "one entry per .lproj")
        #expect(LanguageCatalog.language(for: "en")?.name == "English")
        #expect(LanguageCatalog.language(for: "es")?.name == "Español")
        #expect(LanguageCatalog.name(of: "de") == "Deutsch")
        #expect(LanguageCatalog.name(of: "ja") == "日本語")
        #expect(LanguageCatalog.name(of: "pt-BR") == "Português (Brasil)")
        let names = LanguageCatalog.shipped.map(\.name)
        #expect(names == names.sorted { $0.compare($1, locale: Locale(identifier: "en")) == .orderedAscending })
    }

    @Test func matchesWhatIOSWritesToAShippedLanguage() {
        #expect(LanguageCatalog.match("es")?.code == "es")
        #expect(LanguageCatalog.match("es-ES")?.code == "es", "iOS Settings writes a region")
        #expect(LanguageCatalog.match("es-MX")?.code == "es")
        #expect(LanguageCatalog.match("en-GB")?.code == "en")
        #expect(LanguageCatalog.match("xx") == nil)
    }

    @Test func systemIsTheFirstIPhoneLanguageTheAppShips() {
        #expect(LanguageCatalog.systemChoice(deviceLanguages: ["hr-HR", "es-ES", "en"]).code == "es", "Croatian isn't shipped")
        #expect(LanguageCatalog.systemChoice(deviceLanguages: ["en-US"]).code == "en")
        #expect(LanguageCatalog.systemChoice(deviceLanguages: ["hr-HR"]).code == "en", "nothing shipped falls back to English")
        #expect(LanguageCatalog.systemChoice(deviceLanguages: []).code == "en")
    }
}

/// The language is put in force for the test's own task only (`LanguageOverride.scoped`), so the suites running
/// alongside keep reading English.
@Suite("Language override")
struct LanguageOverrideTests {
    @Test func stringsPluralsAndNumberWordsFollowTheChosenLanguage() {
        LanguageOverride.$scoped.withValue("es") {
            #expect(LanguageOverride.code == "es")
            #expect(String(app: "Settings") == "Ajustes")
            #expect(String(app: "\(1) days restored from iCloud") == "1 día restaurado desde iCloud")
            #expect(String(app: "\(41) days restored from iCloud") == "41 días restaurados desde iCloud")
            #expect(NumberWords.spelled(3) == "tres")
            #expect(String(app: "Scrolls to this month") == "Scrolls to this month", "a key without Spanish falls back to English, not the key")
            #expect(String(localized: "Settings") == "Settings", "Foundation's own lookup keeps the launch language, which is why the app doesn't use it")
        }
        // Outside the scope: whatever the test host launched in (its own AppSettings puts that in force), not Spanish.
        #expect(LanguageOverride.code != "es")
        #expect(String(app: "Settings") == "Settings")
        #expect(NumberWords.spelled(3) == "three")
    }

    @Test func applyingProcessWideTakesOnlyALanguageTheBundleShips() {
        // The real apply is process-wide, so this only checks what it records, with no language that other suites
        // could observe: "xx" is refused and nil clears.
        LanguageOverride.apply("xx")
        #expect(LanguageOverride.code == nil)
        LanguageOverride.apply(nil)
        #expect(LanguageOverride.code == nil)
    }

    @Test func datesFollowToo() {
        let friday = Fixtures.day("2026-12-11")
        #expect(DayFormat.long(friday, calendar: Fixtures.calendar) == "Friday, December 11")
        #expect(WeekLayout.symbols(Fixtures.calendar, short: false).first == "Sunday")
        LanguageOverride.$scoped.withValue("es") {
            #expect(DayFormat.long(friday, calendar: Fixtures.calendar) == "viernes, 11 de diciembre")
            #expect(WeekLayout.symbols(Fixtures.calendar, short: false).first == "domingo")
        }
    }
}
