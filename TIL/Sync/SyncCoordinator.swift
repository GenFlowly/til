import CloudKit
import Foundation
import os

/// What sync tells the app as it happens.
enum SyncSignal: Sendable, Equatable {
    case account(available: Bool)
    case sending
    case saved(Date)
    /// Days written on this device from their iCloud copy, counting only days with something in them.
    case applied(days: Int)
    case fetchFinished(failed: Bool)
    case quotaExceeded
    /// Another device deleted everything (or the person did in iCloud settings), so this device did too.
    case deletedElsewhere
}

/// Moves days between the store and iCloud through `CKSyncEngine`. A save on this device queues its day; the engine
/// asks for the day's record when it is ready to send; whatever comes down is merged answer by answer.
actor SyncCoordinator {
    private let store: any SyncStore
    private let clock: AppClock
    private let report: @Sendable (SyncSignal) async -> Void
    private let log = Logger(subsystem: "com.genflowly.til", category: "sync")
    private var engine: CKSyncEngine?
    private var queue: (any SyncQueue)?
    /// The pending change each day was read under, so a save clears the day only if it hasn't changed since.
    private var sending: [DayKey: PendingChange] = [:]
    private var fetchFailed = false

    init(store: any SyncStore, clock: AppClock = .system, report: @escaping @Sendable (SyncSignal) async -> Void) {
        self.store = store
        self.clock = clock
        self.report = report
    }

    /// Starts the engine with the state it saved last time, and queues every day changed since the last sync,
    /// including days written before sync existed.
    func start(database: CKDatabase) async {
        let saved = (try? await store.syncValue(SyncKey.engineState))
            .flatMap { try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0) }
        let engine = CKSyncEngine(CKSyncEngine.Configuration(database: database, stateSerialization: saved, delegate: self))
        self.engine = engine
        await attach(engine.state, fresh: saved == nil)
    }

    /// `start` without an engine, for tests.
    func attach(_ queue: any SyncQueue, fresh: Bool) async {
        self.queue = queue
        if fresh { queue.add(pendingDatabaseChanges: [.saveZone(DayRecord.zone)]) }
        zoneDeletion = (try? await store.syncValue(SyncKey.zoneDeletion)).map { String(decoding: $0, as: UTF8.self) } ?? ""

        guard let pending = try? await store.pendingChanges(limit: .max) else { return }
        queue.add(pendingRecordZoneChanges: pending.map { .saveRecord(DayRecord.recordID(for: $0.day)) })
    }

    func fetchNow() async throws {
        try await engine?.fetchChanges()
    }

    var isIdle: Bool { queue?.pendingRecordZoneChanges.isEmpty ?? true }

    // MARK: Local changes

    func dayChanged(_ day: DayKey) {
        queue?.add(pendingRecordZoneChanges: [.saveRecord(DayRecord.recordID(for: day))])
    }

    /// "Delete all entries", after the store was wiped: the zone goes, and every other device's copy with it.
    func everythingDeleted() async {
        sending = [:]
        await setZoneDeletion(Self.deletionQueued)
        guard let queue else { return }
        queue.remove(pendingRecordZoneChanges: queue.pendingRecordZoneChanges)
        queue.add(pendingDatabaseChanges: [.deleteZone(DayRecord.zoneID)])
    }

    // MARK: Sending

    /// The record for a day as it stands now, or nil when it can't be read (the engine then drops it).
    func record(for id: CKRecord.ID) async -> CKRecord? {
        guard let day = DayRecord.day(of: id) else { return nil }
        do {
            let state = try await store.syncState(for: day)
            if let change = try await store.pendingChanges(limit: .max).first(where: { $0.day == day }) { sending[day] = change }
            return try DayRecord.record(for: state, systemFields: try await store.systemFields(for: day))
        } catch {
            log.error("Couldn't build the record for \(day.description, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func didSave(_ records: [CKRecord]) async {
        var synced: [PendingChange] = []
        for record in records {
            guard let day = DayRecord.day(of: record.recordID) else { continue }
            try? await store.setSystemFields(DayRecord.systemFields(of: record), for: day)
            if let change = sending.removeValue(forKey: day) { synced.append(change) }
        }
        do { try await store.markSynced(synced) } catch { log.error("Couldn't clear synced days: \(error.localizedDescription, privacy: .public)") }
        if !records.isEmpty { await report(.saved(clock.now())) }
    }

    func didFail(_ failures: [(record: CKRecord, error: CKError)]) async {
        for (record, error) in failures {
            guard let day = DayRecord.day(of: record.recordID) else { continue }
            sending[day] = nil
            switch error.code {
            case .serverRecordChanged:
                // Another device saved this day first: fold its version in and send the result.
                if let server = error.serverRecord { _ = try? await merge(server, into: day) }
                resend(day)
            case .zoneNotFound, .userDeletedZone:
                try? await store.clearSystemFields()
                queue?.add(pendingDatabaseChanges: [.saveZone(DayRecord.zone)])
                resend(day)
            case .unknownItem:
                try? await store.setSystemFields(nil, for: day)
                resend(day)
            case .quotaExceeded:
                await report(.quotaExceeded)
                resend(day)
            case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .requestRateLimited,
                 .notAuthenticated, .accountTemporarilyUnavailable:
                // The engine retries these by itself.
                break
            default:
                log.error("Couldn't save \(day.description, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func resend(_ day: DayKey) {
        queue?.add(pendingRecordZoneChanges: [.saveRecord(DayRecord.recordID(for: day))])
    }

    // MARK: Receiving

    /// Merges every changed day from iCloud into the store. A day that has newer answers here than in iCloud goes
    /// back up, so both copies end up the same.
    func didFetch(_ records: [CKRecord], deleted: [CKRecord.ID]) async {
        var applied = 0
        for record in records {
            guard let day = DayRecord.day(of: record.recordID) else { continue }
            do {
                let (remote, localWasNewer) = try await merge(record, into: day)
                if localWasNewer { resend(day) }
                if !remote.isEmpty { applied += 1 }
            } catch {
                log.error("Couldn't apply \(day.description, privacy: .public) from iCloud: \(error.localizedDescription, privacy: .public)")
            }
        }
        // Days are cleared rather than deleted, so a deleted record only comes from tools outside the app.
        for id in deleted {
            guard let day = DayRecord.day(of: id) else { continue }
            try? await store.apply(DayState(day: day.description))
            try? await store.setSystemFields(nil, for: day)
        }
        if applied > 0 || !deleted.isEmpty { await report(.applied(days: applied)) }
    }

    /// Returns the iCloud copy, and whether this device had anything newer than it.
    private func merge(_ record: CKRecord, into day: DayKey) async throws -> (DayState, Bool) {
        let remote = try DayRecord.state(from: record)
        let local = try await store.syncState(for: day)
        let merged = local.merged(with: remote)
        if merged != local { try await store.apply(merged) }
        try await store.setSystemFields(DayRecord.systemFields(of: record), for: day)
        return (remote, merged != remote)
    }

    /// The zone this device deleted shows up in later fetches as a deletion; following it would wipe whatever
    /// was written since. "queued" until the server confirms, then "sent" until the next fetch has seen it.
    private var zoneDeletion = ""
    private static let deletionQueued = "queued", deletionSent = "sent"

    private func setZoneDeletion(_ value: String) async {
        zoneDeletion = value
        try? await store.setSyncValue(value.isEmpty ? nil : Data(value.utf8), for: SyncKey.zoneDeletion)
    }

    func zoneDeleted(encryptionReset: Bool) async {
        if !zoneDeletion.isEmpty { return }
        do {
            try await store.clearSystemFields()
            queue?.add(pendingDatabaseChanges: [.saveZone(DayRecord.zone)])
            if encryptionReset {
                // iCloud lost the keys to the encrypted copies, not the entries: send everything again.
                try await sendEverything()
            } else {
                try await store.deleteAll()
                sending = [:]
                if let queue { queue.remove(pendingRecordZoneChanges: queue.pendingRecordZoneChanges) }
                await report(.deletedElsewhere)
            }
        } catch {
            log.error("Couldn't follow the zone deletion: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: Account

    /// Signing in sends every day up (merging with what the account already has). Signing out keeps every entry
    /// on this iPhone and only forgets the account's bookkeeping.
    func accountChanged(signedIn: Bool, previousAccountForgotten: Bool) async {
        if previousAccountForgotten {
            try? await store.clearSystemFields()
            sending = [:]
        }
        if signedIn { try? await sendEverything() }
        await report(.account(available: signedIn))
    }

    private func sendEverything() async throws {
        let days = try await store.syncedDays()
        try await store.markPending(days, at: clock.now())
        queue?.add(pendingDatabaseChanges: [.saveZone(DayRecord.zone)])
        queue?.add(pendingRecordZoneChanges: days.map { .saveRecord(DayRecord.recordID(for: $0)) })
    }
}

extension SyncCoordinator: CKSyncEngineDelegate {
    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        switch event {
        case .stateUpdate(let update):
            try? await store.setSyncValue(try? JSONEncoder().encode(update.stateSerialization), for: SyncKey.engineState)
        case .accountChange(let change):
            switch change.changeType {
            case .signIn: await accountChanged(signedIn: true, previousAccountForgotten: false)
            case .signOut: await accountChanged(signedIn: false, previousAccountForgotten: true)
            case .switchAccounts: await accountChanged(signedIn: true, previousAccountForgotten: true)
            @unknown default: break
            }
        case .fetchedDatabaseChanges(let changes):
            for deletion in changes.deletions where deletion.zoneID == DayRecord.zoneID {
                await zoneDeleted(encryptionReset: deletion.reason == .encryptedDataReset)
            }
        case .fetchedRecordZoneChanges(let changes):
            await didFetch(changes.modifications.map(\.record), deleted: changes.deletions.map(\.recordID))
        case .sentDatabaseChanges(let sent):
            if sent.deletedZoneIDs.contains(DayRecord.zoneID) {
                queue?.add(pendingDatabaseChanges: [.saveZone(DayRecord.zone)])
                if zoneDeletion == Self.deletionQueued { await setZoneDeletion(Self.deletionSent) }
            }
            for failure in sent.failedZoneSaves {
                log.error("Couldn't create the zone: \(failure.error.localizedDescription, privacy: .public)")
            }
        case .sentRecordZoneChanges(let sent):
            await didSave(sent.savedRecords)
            await didFail(sent.failedRecordSaves.map { ($0.record, $0.error) })
        case .willSendChanges:
            await report(.sending)
        case .willFetchChanges:
            fetchFailed = false
        case .didFetchRecordZoneChanges(let done):
            if done.error != nil { fetchFailed = true }
        case .didFetchChanges:
            if zoneDeletion == Self.deletionSent { await setZoneDeletion("") }
            await report(.fetchFinished(failed: fetchFailed))
        default:
            break
        }
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pending) { [weak self] id in
            await self?.record(for: id)
        }
    }
}
