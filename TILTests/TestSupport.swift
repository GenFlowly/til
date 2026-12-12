import Foundation
@testable import TIL

/// A clock tests can move.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date
    init(_ date: Date) { current = date }
    var date: Date {
        get { lock.withLock { current } }
        set { lock.withLock { current = newValue } }
    }
    var clock: AppClock { AppClock { self.date } }
}

enum Fixtures {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 1
        return calendar
    }()

    /// Friday 11 December 2026, 8:30 pm in Los Angeles.
    static let now = ISO8601DateFormatter().date(from: "2026-12-11T20:30:00-08:00")!
    static let today = DayKey(year: 2026, month: 12, day: 11)

    static func day(_ string: String) -> DayKey { DayKey(string: string)! }

    static func entry(_ day: DayKey, learnt: [String] = [], accomplished: [String] = [], improvement: [String] = []) -> DayEntry {
        DayEntry(day: day, bullets: [
            .learnt: learnt.map { Bullet(text: $0) },
            .accomplished: accomplished.map { Bullet(text: $0) },
            .improvement: improvement.map { Bullet(text: $0) },
        ])
    }

    static func complete(_ day: DayKey) -> DayEntry {
        entry(day, learnt: ["l"], accomplished: ["a"], improvement: ["i"])
    }

    static func temporaryDatabasePath() -> String {
        FileManager.default.temporaryDirectory.appendingPathComponent("til-test-\(UUID().uuidString).sqlite").path
    }

    @MainActor
    static func journal(store: (any EntryStore)? = nil, clock: TestClock = TestClock(now), memory: any MemoryService = NoMemory()) throws -> Journal {
        Journal(store: try store ?? SQLiteEntryStore(path: ":memory:"), memory: memory, clock: clock.clock, calendar: calendar)
    }
}

actor RecordingMemory: MemoryService {
    private(set) var remembered: [DayEntry] = []
    func remember(_ entry: DayEntry) async { remembered.append(entry) }
}

/// A store whose writes fail, for error paths.
struct BrokenStore: EntryStore {
    struct Failure: Error {}
    func entry(for day: DayKey) async throws -> DayEntry { throw Failure() }
    func entries(from start: DayKey, through end: DayKey) async throws -> [DayKey: DayEntry] { throw Failure() }
    func completeDays() async throws -> Set<DayKey> { throw Failure() }
    func save(_ entry: DayEntry, at date: Date) async throws -> SaveReceipt { throw Failure() }
    func pendingChanges(limit: Int) async throws -> [PendingChange] { throw Failure() }
    func markSynced(through sequence: Int64) async throws { throw Failure() }
}
