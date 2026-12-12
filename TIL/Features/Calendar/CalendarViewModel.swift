import Foundation
import Observation

struct CalendarCell: Identifiable, Equatable {
    let day: DayKey
    let filled: Set<Prompt>
    let isToday: Bool
    let isFuture: Bool
    var id: DayKey { day }
}

@MainActor
@Observable
final class CalendarViewModel {
    private let journal: Journal
    private(set) var month: DayKey
    private(set) var weeks: [[CalendarCell?]] = []
    private(set) var currentStreak = 0
    private(set) var longestStreak = 0
    private(set) var completeThisMonth = 0
    private(set) var selected: DayKey
    private(set) var selectedEntry: DayEntry
    private(set) var loadError: String?

    init(journal: Journal) {
        self.journal = journal
        month = journal.today.firstOfMonth
        selected = journal.today
        selectedEntry = DayEntry(day: journal.today)
    }

    var today: DayKey { journal.today }
    var canShowNextMonth: Bool { month < today.firstOfMonth }
    var monthTitle: String { DayFormat.monthName(month, calendar: journal.calendar) }
    var yearTitle: String { DayFormat.year(month, calendar: journal.calendar) }
    var weekdaySymbols: [String] { WeekLayout.symbols(journal.calendar) }
    var selectedTitle: String { DayFormat.long(selected, calendar: journal.calendar) }

    func load() async {
        let today = journal.today
        if selected > today { selected = today }
        do {
            let grid = MonthGrid(containing: month, firstWeekday: journal.calendar.firstWeekday)
            let entries = try await journal.entries(from: month, through: month.adding(days: month.daysInMonth - 1))
            weeks = grid.weeks.map { week in
                week.map { day in
                    day.map { CalendarCell(day: $0, filled: entries[$0]?.filledPrompts ?? [], isToday: $0 == today, isFuture: $0 > today) }
                }
            }
            let streaks = try await journal.streaks()
            currentStreak = streaks.current(today: today)
            longestStreak = streaks.longest()
            completeThisMonth = streaks.completeCount(inMonthOf: month)
            if let cached = entries[selected] {
                selectedEntry = cached
            } else {
                selectedEntry = try await journal.entry(for: selected)
            }
            loadError = nil
        } catch {
            loadError = String(describing: error)
        }
    }

    func showPreviousMonth() async { await show(month.addingMonths(-1)) }

    func showNextMonth() async {
        guard canShowNextMonth else { return }
        await show(month.addingMonths(1))
    }

    private func show(_ newMonth: DayKey) async {
        month = newMonth
        let today = journal.today
        if !selected.isSameMonth(as: newMonth) {
            selected = newMonth.isSameMonth(as: today) ? today : newMonth.adding(days: newMonth.daysInMonth - 1)
        }
        await load()
    }

    func select(_ day: DayKey) async {
        guard day <= journal.today else { return }
        selected = day
        do { selectedEntry = try await journal.entry(for: day) } catch { loadError = String(describing: error) }
    }
}
