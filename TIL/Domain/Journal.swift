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
        case .futureDay: String(localized: "That day hasn't happened yet.")
        case .lockedDay: String(localized: "Past days can be corrected, not filled in.")
        }
    }
}

/// The current month at a glance: the three numbers the template is meant to move.
struct MonthStats: Equatable, Sendable {
    /// Days with all three sections, and days of the month so far (today included).
    var daysComplete = 0
    var daysSoFar = 0
    /// Promise checks answered "Yes", out of all answered.
    var promisesKept = 0
    var promisesChecked = 0
    /// The most frequent cause in Fell short, and on how many days it was chosen.
    var topCause: Cause?
    var topCauseDays = 0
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
    /// Told about every change made here, so iCloud can pick it up.
    let listener: any JournalListener
    private(set) var revision = 0

    init(store: any EntryStore, memory: any MemoryService = NoMemory(), clock: AppClock = .system,
         calendar: Calendar = .autoupdatingCurrent, listener: any JournalListener = NoListener()) {
        self.store = store
        self.memory = memory
        self.clock = clock
        self.calendar = calendar
        self.listener = listener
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

    func earliestDay() async throws -> DayKey? {
        try await store.earliestDay()
    }

    /// Only today can gain new answers. Past days can be corrected (edited or trimmed), never filled in,
    /// so a missed day stays missed.
    func canAdd(to day: DayKey) -> Bool { day == today }

    /// Saves `entry`.
    /// - `editingSince`: the day the editor was opened. A note started on the entry's own day can still be saved just
    ///   after midnight, so writing in progress is never lost at the day boundary.
    /// - `restoring`: puts back a previous version of the day (Undo), which may re-add what was just deleted.
    @discardableResult
    func save(_ entry: DayEntry, editingSince openedOn: DayKey? = nil, restoring: Bool = false) async throws -> SaveReceipt {
        let today = self.today
        guard entry.day <= today else { throw JournalError.futureDay(entry.day) }
        if entry.day != today, openedOn != entry.day, !restoring {
            let stored = try await store.entry(for: entry.day)
            guard !stored.isEmpty, entry.normalized.filledFields.isSubset(of: stored.filledFields) else {
                throw JournalError.lockedDay(entry.day)
            }
        }
        let receipt = try await store.save(entry, at: clock.now())
        revision += 1
        await listener.dayChanged(entry.day)
        await memory.remember(receipt.entry)
        return receipt
    }

    /// "Delete all entries": every day on this device, and through the listener every copy in iCloud.
    func deleteEverything() async throws {
        try await store.deleteAll()
        revision += 1
        await listener.everythingDeleted()
    }

    /// The promise made yesterday, when there is one.
    func yesterdaysPromise(before day: DayKey? = nil) async throws -> TomorrowPromise? {
        try await store.entry(for: (day ?? today).adding(days: -1)).promise
    }

    /// Stats for the month containing `day`, counted up to today.
    func monthStats(for day: DayKey) async throws -> MonthStats {
        let start = day.firstOfMonth
        let today = self.today
        let monthEnd = start.adding(days: start.daysInMonth - 1)
        let end = min(monthEnd, today)
        guard start <= end else { return MonthStats() }
        let entries = try await store.entries(from: start, through: end)
        var stats = MonthStats()
        stats.daysSoFar = start.days(to: end) + 1
        stats.daysComplete = entries.values.filter(\.isComplete).count
        let checks = entries.values.compactMap(\.promiseCheck)
        stats.promisesChecked = checks.count
        stats.promisesKept = checks.filter { $0 == .yes }.count
        var counts: [Cause: Int] = [:]
        for cause in entries.values.compactMap(\.cause) { counts[cause, default: 0] += 1 }
        // Ties go to the cause listed first, so the strip doesn't flicker between equals.
        if let best = Cause.allCases.filter({ counts[$0] != nil }).max(by: { (counts[$0] ?? 0) < (counts[$1] ?? 0) }) {
            stats.topCause = best
            stats.topCauseDays = counts[best] ?? 0
        }
        return stats
    }

    /// Every day with something written, newest first, for export.
    func allEntries() async throws -> [DayEntry] {
        guard let first = try await store.earliestDay() else { return [] }
        let entries = try await store.entries(from: first, through: today)
        return entries.values.filter { !$0.isEmpty }.sorted { $0.day > $1.day }
    }

    /// Lets screens refresh after the date changes (midnight, time zone change).
    func touch() { revision += 1 }
}
