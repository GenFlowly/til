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

    static func entry(_ day: DayKey, _ values: [EntryField: String] = [:], check: PromiseCheck? = nil) -> DayEntry {
        DayEntry(day: day, values: values, promiseCheck: check)
    }

    /// One answer in each section.
    static func complete(_ day: DayKey, check: PromiseCheck? = nil) -> DayEntry {
        entry(day, [.outcome: "o", .cause: "planning", .action: "a"], check: check)
    }

    /// A full day: every field the flow asks.
    static func full(_ day: DayKey) -> DayEntry {
        entry(day, [.outcome: "Shipped the fix", .helped: "Pairing", .intended: "Finish the migration", .cause: "planning",
                    .prevented: "Estimated 2h, took 6", .trigger: "standup ends", .action: "open the hardest ticket first",
                    .doneWhen: "the ticket has a PR by 3pm"])
    }

    static func temporaryDatabasePath() -> String {
        FileManager.default.temporaryDirectory.appendingPathComponent("til-test-\(UUID().uuidString).sqlite").path
    }

    @MainActor
    static func journal(store: (any EntryStore)? = nil, clock: TestClock = TestClock(now), memory: any MemoryService = NoMemory()) throws -> Journal {
        Journal(store: try store ?? SQLiteEntryStore(path: ":memory:"), memory: memory, clock: clock.clock, calendar: calendar)
    }

    static func defaults() -> UserDefaults { settingsStore().defaults }

    /// A fresh settings suite and its domain name, for what is read from the persistent domain (`AppleLanguages`).
    static func settingsStore() -> (defaults: UserDefaults, domain: String) {
        let suite = "til-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, suite)
    }
}

actor RecordingMemory: MemoryService {
    private(set) var remembered: [DayEntry] = []
    func remember(_ entry: DayEntry) async { remembered.append(entry) }
}

/// A store whose reads and writes fail, for error paths.
struct BrokenStore: EntryStore {
    struct Failure: Error {}
    func entry(for day: DayKey) async throws -> DayEntry { throw Failure() }
    func entries(from start: DayKey, through end: DayKey) async throws -> [DayKey: DayEntry] { throw Failure() }
    func completeDays() async throws -> Set<DayKey> { throw Failure() }
    func earliestDay() async throws -> DayKey? { throw Failure() }
    func save(_ entry: DayEntry, at date: Date) async throws -> SaveReceipt { throw Failure() }
    func pendingChanges(limit: Int) async throws -> [PendingChange] { throw Failure() }
    func markSynced(_ changes: [PendingChange]) async throws { throw Failure() }
    func deleteAll() async throws { throw Failure() }
}

/// Records what Settings asked of the notification centre.
actor FakeScheduler: DailyQuestionScheduler {
    let grants: Bool
    private(set) var scheduled: [Int] = []
    private(set) var cancels = 0
    private(set) var requests = 0
    init(grants: Bool) { self.grants = grants }
    func requestAuthorization() async -> Bool { requests += 1; return grants }
    func schedule(minutesAfterMidnight: Int) async { scheduled.append(minutesAfterMidnight) }
    func cancel() async { cancels += 1 }
}
