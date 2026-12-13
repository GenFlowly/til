import Foundation

/// Result of saving a day.
struct SaveReceipt: Sendable, Equatable {
    let entry: DayEntry
    /// True only the first time this day reaches all three sections.
    let firstCompletion: Bool
}

/// A day that changed since it was last synced. The payload is the day as it is now, built when the change is read,
/// so earlier versions of the text are never kept around waiting for a sync.
struct PendingChange: Sendable, Equatable {
    let day: DayKey
    /// Goes up with every save of the day; marking a change synced only clears it if nothing was saved since.
    let revision: Int64
    let payload: Data
    let changedAt: Date
}

/// Wire format for one day, built for sync from the day's current state.
struct DaySnapshot: Codable, Equatable, Sendable {
    /// 2 since v0.2 (fields); v0 snapshots carried bullets and no schema number.
    static let currentSchema = 2
    let schema: Int
    let day: String
    let fields: [String: String]
    let promiseCheck: String?
    let updatedAt: Date
    let completedAt: Date?
}

/// Storage for journal entries. v0 uses SQLite on device; a remote-backed store can replace it
/// without touching the UI because everything above talks to this protocol.
protocol EntryStore: Sendable {
    func entry(for day: DayKey) async throws -> DayEntry
    func entries(from start: DayKey, through end: DayKey) async throws -> [DayKey: DayEntry]
    func completeDays() async throws -> Set<DayKey>
    /// The first day with anything written, or nil for an empty journal.
    func earliestDay() async throws -> DayKey?
    func save(_ entry: DayEntry, at date: Date) async throws -> SaveReceipt
    /// Changed days, longest-waiting first.
    func pendingChanges(limit: Int) async throws -> [PendingChange]
    func markSynced(_ changes: [PendingChange]) async throws
    /// "Delete all entries": every day, everything waiting to sync, and the iCloud bookkeeping.
    func deleteAll() async throws
}
