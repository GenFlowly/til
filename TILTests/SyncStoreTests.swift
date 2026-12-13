import Foundation
import Testing
@testable import TIL

@Suite("Store: what sync reads and writes")
struct SyncStoreTests {
    let t1 = Fixtures.now
    let t2 = Fixtures.now.addingTimeInterval(60)
    let t3 = Fixtures.now.addingTimeInterval(120)
    var s1: Double { t1.timeIntervalSince1970 }
    var s2: Double { t2.timeIntervalSince1970 }
    var s3: Double { t3.timeIntervalSince1970 }

    @Test func eachAnswerKeepsTheTimeItLastChanged() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "Shipped", .helped: "Pairing"]), at: t1)
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "Shipped", .helped: "Pairing with Mia"]), at: t2)
        let state = try await store.syncState(for: Fixtures.today)
        #expect(state.values == ["outcome": "Shipped", "helped": "Pairing with Mia"])
        #expect(state.stamps == ["outcome": s1, "helped": s2], "an unchanged answer keeps its time")
    }

    @Test func aClearedAnswerRemembersWhenButNotWhat() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "Shipped", .helped: "Pairing"]), at: t1)
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "Shipped"]), at: t2)
        var state = try await store.syncState(for: Fixtures.today)
        #expect(state.values == ["outcome": "Shipped"])
        #expect(state.stamps["helped"] == s2)
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "Shipped", .helped: "Writing tests first"]), at: t3)
        state = try await store.syncState(for: Fixtures.today)
        #expect(state.values["helped"] == "Writing tests first")
        #expect(state.stamps["helped"] == s3)
    }

    @Test func thePromiseCheckHasItsOwnTime() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "a"], check: .yes), at: t1)
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "b"], check: .yes), at: t2)
        var state = try await store.syncState(for: Fixtures.today)
        #expect(state.values[DayState.promiseCheckKey] == "yes")
        #expect(state.stamps[DayState.promiseCheckKey] == s1)
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "b"]), at: t3)
        state = try await store.syncState(for: Fixtures.today)
        #expect(state.values[DayState.promiseCheckKey] == nil)
        #expect(state.stamps[DayState.promiseCheckKey] == s3)
    }

    @Test func applyWritesTheMergedDayExactlyAndQueuesNothing() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        let merged = DayState(day: Fixtures.today.description,
                              values: ["outcome": "o", "cause": "planning", "action": "a", DayState.promiseCheckKey: "partly"],
                              stamps: ["outcome": s1, "cause": s2, "action": s3, "helped": s2, DayState.promiseCheckKey: s1],
                              completedAt: s2)
        try await store.apply(merged)
        #expect(try await store.syncState(for: Fixtures.today) == merged)
        let entry = try await store.entry(for: Fixtures.today)
        #expect(entry.isComplete)
        #expect(entry.promiseCheck == .partly)
        #expect(try await store.pendingChanges(limit: 10).isEmpty)
        let resave = try await store.save(entry, at: t3)
        #expect(!resave.firstCompletion, "the other device already completed this day")
    }

    @Test func aCompleteDayFromElsewhereGetsACompletionTime() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        try await store.apply(DayState(day: Fixtures.today.description, values: ["outcome": "o", "cause": "energy", "action": "a"],
                                       stamps: ["outcome": s1, "cause": s1, "action": s2]))
        #expect(try await store.syncState(for: Fixtures.today).completedAt == s2)
    }

    @Test func applyingAnEmptyDayRemovesIt() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        _ = try await store.save(Fixtures.complete(Fixtures.today), at: t1)
        try await store.apply(DayState(day: Fixtures.today.description))
        #expect(try await store.entry(for: Fixtures.today).isEmpty)
        #expect(try await store.earliestDay() == nil)
        #expect(try await store.syncedDays().isEmpty)
    }

    @Test func deleteAllLeavesNoEntryAndNoTraceInTheFile() async throws {
        let path = Fixtures.temporaryDatabasePath()
        defer { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) } }
        let store = try SQLiteEntryStore(path: path)
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "A sentence only this test writes"]), at: t1)
        _ = try await store.save(Fixtures.complete(Fixtures.day("2026-12-09")), at: t1)
        try await store.setSystemFields(Data([1]), for: Fixtures.today)
        try await store.setSyncValue(Data("state".utf8), for: SyncKey.engineState)
        try await store.deleteAll()
        #expect(try await store.earliestDay() == nil)
        #expect(try await store.syncedDays().isEmpty)
        #expect(try await store.pendingChanges(limit: 10).isEmpty)
        #expect(try await store.systemFields(for: Fixtures.today) == nil)
        #expect(try await store.syncValue(SyncKey.engineState) == Data("state".utf8), "the engine keeps its own state")
        for suffix in ["", "-wal"] {
            let bytes = (try? Data(contentsOf: URL(fileURLWithPath: path + suffix))) ?? Data()
            #expect(bytes.range(of: Data("A sentence only this test writes".utf8)) == nil, "\(suffix.isEmpty ? "database" : suffix)")
        }
    }

    @Test func bookkeepingRoundTripsAndClears() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        try await store.setSystemFields(Data([1, 2]), for: Fixtures.today)
        try await store.setSystemFields(Data([3]), for: Fixtures.day("2026-12-09"))
        #expect(try await store.systemFields(for: Fixtures.today) == Data([1, 2]))
        try await store.setSystemFields(nil, for: Fixtures.today)
        #expect(try await store.systemFields(for: Fixtures.today) == nil)
        try await store.clearSystemFields()
        #expect(try await store.systemFields(for: Fixtures.day("2026-12-09")) == nil)
        try await store.setSyncValue(Data([9]), for: "k")
        #expect(try await store.syncValue("k") == Data([9]))
        try await store.setSyncValue(nil, for: "k")
        #expect(try await store.syncValue("k") == nil)
    }

    @Test func daysCanBeQueuedAgainIncludingOnesWithOnlyClearedAnswers() async throws {
        let store = try SQLiteEntryStore(path: ":memory:")
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "a"]), at: t1)
        _ = try await store.save(Fixtures.entry(Fixtures.today, [:]), at: t2)
        _ = try await store.save(Fixtures.complete(Fixtures.day("2026-12-09")), at: t1)
        try await store.markSynced(store.pendingChanges(limit: 10))
        let days = try await store.syncedDays()
        #expect(Set(days) == [Fixtures.today, Fixtures.day("2026-12-09")], "a day emptied here must still empty elsewhere")
        try await store.markPending(days, at: t3)
        #expect(Set(try await store.pendingChanges(limit: 10).map(\.day)) == Set(days))
    }

    /// A v0.2.1 database opens with every answer stamped by its last save and every promise check by its day's.
    @Test func migratesAVersion3DatabaseWithStamps() async throws {
        let path = Fixtures.temporaryDatabasePath()
        defer { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) } }
        do {
            let db = try SQLiteDatabase(path: path)
            try SQLiteEntryStore.createVersion1(db)
            try SQLiteEntryStore.migrateToVersion2(db)
            try SQLiteEntryStore.migrateToVersion3(db)
            try db.setUserVersion(3)
            try db.run("INSERT INTO fields (day_key, field, value, created_at, updated_at) VALUES ('2026-12-10', 'outcome', 'Shipped', 100, 200)")
            try db.run("INSERT INTO days (day_key, completed_at, updated_at, promise_check) VALUES ('2026-12-10', NULL, 250, 'yes')")
        }
        let store = try SQLiteEntryStore(path: path)
        let state = try await store.syncState(for: Fixtures.day("2026-12-10"))
        #expect(state.values == ["outcome": "Shipped", DayState.promiseCheckKey: "yes"])
        #expect(state.stamps == ["outcome": 200, DayState.promiseCheckKey: 250])
        #expect(try SQLiteDatabase(path: path).userVersion == SQLiteEntryStore.schemaVersion)
    }
}
