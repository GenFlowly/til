import Foundation

/// Result of saving a day.
struct SaveReceipt: Sendable, Equatable {
    let entry: DayEntry
    /// True only the first time this day reaches all three prompts. Drives the Day complete screen.
    let firstCompletion: Bool
}

/// A change waiting to be pushed to the server (DynamoDB in a later version).
struct PendingChange: Sendable, Equatable {
    let sequence: Int64
    let day: DayKey
    let payload: Data
    let createdAt: Date
}

/// Wire format for one day, used by the outbox today and the server later.
struct DaySnapshot: Codable, Equatable, Sendable {
    let day: String
    let bullets: [String: [Bullet]]
    let updatedAt: Date
    let completedAt: Date?
}

/// Storage for journal entries. v0 uses SQLite on device; a remote-backed store can replace it
/// without touching the UI because everything above talks to this protocol.
protocol EntryStore: Sendable {
    func entry(for day: DayKey) async throws -> DayEntry
    func entries(from start: DayKey, through end: DayKey) async throws -> [DayKey: DayEntry]
    func completeDays() async throws -> Set<DayKey>
    func save(_ entry: DayEntry, at date: Date) async throws -> SaveReceipt
    func pendingChanges(limit: Int) async throws -> [PendingChange]
    func markSynced(through sequence: Int64) async throws
}
