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
