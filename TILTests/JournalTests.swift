import Foundation
import Testing
@testable import TIL

/// Journal against a real SQLite file: the integration path every screen uses.
@Suite("Journal integration")
@MainActor
struct JournalTests {
    @Test func saveBumpsRevisionAndFeedsMemory() async throws {
        let memory = RecordingMemory()
        let path = Fixtures.temporaryDatabasePath()
        defer { try? FileManager.default.removeItem(atPath: path) }
        let journal = try Fixtures.journal(store: SQLiteEntryStore(path: path), memory: memory)
        #expect(journal.revision == 0)
        let receipt = try await journal.save(Fixtures.entry(Fixtures.today, [.outcome: " padded "]))
        #expect(journal.revision == 1)
        #expect(receipt.entry.value(.outcome) == "padded")
        #expect(await memory.remembered == [receipt.entry])
    }

    @Test func refusesFutureDays() async throws {
        let journal = try Fixtures.journal()
        let tomorrow = Fixtures.today.adding(days: 1)
        await #expect(throws: JournalError.futureDay(tomorrow)) { try await journal.save(Fixtures.complete(tomorrow)) }
        #expect(journal.revision == 0)
    }

    @Test func onlyTodayCanGainAnswers() async throws {
        let journal = try Fixtures.journal()
        #expect(journal.canAdd(to: Fixtures.today))
        #expect(!journal.canAdd(to: Fixtures.today.adding(days: -1)))
    }

    @Test func anEmptyPastDayStaysMissed() async throws {
        let journal = try Fixtures.journal()
        let yesterday = Fixtures.today.adding(days: -1)
        await #expect(throws: JournalError.lockedDay(yesterday)) { try await journal.save(Fixtures.complete(yesterday)) }
        await #expect(throws: JournalError.lockedDay(yesterday)) {
            try await journal.save(Fixtures.complete(yesterday), editingSince: Fixtures.today)
        }
        #expect(try await journal.entry(for: yesterday).isEmpty)
        #expect(journal.revision == 0)
        #expect(JournalError.lockedDay(yesterday).localizedDescription == "Past days can be corrected, not filled in.")
    }

    @Test func aPastDayCanBeCorrectedButNotFilledIn() async throws {
        let journal = try Fixtures.journal()
        let past = Fixtures.day("2026-12-10")
        _ = try await journal.store.save(Fixtures.full(past), at: Fixtures.now)
        let stored = try await journal.entry(for: past)

        var edited = stored
        edited.set(.outcome, "Shipped the fix, and the tests")
        try await journal.save(edited)
        #expect(try await journal.entry(for: past).value(.outcome) == "Shipped the fix, and the tests")

        var trimmed = edited
        trimmed.remove(.helped)
        try await journal.save(trimmed)
        #expect(!(try await journal.entry(for: past).has(.helped)))

        var added = trimmed
        added.set(.helped, "Backfilled later")
        await #expect(throws: JournalError.lockedDay(past)) { try await journal.save(added) }

        try await journal.save(stored, restoring: true)
        #expect(try await journal.entry(for: past).has(.helped), "Undo puts back what was deleted")
    }

    @Test func noteStartedBeforeMidnightStillSavesAfterIt() async throws {
        let clock = TestClock(Fixtures.now)
        let journal = try Fixtures.journal(clock: clock)
        let openedOn = journal.today
        clock.date = ISO8601DateFormatter().date(from: "2026-12-12T00:02:00-08:00")!
        #expect(!journal.canAdd(to: Fixtures.today))
        let receipt = try await journal.save(Fixtures.complete(Fixtures.today), editingSince: openedOn)
        #expect(receipt.firstCompletion)
        #expect(try await journal.entry(for: Fixtures.today).isComplete)
    }

    @Test func todayFollowsTheClockAndTimeZone() throws {
        let clock = TestClock(Fixtures.now)
        let journal = try Fixtures.journal(clock: clock)
        #expect(journal.today == Fixtures.today)
        clock.date = ISO8601DateFormatter().date(from: "2026-12-12T00:01:00-08:00")!
        #expect(journal.today == Fixtures.day("2026-12-12"))
    }

    @Test func yesterdaysPromise() async throws {
        let journal = try Fixtures.journal()
        #expect(try await journal.yesterdaysPromise() == nil)
        _ = try await journal.store.save(Fixtures.full(Fixtures.today.adding(days: -1)), at: Fixtures.now)
        #expect(try await journal.yesterdaysPromise()?.sentence == "If standup ends, I will open the hardest ticket first.")
    }

    @Test func monthStatsCountTheCurrentMonthSoFar() async throws {
        let journal = try Fixtures.journal()
        let store = journal.store
        _ = try await store.save(Fixtures.complete(Fixtures.day("2026-11-30"), check: .yes), at: Fixtures.now)
        _ = try await store.save(Fixtures.entry(Fixtures.day("2026-12-01"), [.outcome: "o", .cause: "energy", .action: "a"], check: .yes), at: Fixtures.now)
        _ = try await store.save(Fixtures.entry(Fixtures.day("2026-12-02"), [.outcome: "o", .cause: "planning", .action: "a"], check: .no), at: Fixtures.now)
        _ = try await store.save(Fixtures.entry(Fixtures.day("2026-12-03"), [.cause: "planning"], check: .partly), at: Fixtures.now)
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "o"], check: .yes), at: Fixtures.now)
        let stats = try await journal.monthStats(for: Fixtures.today)
        #expect(stats.daysSoFar == 11)
        #expect(stats.daysComplete == 2)
        #expect(stats.promisesChecked == 4)
        #expect(stats.promisesKept == 2)
        #expect(stats.topCause == .planning)
        #expect(stats.topCauseDays == 2)
        let empty = try await journal.monthStats(for: Fixtures.day("2027-01-05"))
        #expect(empty == MonthStats(), "a month that hasn't started has no stats")
    }

    @Test func allEntriesNewestFirst() async throws {
        let journal = try Fixtures.journal()
        #expect(try await journal.allEntries().isEmpty)
        _ = try await journal.store.save(Fixtures.complete(Fixtures.day("2026-12-01")), at: Fixtures.now)
        _ = try await journal.store.save(Fixtures.complete(Fixtures.day("2026-12-09")), at: Fixtures.now)
        _ = try await journal.store.save(Fixtures.entry(Fixtures.day("2026-12-05"), check: .yes), at: Fixtures.now)
        #expect(try await journal.allEntries().map(\.day.day) == [9, 1])
    }

    @Test func storeErrorsSurface() async throws {
        let journal = try Fixtures.journal(store: BrokenStore())
        await #expect(throws: BrokenStore.Failure.self) { try await journal.save(Fixtures.complete(Fixtures.today)) }
        #expect(journal.revision == 0)
    }

    @Test func demoDataProducesTheDocumentedStreaks() async throws {
        let journal = try Fixtures.journal()
        try await DemoData.seed(.partial, into: journal)
        let streaks = try await journal.streaks()
        #expect(streaks.current(today: Fixtures.today) == 12)
        #expect(streaks.longest() == 21)
        let today = try await journal.entry(for: Fixtures.today)
        #expect(today.filledSections == [.accomplished, .fellShort])
        #expect(today.promiseCheck == .yes)
        #expect(try await journal.yesterdaysPromise() != nil)
    }
}
