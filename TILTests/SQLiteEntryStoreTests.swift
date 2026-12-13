import Foundation
import Testing
@testable import TIL

@Suite("SQLite entry store")
struct SQLiteEntryStoreTests {
    let now = Fixtures.now

    @Test func emptyDayReadsAsEmpty() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        #expect(try await store.entry(for: Fixtures.today) == DayEntry(day: Fixtures.today))
        #expect(try await store.earliestDay() == nil)
    }

    @Test func roundTripsEveryFieldAndThePromiseCheck() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        var entry = Fixtures.full(Fixtures.today)
        entry.promiseCheck = .partly
        _ = try await store.save(entry, at: now)
        let read = try await store.entry(for: Fixtures.today)
        #expect(read == entry.normalized)
        #expect(read.promiseCheck == .partly)
        #expect(read.cause == .planning)
    }

    @Test func saveReplacesTheWholeDay() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        _ = try await store.save(Fixtures.full(Fixtures.today), at: now)
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "only this"]), at: now)
        let read = try await store.entry(for: Fixtures.today)
        #expect(read.filledFields == [.outcome])
        #expect(read.value(.outcome) == "only this")
        #expect(read.promiseCheck == nil)
    }

    @Test func blankValuesAreNeverStored() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        let receipt = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "  ", .helped: " x ", .intended: "\n"]), at: now)
        #expect(receipt.entry.filledFields == [.helped])
        #expect(receipt.entry.value(.helped) == "x")
        #expect(try await store.entry(for: Fixtures.today).filledFields == [.helped])
    }

    @Test func aDayWithOnlyAPromiseCheckIsKept() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        _ = try await store.save(Fixtures.entry(Fixtures.today, check: .no), at: now)
        let read = try await store.entry(for: Fixtures.today)
        #expect(read.promiseCheck == .no)
        #expect(read.isEmpty)
        #expect(try await store.earliestDay() == nil, "a promise check alone isn't writing")
    }

    @Test func firstCompletionIsReportedOnce() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        let partial = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "a", .intended: "b"]), at: now)
        #expect(!partial.firstCompletion)
        #expect(try await store.save(Fixtures.complete(Fixtures.today), at: now).firstCompletion)
        #expect(!(try await store.save(Fixtures.complete(Fixtures.today), at: now).firstCompletion))
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "a"]), at: now)
        #expect(!(try await store.save(Fixtures.complete(Fixtures.today), at: now).firstCompletion),
                "celebrate a day only once, even after it is edited back to complete")
    }

    @Test func completeDaysNeedAllThreeSections() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        _ = try await store.save(Fixtures.complete(Fixtures.day("2026-12-09")), at: now)
        _ = try await store.save(Fixtures.full(Fixtures.day("2026-12-10")), at: now)
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "a", .helped: "b", .intended: "c"]), at: now)
        #expect(try await store.completeDays() == [Fixtures.day("2026-12-09"), Fixtures.day("2026-12-10")])
    }

    @Test func readsADateRangeAndTheEarliestDay() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        for day in ["2026-11-30", "2026-12-01", "2026-12-31", "2027-01-01"].map(Fixtures.day) {
            _ = try await store.save(Fixtures.complete(day), at: now)
        }
        let december = try await store.entries(from: Fixtures.day("2026-12-01"), through: Fixtures.day("2026-12-31"))
        #expect(Set(december.keys) == [Fixtures.day("2026-12-01"), Fixtures.day("2026-12-31")])
        #expect(try await store.earliestDay() == Fixtures.day("2026-11-30"))
    }

    @Test func keepsAwkwardTextIntact() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        let texts: [EntryField: String] = [.outcome: "It's \"quoted\" — ✓ 🚀 naïve", .helped: "'); DROP TABLE fields; --",
                                           .intended: "日本語のメモ", .prevented: "%_\\ backslash"]
        _ = try await store.save(Fixtures.entry(Fixtures.today, texts), at: now)
        let read = try await store.entry(for: Fixtures.today)
        for (field, text) in texts { #expect(read.value(field) == text) }
    }

    private func decode(_ change: PendingChange) throws -> DaySnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(DaySnapshot.self, from: change.payload)
    }

    /// A changed day is queued once, as it is now: no earlier version of its text is kept for sync.
    @Test func pendingChangesCarryOnlyTheCurrentDay() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "first draft", .intended: "deleted later"]), at: now)
        _ = try await store.save(Fixtures.complete(Fixtures.today, check: .yes), at: now)
        let pending = try await store.pendingChanges(limit: 10)
        #expect(pending.map(\.day) == [Fixtures.today])
        #expect(pending[0].revision == 2)
        let snapshot = try decode(pending[0])
        #expect(snapshot.schema == 2)
        #expect(snapshot.day == "2026-12-11")
        #expect(snapshot.fields == ["outcome": "o", "cause": "planning", "action": "a"])
        #expect(snapshot.promiseCheck == "yes")
        #expect(snapshot.completedAt != nil)
        #expect(!String(decoding: pending[0].payload, as: UTF8.self).contains("first draft"))
        try await store.markSynced(pending)
        #expect(try await store.pendingChanges(limit: 10).isEmpty)
    }

    /// A day saved again while its sync was in flight stays pending, with the newer version.
    @Test func aSaveDuringSyncKeepsTheDayPending() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "a"]), at: now)
        let inFlight = try await store.pendingChanges(limit: 10)
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "b"]), at: now)
        try await store.markSynced(inFlight)
        let left = try await store.pendingChanges(limit: 10)
        #expect(left.map(\.revision) == [2])
        #expect(try decode(left[0]).fields == ["outcome": "b"])
    }

    /// Deleting a whole day's answers still syncs: the day goes out empty.
    @Test func anEmptiedDayIsQueuedWithNoFields() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "a"]), at: now)
        _ = try await store.save(Fixtures.entry(Fixtures.today, [:]), at: now)
        #expect(try decode(try await store.pendingChanges(limit: 10)[0]).fields.isEmpty)
    }

    /// Edited and deleted text is gone from the database file and its log, not only from the screen.
    @Test func replacedAndDeletedTextLeavesNoTraceOnDisk() async throws {
        let path = Fixtures.temporaryDatabasePath()
        defer { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) } }
        let store = try SQLiteEntryStore(path: path)
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "ZEBRA-OLD-WORDING", .intended: "ZEBRA-DELETED"]), at: now)
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "kept wording"]), at: now)
        let bytes = try Self.fileBytes(path)
        #expect(bytes.contains("kept wording"))
        #expect(!bytes.contains("ZEBRA"), "earlier wording survives somewhere in the files")
    }

    static func fileBytes(_ path: String) throws -> String {
        var data = Data()
        for suffix in ["", "-wal"] {
            if let part = FileManager.default.contents(atPath: path + suffix) { data.append(part) }
        }
        return String(decoding: data, as: UTF8.self)
    }

    @Test func persistsAcrossReopenAndMigratesOnce() async throws {
        let path = Fixtures.temporaryDatabasePath()
        defer { try? FileManager.default.removeItem(atPath: path) }
        do {
            let store = try SQLiteEntryStore(path: path)
            _ = try await store.save(Fixtures.complete(Fixtures.today), at: now)
        }
        let reopened = try SQLiteEntryStore(path: path)
        #expect(try await reopened.entry(for: Fixtures.today).isComplete)
        let db = try SQLiteDatabase(path: path)
        #expect(try db.userVersion == SQLiteEntryStore.schemaVersion)
    }

    /// A database written by v0 (bullets per prompt) opens in v0.2 with every word kept and streaks unchanged.
    @Test func migratesAVersion1DatabaseWithoutLosingAWord() async throws {
        let path = Fixtures.temporaryDatabasePath()
        defer { try? FileManager.default.removeItem(atPath: path) }
        do {
            let db = try SQLiteDatabase(path: path)
            try SQLiteEntryStore.createVersion1(db)
            try db.setUserVersion(1)
            func bullet(_ day: String, _ prompt: String, _ position: Int, _ text: String) throws {
                try db.run("INSERT INTO bullets (id, day_key, prompt, position, text, created_at, updated_at) VALUES (?, ?, ?, ?, ?, 100, 200)",
                           [.text(UUID().uuidString), .text(day), .text(prompt), .integer(Int64(position)), .text(text)])
            }
            // Inserted out of order: positions decide the order, not insertion.
            try bullet("2026-12-10", "learnt", 1, "Marking the closure @MainActor fixed it")
            try bullet("2026-12-10", "learnt", 0, "Actor errors come from the closure")
            try bullet("2026-12-10", "accomplished", 0, "Finished the streak logic")
            try bullet("2026-12-10", "improvement", 0, "Start with the hardest task")
            try bullet("2026-12-11", "accomplished", 0, "Shipped the calendar")
            try bullet("2026-12-11", "accomplished", 1, "Closed two reviews")
            try db.run("INSERT INTO days (day_key, completed_at, updated_at) VALUES ('2026-12-10', 150, 200)")
            try db.run("INSERT INTO days (day_key, completed_at, updated_at) VALUES ('2026-12-11', NULL, 200)")
        }
        let store = try SQLiteEntryStore(path: path)
        let tenth = try await store.entry(for: Fixtures.day("2026-12-10"))
        #expect(tenth.value(.learnt) == "Actor errors come from the closure; Marking the closure @MainActor fixed it")
        #expect(tenth.value(.outcome) == "Finished the streak logic")
        #expect(tenth.value(.action) == "Start with the hardest task")
        #expect(tenth.isComplete, "complete in v0 stays complete")
        #expect(tenth.promiseCheck == nil)
        let eleventh = try await store.entry(for: Fixtures.today)
        #expect(eleventh.value(.outcome) == "Shipped the calendar; Closed two reviews")
        #expect(eleventh.filledSections == [.accomplished])
        #expect(try await store.completeDays() == [Fixtures.day("2026-12-10")])
        #expect(try await store.earliestDay() == Fixtures.day("2026-12-10"))
        // Writing after the migration works, and celebrates nothing twice.
        let resave = try await store.save(tenth, at: now)
        #expect(!resave.firstCompletion)
        let db = try SQLiteDatabase(path: path)
        #expect(try db.userVersion == SQLiteEntryStore.schemaVersion)
        #expect(try Self.tables(db) == ["cleared_fields", "cloud_records", "days", "fields", "pending_days", "sync_values"],
                "the v0 bullets were copied, then removed")
    }

    static func tables(_ db: SQLiteDatabase) throws -> [String] {
        var names: [String] = []
        try db.query("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name") { names.append($0.text(0)) }
        return names
    }

    /// A v0.2 database kept a copy of the day on every save. Upgrading keeps every day that still needs syncing,
    /// and erases the copies, including text that had been edited or deleted since.
    @Test func migratingAVersion2DatabaseErasesOutboxCopies() async throws {
        let path = Fixtures.temporaryDatabasePath()
        defer { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) } }
        do {
            let db = try SQLiteDatabase(path: path)
            try SQLiteEntryStore.createVersion1(db)
            try SQLiteEntryStore.migrateToVersion2(db)
            try db.setUserVersion(2)
            try db.run("INSERT INTO fields (day_key, field, value, created_at, updated_at) VALUES ('2026-12-11', 'outcome', 'Shipped it', 100, 300)")
            try db.run("INSERT INTO days (day_key, completed_at, updated_at) VALUES ('2026-12-11', NULL, 300)")
            for (seq, value) in [(1, "ZEBRA-SWIPED-AWAY"), (2, "Shipped it")] {
                try db.run("INSERT INTO outbox (seq, day_key, payload, created_at) VALUES (?, '2026-12-11', ?, ?)",
                           [.integer(Int64(seq)), .text("{\"fields\":{\"outcome\":\"\(value)\"}}"), .real(Double(100 * seq))])
            }
            try db.run("INSERT INTO bullets (id, day_key, prompt, position, text, created_at, updated_at) VALUES ('b', '2026-12-01', 'learnt', 0, 'ZEBRA-V0-NOTE', 1, 1)")
            try db.checkpoint()
        }
        #expect(try Self.fileBytes(path).contains("ZEBRA"), "the old copies are on disk before upgrading")
        let store = try SQLiteEntryStore(path: path)
        #expect(try await store.entry(for: Fixtures.today).value(.outcome) == "Shipped it")
        let pending = try await store.pendingChanges(limit: 10)
        #expect(pending.map(\.day) == [Fixtures.today])
        #expect(try decode(pending[0]).fields == ["outcome": "Shipped it"])
        #expect(!(try Self.fileBytes(path).contains("ZEBRA")), "a copy survived the upgrade")
    }

    @Test func concurrentSavesAllLand() async throws {
        let store = try SQLiteEntryStore(path: Fixtures.temporaryDatabasePath())
        try await withThrowingTaskGroup(of: Void.self) { group in
            for offset in 0..<40 {
                group.addTask { _ = try await store.save(Fixtures.complete(Fixtures.today.adding(days: -offset)), at: Fixtures.now) }
            }
            try await group.waitForAll()
        }
        #expect(try await store.completeDays().count == 40)
        #expect(try await store.pendingChanges(limit: 100).count == 40)
    }

    @Test func badPathFailsToOpen() {
        #expect(throws: SQLiteError.self) { try SQLiteEntryStore(path: "/nonexistent-folder/til.sqlite") }
    }
}

@Suite("Outbox syncing")
struct OutboxSyncerTests {
    actor RecordingSync: SyncService {
        private(set) var batches: [[PendingChange]] = []
        var failOnBatch: Int?
        init(failOnBatch: Int? = nil) { self.failOnBatch = failOnBatch }
        struct Failure: Error {}
        func push(_ changes: [PendingChange]) async throws {
            if let failOnBatch, batches.count == failOnBatch { throw Failure() }
            batches.append(changes)
        }
    }

    private func storeWithChanges(_ count: Int) async throws -> SQLiteEntryStore {
        let store = try SQLiteEntryStore(path: ":memory:")
        for offset in 0..<count { _ = try await store.save(Fixtures.complete(Fixtures.today.adding(days: -offset)), at: Fixtures.now) }
        return store
    }

    @Test func pushesEverythingInBatchesThenClearsTheOutbox() async throws {
        let store = try await storeWithChanges(5)
        let service = RecordingSync()
        let pushed = try await OutboxSyncer(store: store, service: service, batchSize: 2).run()
        #expect(pushed == 5)
        #expect(await service.batches.map(\.count) == [2, 2, 1])
        #expect(try await store.pendingChanges(limit: 10).isEmpty)
    }

    @Test func failedBatchStaysPending() async throws {
        let store = try await storeWithChanges(5)
        let service = RecordingSync(failOnBatch: 1)
        await #expect(throws: RecordingSync.Failure.self) { try await OutboxSyncer(store: store, service: service, batchSize: 2).run() }
        #expect(try await store.pendingChanges(limit: 10).count == 3)
    }

    @Test func localOnlySyncKeepsEverythingPending() async throws {
        let store = try await storeWithChanges(2)
        await #expect(throws: LocalOnlySync.Disabled.self) { try await OutboxSyncer(store: store, service: LocalOnlySync()).run() }
        #expect(try await store.pendingChanges(limit: 10).count == 2)
    }
}
