import CloudKit
import Foundation

/// What iCloud sync needs from local storage, beyond what the screens use.
protocol SyncStore: Sendable {
    func pendingChanges(limit: Int) async throws -> [PendingChange]
    func markSynced(_ changes: [PendingChange]) async throws
    /// Queues days to go up again without changing them (after signing in, or when iCloud lost them).
    func markPending(_ days: [DayKey], at date: Date) async throws
    /// Every day with anything stored about it, cleared answers included.
    func syncedDays() async throws -> [DayKey]
    func syncState(for day: DayKey) async throws -> DayState
    /// Writes a day merged with its iCloud copy, exactly as given, stamps included. Doesn't queue it to go up:
    /// the caller knows whether iCloud already has it.
    func apply(_ state: DayState) async throws
    /// Removes every entry, everything waiting to sync and all iCloud bookkeeping.
    func deleteAll() async throws

    func systemFields(for day: DayKey) async throws -> Data?
    func setSystemFields(_ data: Data?, for day: DayKey) async throws
    /// Forgets every day's iCloud bookkeeping, for a new account or a recreated zone.
    func clearSystemFields() async throws
    func syncValue(_ key: String) async throws -> Data?
    func setSyncValue(_ data: Data?, for key: String) async throws
}

/// Keys for `SyncStore.syncValue`.
enum SyncKey {
    /// The sync engine's own state, handed back to it on every launch.
    static let engineState = "engine-state"
    /// Set once the first download from iCloud has finished on this device.
    static let firstFetchDone = "first-fetch-done"
    /// Where "Delete all entries" on this device is in reaching iCloud; see `SyncCoordinator`.
    static let zoneDeletion = "zone-deletion"
}

/// The sync engine's list of changes waiting to go up: `CKSyncEngine.State` in the app, a plain list in tests.
protocol SyncQueue: AnyObject, Sendable {
    var pendingRecordZoneChanges: [CKSyncEngine.PendingRecordZoneChange] { get }
    func add(pendingRecordZoneChanges: [CKSyncEngine.PendingRecordZoneChange])
    func remove(pendingRecordZoneChanges: [CKSyncEngine.PendingRecordZoneChange])
    func add(pendingDatabaseChanges: [CKSyncEngine.PendingDatabaseChange])
}

extension CKSyncEngine.State: SyncQueue {}
