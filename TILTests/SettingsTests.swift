import Foundation
import Testing
@testable import TIL

@Suite("Settings")
@MainActor
struct SettingsTests {
    @Test func defaults() {
        let settings = AppSettings(defaults: Fixtures.defaults(), scheduler: FakeScheduler(grants: true))
        #expect(settings.appearance == .system)
        #expect(settings.appearance.colorScheme == nil)
        #expect(!settings.dailyQuestionEnabled)
        #expect(settings.dailyQuestionMinutes == 21 * 60)
        #expect(settings.timeboxMinutes == 3, "the App Store listing promises a three-minute review")
    }

    @Test func choicesPersistAcrossLaunches() {
        let defaults = Fixtures.defaults()
        let first = AppSettings(defaults: defaults, scheduler: FakeScheduler(grants: true))
        first.appearance = .dark
        first.timeboxMinutes = 10
        first.dailyQuestionMinutes = 18 * 60 + 30
        let second = AppSettings(defaults: defaults, scheduler: FakeScheduler(grants: true))
        #expect(second.appearance == .dark)
        #expect(second.appearance.colorScheme == .dark)
        #expect(second.timeboxMinutes == 10)
        #expect(second.dailyQuestionMinutes == 18 * 60 + 30)
    }

    @Test func anUnknownTimeboxFallsBackToTheDefault() {
        let defaults = Fixtures.defaults()
        defaults.set(7, forKey: AppSettings.Keys.timeboxMinutes)
        #expect(AppSettings(defaults: defaults, scheduler: FakeScheduler(grants: true)).timeboxMinutes == 3)
        #expect(AppSettings.timeboxTitle(0) == "Off")
        #expect(AppSettings.timeboxTitle(10) == "10 min")
    }

    /// The length is saved only when someone picks one. A new default reaches everyone who never chose, and a choice
    /// already made stays, including 5, the earlier default.
    @Test func aNewDefaultReachesOnlyThoseWhoNeverChose() {
        #expect(AppSettings.timeboxOptions == [0, 3, 5, 10])

        let untouched = Fixtures.defaults()
        let settings = AppSettings(defaults: untouched, scheduler: FakeScheduler(grants: true))
        #expect(settings.timeboxMinutes == 3)
        #expect(untouched.object(forKey: AppSettings.Keys.timeboxMinutes) == nil, "showing the default never saves it")

        for chosen in AppSettings.timeboxOptions {
            let defaults = Fixtures.defaults()
            defaults.set(chosen, forKey: AppSettings.Keys.timeboxMinutes)
            #expect(AppSettings(defaults: defaults, scheduler: FakeScheduler(grants: true)).timeboxMinutes == chosen)
        }
    }

    @Test func dailyQuestionSchedulesWhenAllowed() async {
        let scheduler = FakeScheduler(grants: true)
        let settings = AppSettings(defaults: Fixtures.defaults(), scheduler: scheduler)
        await settings.setDailyQuestion(true)
        #expect(settings.dailyQuestionEnabled)
        #expect(!settings.notificationsDenied)
        #expect(await scheduler.scheduled == [21 * 60])
        await settings.setDailyQuestion(false)
        #expect(!settings.dailyQuestionEnabled)
        #expect(await scheduler.cancels == 1)
    }

    @Test func dailyQuestionTurnsBackOffWhenRefused() async {
        let scheduler = FakeScheduler(grants: false)
        let settings = AppSettings(defaults: Fixtures.defaults(), scheduler: scheduler)
        await settings.setDailyQuestion(true)
        #expect(!settings.dailyQuestionEnabled)
        #expect(settings.notificationsDenied)
        #expect(await scheduler.scheduled.isEmpty)
    }

    // MARK: Language

    /// The real `LanguageOverride.apply` is process-wide, so these record what the settings would put in force.
    private final class AppliedLanguages: @unchecked Sendable {
        var codes: [String?] = []
    }

    private func settings(_ store: (defaults: UserDefaults, domain: String), scheduler: FakeScheduler = FakeScheduler(grants: true),
                          applied: AppliedLanguages = AppliedLanguages()) -> AppSettings {
        AppSettings(defaults: store.defaults, domain: store.domain, scheduler: scheduler) { applied.codes.append($0) }
    }

    @Test func languageIsKeptAsIOSsOwnSettingSoBothPlacesAgree() {
        let store = Fixtures.settingsStore()
        let applied = AppliedLanguages()
        let settings = settings(store, applied: applied)
        let system = LanguageCatalog.systemChoice().code
        #expect(settings.language == nil, "System until chosen")
        #expect(settings.languageInUse.code == system)
        #expect(applied.codes == [system], "a launch puts the language in use in force")
        #expect(settings.locale.language.languageCode?.identifier == system)

        settings.language = "es"
        #expect(store.defaults.persistentDomain(forName: store.domain)?[AppSettings.Keys.appleLanguages] as? [String] == ["es"])
        #expect(settings.languageInUse.name == "Español")
        #expect(settings.locale.language.languageCode?.identifier == "es")
        #expect(settings.locale.region == Locale.current.region, "the iPhone's region stays")
        #expect(applied.codes == [system, "es"], "the running app answers in it at once")

        let relaunched = self.settings(store)
        #expect(relaunched.language == "es")

        settings.language = nil
        #expect(store.defaults.persistentDomain(forName: store.domain)?[AppSettings.Keys.appleLanguages] == nil)
        #expect(applied.codes == [system, "es", system], "System puts the iPhone's language in force, not the launch one")
        #expect(settings.locale.language.languageCode?.identifier == system)
    }

    @Test func aLanguageChosenInIOSSettingsReadsAsTheShippedOne() {
        let store = Fixtures.settingsStore()
        store.defaults.set(["es-ES", "en-US"], forKey: AppSettings.Keys.appleLanguages)
        #expect(settings(store).language == "es")

        store.defaults.set(["hr-HR"], forKey: AppSettings.Keys.appleLanguages)
        let unknown = settings(store)
        #expect(unknown.language == nil, "a language the app doesn't ship reads as System")
        #expect(store.defaults.persistentDomain(forName: store.domain)?[AppSettings.Keys.appleLanguages] as? [String] == ["hr-HR"],
                "and is left alone")
    }

    @Test func theReminderFollowsTheLanguage() async {
        let scheduler = FakeScheduler(grants: true)
        let settings = settings(Fixtures.settingsStore(), scheduler: scheduler)
        await settings.refreshDailyQuestion()
        #expect(await scheduler.scheduled.isEmpty, "off: nothing to refresh, and no permission asked")
        #expect(await scheduler.requests == 0)

        await settings.setDailyQuestion(true)
        await settings.refreshDailyQuestion()
        #expect(await scheduler.scheduled == [21 * 60, 21 * 60], "on: a launch schedules it again")
        #expect(await scheduler.requests == 1)

        settings.language = "es"
        // The reschedule runs in its own task.
        for _ in 0..<100 where await scheduler.scheduled.count < 3 { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(await scheduler.scheduled.count == 3, "a language change schedules it again too")

        #expect(NotificationScheduler.content().title == "What did you ship today?")
        LanguageOverride.$scoped.withValue("es") {
            #expect(NotificationScheduler.content().title == "¿Qué has terminado hoy?")
            #expect(NotificationScheduler.content().body == "Tres respuestas cortas. Una línea cada una basta.")
        }
    }

    @Test func questionTimeRoundTripsThroughTheTimePicker() {
        let settings = AppSettings(defaults: Fixtures.defaults(), scheduler: FakeScheduler(grants: true))
        let picked = Fixtures.calendar.date(bySettingHour: 7, minute: 45, second: 0, of: Fixtures.now)!
        settings.setQuestionTime(picked, calendar: Fixtures.calendar)
        #expect(settings.dailyQuestionMinutes == 7 * 60 + 45)
        let shown = Fixtures.calendar.dateComponents([.hour, .minute], from: settings.questionTime(calendar: Fixtures.calendar))
        #expect(shown.hour == 7 && shown.minute == 45)
    }
}

@Suite("Export")
struct ExportTests {
    @Test func markdownHasEveryDayNewestFirst() {
        var older = Fixtures.full(Fixtures.day("2026-12-09"))
        older.promiseCheck = .partly
        let newer = Fixtures.entry(Fixtures.today, [.outcome: "Shipped the calendar", .learnt: "A v0 note"])
        let text = JournalExport.markdown([older, newer], calendar: Fixtures.calendar)
        #expect(text.hasPrefix("# TIL entries\n"))
        let friday = text.range(of: "## Friday, December 11, 2026")!
        let wednesday = text.range(of: "## Wednesday, December 9, 2026")!
        #expect(friday.lowerBound < wednesday.lowerBound)
        #expect(text.contains("Yesterday\u{2019}s promise: Partly"))
        #expect(text.contains("### Accomplished\n- Outcome: Shipped the fix\n- What helped: Pairing"))
        #expect(text.contains("- Cause: planning"))
        #expect(text.contains("### Tomorrow's promise\n- If standup ends, I will open the hardest ticket first.\n- Done when the ticket has a PR by 3pm."))
        #expect(text.contains("- Learnt: A v0 note"))
    }

    @Test func emptyJournal() {
        #expect(JournalExport.markdown([], calendar: Fixtures.calendar).contains("Nothing written yet."))
    }

    /// The export is a plain copy of the journal, so it is removable in one go, along with the file v0.2 left behind.
    @Test func exportFilesAreWrittenForTheShareSheetAndRemovedAfter() throws {
        let manager = FileManager.default
        let legacy = manager.temporaryDirectory.appendingPathComponent("TIL entries.md")
        try Data("old".utf8).write(to: legacy)
        let url = try JournalExport.writeFile("# TIL entries")
        #expect(url.lastPathComponent == "TIL entries.md")
        #expect(url.path.hasPrefix(JournalExport.folder.path))
        #expect(try String(contentsOf: url, encoding: .utf8) == "# TIL entries")
        JournalExport.removeFiles()
        #expect(!manager.fileExists(atPath: url.path))
        #expect(!manager.fileExists(atPath: JournalExport.folder.path))
        #expect(!manager.fileExists(atPath: legacy.path))
    }
}
