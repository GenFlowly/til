import Foundation
import Observation

struct AppClock: Sendable {
    let now: @Sendable () -> Date
    static let system = AppClock { Date() }
    static func fixed(_ date: Date) -> AppClock { AppClock { date } }
}

enum JournalError: Error, Equatable, LocalizedError {
    case futureDay(DayKey)
    case lockedDay(DayKey)

    var errorDescription: String? {
        switch self {
        case .futureDay: "That day hasn't happened yet."
        case .lockedDay: "Past days are locked."
        }
    }
}

/// App-wide entry point to the journal. Screens read through it and observe `revision`
/// to reload after any save, wherever the save happened.
@MainActor
@Observable
final class Journal {
    let store: any EntryStore
    let memory: any MemoryService
    let clock: AppClock
    let calendar: Calendar
    private(set) var revision = 0

    init(store: any EntryStore, memory: any MemoryService = NoMemory(), clock: AppClock = .system, calendar: Calendar = .autoupdatingCurrent) {
        self.store = store
        self.memory = memory
        self.clock = clock
        self.calendar = calendar
    }

    var today: DayKey { DayKey(date: clock.now(), calendar: calendar) }

    func entry(for day: DayKey) async throws -> DayEntry {
        try await store.entry(for: day)
    }

    func entries(from start: DayKey, through end: DayKey) async throws -> [DayKey: DayEntry] {
        try await store.entries(from: start, through: end)
    }

    func streaks() async throws -> Streaks {
        Streaks(completeDays: try await store.completeDays())
    }

    /// Only today can be written. Past days are locked so a missed day can't be filled in later.
    func isEditable(_ day: DayKey) -> Bool { day == today }

    /// Saves `entry`. `editingSince` is the day the editor was opened: a note started on the entry's own day
    /// can still be saved just after midnight, so writing in progress is never lost at the day boundary.
    @discardableResult
    func save(_ entry: DayEntry, editingSince openedOn: DayKey? = nil) async throws -> SaveReceipt {
        let today = self.today
        guard entry.day <= today else { throw JournalError.futureDay(entry.day) }
        guard entry.day == today || openedOn == entry.day else { throw JournalError.lockedDay(entry.day) }
        let receipt = try await store.save(entry, at: clock.now())
        revision += 1
        await memory.remember(receipt.entry)
        return receipt
    }

    /// Lets screens refresh after the date changes (midnight, time zone change).
    func touch() { revision += 1 }
}
