import Foundation
import Observation

struct WeekDayItem: Identifiable, Equatable {
    let day: DayKey
    let symbol: String
    let filled: Set<Prompt>
    let isToday: Bool
    let isFuture: Bool
    var id: DayKey { day }
}

@MainActor
@Observable
final class TodayViewModel {
    private let journal: Journal
    private(set) var day: DayKey
    private(set) var entry: DayEntry
    private(set) var streak = 0
    private(set) var week: [WeekDayItem] = []
    private(set) var loadError: String?

    init(journal: Journal) {
        self.journal = journal
        day = journal.today
        entry = DayEntry(day: journal.today)
    }

    var filledCount: Int { entry.filledPrompts.count }
    var progressText: String { "\(filledCount) of 3" }
    var dateText: String { DayFormat.long(day, calendar: journal.calendar) }

    func load() async {
        day = journal.today
        do {
            entry = try await journal.entry(for: day)
            streak = try await journal.streaks().current(today: day)
            let days = WeekLayout.days(containing: day, firstWeekday: journal.calendar.firstWeekday)
            let entries = try await journal.entries(from: days[0], through: days[6])
            let symbols = WeekLayout.symbols(journal.calendar)
            week = days.enumerated().map { index, d in
                WeekDayItem(day: d, symbol: symbols[index], filled: entries[d]?.filledPrompts ?? [], isToday: d == day, isFuture: d > day)
            }
            loadError = nil
        } catch {
            loadError = String(describing: error)
        }
    }
}
