import Foundation
import Testing
@testable import TIL

@Suite("Today")
@MainActor
struct TodayViewModelTests {
    @Test func loadsProgressStreakAndWeek() async throws {
        let journal = try Fixtures.journal()
        try await DemoData.seed(.partial, into: journal)
        let model = TodayViewModel(journal: journal)
        await model.load()
        #expect(model.progressText == "2 of 3")
        #expect(model.streak == 12)
        #expect(model.dateText == "Friday, December 11")
        #expect(model.week.map(\.day.day) == [6, 7, 8, 9, 10, 11, 12])
        #expect(model.week.map(\.symbol) == ["S", "M", "T", "W", "T", "F", "S"])
        #expect(model.week[5].isToday && model.week[5].filled == [.learnt, .accomplished])
        #expect(model.week[6].isFuture && model.week[6].filled.isEmpty)
        #expect(model.week[4].filled.count == 3)
        #expect(model.loadError == nil)
    }

    @Test func emptyJournalHasNoStreak() async throws {
        let model = TodayViewModel(journal: try Fixtures.journal())
        await model.load()
        #expect(model.progressText == "0 of 3")
        #expect(model.streak == 0)
    }

    @Test func rollsOverAtMidnight() async throws {
        let clock = TestClock(Fixtures.now)
        let journal = try Fixtures.journal(clock: clock)
        try await journal.save(Fixtures.complete(Fixtures.today))
        let model = TodayViewModel(journal: journal)
        await model.load()
        #expect(model.progressText == "3 of 3")
        #expect(model.streak == 1)
        clock.date = ISO8601DateFormatter().date(from: "2026-12-12T00:05:00-08:00")!
        await model.load()
        #expect(model.day == Fixtures.day("2026-12-12"))
        #expect(model.progressText == "0 of 3")
        #expect(model.streak == 1, "yesterday's streak survives while today is open")
    }

    @Test func reportsStoreFailures() async throws {
        let model = TodayViewModel(journal: try Fixtures.journal(store: BrokenStore()))
        await model.load()
        #expect(model.loadError != nil)
    }
}

@Suite("Calendar")
@MainActor
struct CalendarViewModelTests {
    private func loaded() async throws -> CalendarViewModel {
        let journal = try Fixtures.journal()
        try await DemoData.seed(.partial, into: journal)
        let model = CalendarViewModel(journal: journal)
        await model.load()
        return model
    }

    @Test func showsTheCurrentMonthWithStats() async throws {
        let model = try await loaded()
        #expect(model.monthTitle == "December")
        #expect(model.yearTitle == "2026")
        #expect(model.currentStreak == 12)
        #expect(model.longestStreak == 21)
        #expect(model.completeThisMonth == 10)
        #expect(model.selected == Fixtures.today)
        #expect(model.selectedEntry.filledPrompts == [.learnt, .accomplished])
        let cells = model.weeks.flatMap { $0 }.compactMap { $0 }
        #expect(cells.count == 31)
        #expect(cells.first { $0.isToday }?.day == Fixtures.today)
        #expect(cells.filter(\.isFuture).count == 20)
        #expect(cells.first { $0.day.day == 10 }?.filled.count == 3)
        #expect(!model.canShowNextMonth)
    }

    @Test func movesBetweenMonths() async throws {
        let model = try await loaded()
        await model.showNextMonth()
        #expect(model.monthTitle == "December", "no browsing into the future")
        await model.showPreviousMonth()
        #expect(model.monthTitle == "November")
        #expect(model.selected == Fixtures.day("2026-11-30"))
        #expect(model.completeThisMonth == 3, "Nov 29-30 from the current run plus Nov 1 from the older one")
        #expect(model.canShowNextMonth)
        await model.showNextMonth()
        #expect(model.selected == Fixtures.today)
    }

    @Test func selectsPastDaysButNotFutureOnes() async throws {
        let model = try await loaded()
        await model.select(Fixtures.day("2026-12-10"))
        #expect(model.selected == Fixtures.day("2026-12-10"))
        #expect(model.selectedEntry.isComplete)
        await model.select(Fixtures.day("2026-12-12"))
        #expect(model.selected == Fixtures.day("2026-12-10"))
    }
}

@Suite("Past day")
@MainActor
struct DayDetailViewModelTests {
    @Test func pagesBetweenDaysUpToToday() async throws {
        let journal = try Fixtures.journal()
        try await DemoData.seed(.streak, into: journal)
        let model = DayDetailViewModel(journal: journal, day: Fixtures.day("2026-12-10"))
        await model.load()
        #expect(model.title == "Thursday, Dec 10")
        #expect(model.entry.isComplete)
        #expect(!model.isEditable, "past days are locked")
        #expect(model.previousTitle == "Wednesday, Dec 9")
        #expect(model.canShowNext)
        await model.showNext()
        #expect(model.day == Fixtures.today)
        #expect(model.entry.isEmpty)
        #expect(model.isEditable, "today stays editable from the calendar")
        #expect(!model.canShowNext)
        await model.showNext()
        #expect(model.day == Fixtures.today)
        await model.showPrevious()
        await model.showPrevious()
        #expect(model.day == Fixtures.day("2026-12-09"))
    }
}
