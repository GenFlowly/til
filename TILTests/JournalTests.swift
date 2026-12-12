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
        let receipt = try await journal.save(Fixtures.entry(Fixtures.today, learnt: [" padded "]))
        #expect(journal.revision == 1)
        #expect(receipt.entry.bullets(for: .learnt).map(\.text) == ["padded"])
        #expect(await memory.remembered == [receipt.entry])
    }

    @Test func refusesFutureDays() async throws {
        let journal = try Fixtures.journal()
        await #expect(throws: JournalError.futureDay(Fixtures.today.adding(days: 1))) {
            try await journal.save(Fixtures.complete(Fixtures.today.adding(days: 1)))
        }
        #expect(journal.revision == 0)
    }

    @Test func locksPastDays() async throws {
        let journal = try Fixtures.journal()
        let yesterday = Fixtures.today.adding(days: -1)
        #expect(journal.isEditable(Fixtures.today))
        #expect(!journal.isEditable(yesterday))
        await #expect(throws: JournalError.lockedDay(yesterday)) { try await journal.save(Fixtures.complete(yesterday)) }
        await #expect(throws: JournalError.lockedDay(yesterday)) {
            try await journal.save(Fixtures.complete(yesterday), editingSince: Fixtures.today)
        }
        #expect(try await journal.entry(for: yesterday).isEmpty)
        #expect(journal.revision == 0)
        #expect(JournalError.lockedDay(yesterday).localizedDescription == "Past days are locked.")
    }

    @Test func noteStartedBeforeMidnightStillSavesAfterIt() async throws {
        let clock = TestClock(Fixtures.now)
        let journal = try Fixtures.journal(clock: clock)
        let openedOn = journal.today
        clock.date = ISO8601DateFormatter().date(from: "2026-12-12T00:02:00-08:00")!
        #expect(!journal.isEditable(Fixtures.today))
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
        #expect(try await journal.entry(for: Fixtures.today).filledPrompts == [.learnt, .accomplished])
    }
}
