import Foundation
import Testing
@testable import TIL

@Suite("SQLite entry store")
struct SQLiteEntryStoreTests {
    let now = Fixtures.now

    @Test func emptyDayReadsAsEmpty() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        let entry = try await store.entry(for: Fixtures.today)
        #expect(entry == DayEntry(day: Fixtures.today))
    }

    @Test func savesAndReadsBackInOrder() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        let entry = Fixtures.entry(Fixtures.today, learnt: ["first", "second", "third"], improvement: ["only"])
        _ = try await store.save(entry, at: now)
        let read = try await store.entry(for: Fixtures.today)
        #expect(read.bullets(for: .learnt).map(\.text) == ["first", "second", "third"])
        #expect(read.bullets(for: .learnt).map(\.id) == entry.bullets(for: .learnt).map(\.id))
        #expect(read.bullets(for: .accomplished).isEmpty)
        #expect(read.bullets(for: .improvement).map(\.text) == ["only"])
    }

    @Test func saveReplacesTheWholeDay() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        _ = try await store.save(Fixtures.entry(Fixtures.today, learnt: ["a", "b"], accomplished: ["c"]), at: now)
        _ = try await store.save(Fixtures.entry(Fixtures.today, learnt: ["b2"]), at: now)
        let read = try await store.entry(for: Fixtures.today)
        #expect(read.bullets(for: .learnt).map(\.text) == ["b2"])
        #expect(read.bullets(for: .accomplished).isEmpty)
    }

    @Test func blankBulletsAreNeverStored() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        let receipt = try await store.save(Fixtures.entry(Fixtures.today, learnt: ["  ", " x "], accomplished: ["\n"]), at: now)
        #expect(receipt.entry.bullets(for: .learnt).map(\.text) == ["x"])
        let read = try await store.entry(for: Fixtures.today)
        #expect(read.filledPrompts == [.learnt])
    }

    @Test func firstCompletionIsReportedOnce() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        let partial = try await store.save(Fixtures.entry(Fixtures.today, learnt: ["a"], accomplished: ["b"]), at: now)
        #expect(!partial.firstCompletion)
        let complete = try await store.save(Fixtures.complete(Fixtures.today), at: now)
        #expect(complete.firstCompletion)
        let again = try await store.save(Fixtures.complete(Fixtures.today), at: now)
        #expect(!again.firstCompletion)
        _ = try await store.save(Fixtures.entry(Fixtures.today, learnt: ["a"]), at: now)
        let recompleted = try await store.save(Fixtures.complete(Fixtures.today), at: now)
        #expect(!recompleted.firstCompletion, "celebrate a day only once, even after it is edited back to complete")
    }

    @Test func completeDaysNeedAllThreePrompts() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        _ = try await store.save(Fixtures.complete(Fixtures.day("2026-12-09")), at: now)
        _ = try await store.save(Fixtures.complete(Fixtures.day("2026-12-10")), at: now)
        _ = try await store.save(Fixtures.entry(Fixtures.today, learnt: ["a"], accomplished: ["b"]), at: now)
        #expect(try await store.completeDays() == [Fixtures.day("2026-12-09"), Fixtures.day("2026-12-10")])
    }

    @Test func readsADateRange() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        for day in ["2026-11-30", "2026-12-01", "2026-12-31", "2027-01-01"].map(Fixtures.day) {
            _ = try await store.save(Fixtures.complete(day), at: now)
        }
        let december = try await store.entries(from: Fixtures.day("2026-12-01"), through: Fixtures.day("2026-12-31"))
        #expect(Set(december.keys) == [Fixtures.day("2026-12-01"), Fixtures.day("2026-12-31")])
    }

    @Test func keepsAwkwardTextIntact() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        let texts = ["It's \"quoted\" — ✓ 🚀 naïve", "'); DROP TABLE bullets; --", "日本語のメモ", "%_\\ backslash"]
        _ = try await store.save(Fixtures.entry(Fixtures.today, learnt: texts), at: now)
        #expect(try await store.entry(for: Fixtures.today).bullets(for: .learnt).map(\.text) == texts)
    }

    @Test func everySaveQueuesAnOutboxSnapshot() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        _ = try await store.save(Fixtures.entry(Fixtures.today, learnt: ["a"]), at: now)
        _ = try await store.save(Fixtures.complete(Fixtures.today), at: now)
        let pending = try await store.pendingChanges(limit: 10)
        #expect(pending.map(\.day) == [Fixtures.today, Fixtures.today])
        #expect(pending[0].sequence < pending[1].sequence)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let snapshot = try decoder.decode(DaySnapshot.self, from: pending[1].payload)
        #expect(snapshot.day == "2026-12-11")
        #expect(snapshot.bullets["improvement"]?.map(\.text) == ["i"])
        #expect(snapshot.completedAt != nil)
        #expect(try decoder.decode(DaySnapshot.self, from: pending[0].payload).completedAt == nil)
        try await store.markSynced(through: pending[0].sequence)
        #expect(try await store.pendingChanges(limit: 10).map(\.sequence) == [pending[1].sequence])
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
