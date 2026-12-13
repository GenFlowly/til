import CloudKit
import Foundation
import Testing
@testable import TIL

/// Stands in for the engine's pending list.
final class FakeQueue: SyncQueue, @unchecked Sendable {
    private(set) var records: [CKSyncEngine.PendingRecordZoneChange] = []
    private(set) var database: [CKSyncEngine.PendingDatabaseChange] = []

    var pendingRecordZoneChanges: [CKSyncEngine.PendingRecordZoneChange] { records }

    func add(pendingRecordZoneChanges changes: [CKSyncEngine.PendingRecordZoneChange]) {
        for change in changes where !records.contains(change) { records.append(change) }
    }

    func remove(pendingRecordZoneChanges changes: [CKSyncEngine.PendingRecordZoneChange]) {
        records.removeAll { changes.contains($0) }
    }

    func add(pendingDatabaseChanges changes: [CKSyncEngine.PendingDatabaseChange]) {
        database += changes
    }

    func queued(_ day: DayKey) -> Bool { records.contains(.saveRecord(DayRecord.recordID(for: day))) }
}

actor SignalLog {
    private(set) var signals: [SyncSignal] = []
    func append(_ signal: SyncSignal) { signals.append(signal) }
}

@Suite("iCloud sync")
struct SyncCoordinatorTests {
    let store: SQLiteEntryStore
    let queue = FakeQueue()
    let log = SignalLog()
    let coordinator: SyncCoordinator
    let base = Fixtures.now.timeIntervalSince1970

    init() throws {
        store = try SQLiteEntryStore(path: ":memory:")
        let log = self.log
        coordinator = SyncCoordinator(store: store, clock: .fixed(Fixtures.now)) { await log.append($0) }
    }

    private func remote(_ day: DayKey, _ values: [String: String], _ stamps: [String: Double]) throws -> CKRecord {
        try DayRecord.record(for: DayState(day: day.description, values: values, stamps: stamps), systemFields: nil)
    }

    @Test func startQueuesTheZoneAndEveryDayWaitingToGoUp() async throws {
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "a"]), at: Fixtures.now)
        _ = try await store.save(Fixtures.complete(Fixtures.day("2026-12-09")), at: Fixtures.now)
        await coordinator.attach(queue, fresh: true)
        #expect(queue.database == [.saveZone(DayRecord.zone)])
        #expect(queue.queued(Fixtures.today))
        #expect(queue.queued(Fixtures.day("2026-12-09")))
    }

    @Test func aSentDayStopsWaitingAndKeepsTheServersBookkeeping() async throws {
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "Shipped the fix"]), at: Fixtures.now)
        await coordinator.attach(queue, fresh: false)
        let record = try #require(await coordinator.record(for: DayRecord.recordID(for: Fixtures.today)))
        #expect(try DayRecord.state(from: record).values == ["outcome": "Shipped the fix"])
        await coordinator.didSave([record])
        #expect(try await store.pendingChanges(limit: 10).isEmpty)
        #expect(try await store.systemFields(for: Fixtures.today) != nil)
        #expect(await log.signals == [.saved(Fixtures.now)])
    }

    @Test func aDayEditedWhileItWasBeingSentStaysWaiting() async throws {
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "first"]), at: Fixtures.now)
        await coordinator.attach(queue, fresh: false)
        let record = try #require(await coordinator.record(for: DayRecord.recordID(for: Fixtures.today)))
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "second"]), at: Fixtures.now)
        await coordinator.didSave([record])
        #expect(try await store.pendingChanges(limit: 10).map(\.day) == [Fixtures.today])
    }

    @Test func aDayFromICloudMergesAnswerByAnswer() async throws {
        // Written here at `base`; the other phone rewrote "what helped" later but had an older outcome.
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "Outcome from here", .helped: "Old help"]), at: Fixtures.now)
        let theirs = try remote(Fixtures.today, ["outcome": "Older outcome", "helped": "Pairing with Mia"],
                                ["outcome": base - 60, "helped": base + 60])
        await coordinator.attach(queue, fresh: false)
        _ = try await store.markSynced(store.pendingChanges(limit: 10))
        queue.remove(pendingRecordZoneChanges: queue.records)

        await coordinator.didFetch([theirs], deleted: [])
        let entry = try await store.entry(for: Fixtures.today)
        #expect(entry.value(.outcome) == "Outcome from here")
        #expect(entry.value(.helped) == "Pairing with Mia")
        #expect(queue.queued(Fixtures.today), "this phone's newer outcome goes back up")
        #expect(await log.signals == [.applied(days: 1)])
    }

    @Test func aNewPhoneTakesEveryDayAsItIs() async throws {
        await coordinator.attach(queue, fresh: true)
        let days = ["2026-12-09", "2026-12-10"].map(Fixtures.day)
        let records = try days.map { try remote($0, ["outcome": "o", "cause": "planning", "action": "a"], ["outcome": 1, "cause": 1, "action": 1]) }
        await coordinator.didFetch(records, deleted: [])
        #expect(try await store.completeDays() == Set(days))
        #expect(!queue.queued(days[0]), "nothing here was newer, so nothing goes back")
        #expect(try await store.pendingChanges(limit: 10).isEmpty, "applying a download queues nothing")
        #expect(await log.signals == [.applied(days: 2)])
    }

    @Test func aConflictOnSaveFoldsTheOtherVersionInAndSendsAgain() async throws {
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "Mine"]), at: Fixtures.now)
        await coordinator.attach(queue, fresh: false)
        let mine = try #require(await coordinator.record(for: DayRecord.recordID(for: Fixtures.today)))
        let server = try remote(Fixtures.today, ["intended": "Theirs"], ["intended": base + 5])
        let conflict = CKError(.serverRecordChanged, userInfo: [CKRecordChangedErrorServerRecordKey: server])
        queue.remove(pendingRecordZoneChanges: queue.records)

        await coordinator.didFail([(mine, conflict)])
        let entry = try await store.entry(for: Fixtures.today)
        #expect(entry.value(.outcome) == "Mine")
        #expect(entry.value(.intended) == "Theirs")
        #expect(queue.queued(Fixtures.today))
    }

    @Test func deletingEverythingElsewhereEmptiesThisPhone() async throws {
        _ = try await store.save(Fixtures.complete(Fixtures.today), at: Fixtures.now)
        await coordinator.attach(queue, fresh: false)
        await coordinator.zoneDeleted(encryptionReset: false)
        #expect(try await store.earliestDay() == nil)
        #expect(queue.records.isEmpty)
        #expect(queue.database == [.saveZone(DayRecord.zone)], "the zone comes back for whatever is written next")
        #expect(await log.signals == [.deletedElsewhere])
    }

    @Test func deletingEverythingHereIsNotFollowedASecondTime() async throws {
        await coordinator.attach(queue, fresh: false)
        try await store.deleteAll()
        await coordinator.everythingDeleted()
        #expect(queue.database == [.deleteZone(DayRecord.zoneID)])
        // Written straight after; then this phone's own zone deletion shows up in a fetch.
        _ = try await store.save(Fixtures.entry(Fixtures.today, [.outcome: "New start"]), at: Fixtures.now)
        await coordinator.zoneDeleted(encryptionReset: false)
        #expect(try await store.entry(for: Fixtures.today).value(.outcome) == "New start")
    }

    @Test func anEncryptionResetSendsEverythingAgain() async throws {
        _ = try await store.save(Fixtures.complete(Fixtures.today), at: Fixtures.now)
        _ = try await store.save(Fixtures.complete(Fixtures.day("2026-12-10")), at: Fixtures.now)
        try await store.markSynced(store.pendingChanges(limit: 10))
        await coordinator.attach(queue, fresh: false)
        await coordinator.zoneDeleted(encryptionReset: true)
        #expect(try await store.completeDays().count == 2, "nothing is deleted")
        #expect(Set(try await store.pendingChanges(limit: 10).map(\.day)) == [Fixtures.today, Fixtures.day("2026-12-10")])
        #expect(queue.queued(Fixtures.today))
    }

    @Test func signingOutKeepsEveryEntryAndSigningInSendsThemAll() async throws {
        _ = try await store.save(Fixtures.complete(Fixtures.today), at: Fixtures.now)
        try await store.setSystemFields(Data([1, 2, 3]), for: Fixtures.today)
        try await store.markSynced(store.pendingChanges(limit: 10))
        await coordinator.attach(queue, fresh: false)

        await coordinator.accountChanged(signedIn: false, previousAccountForgotten: true)
        #expect(try await store.entry(for: Fixtures.today).isComplete)
        #expect(try await store.systemFields(for: Fixtures.today) == nil)

        await coordinator.accountChanged(signedIn: true, previousAccountForgotten: false)
        #expect(try await store.pendingChanges(limit: 10).map(\.day) == [Fixtures.today])
        #expect(queue.queued(Fixtures.today))
        #expect(await log.signals == [.account(available: false), .account(available: true)])
    }
}
