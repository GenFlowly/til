import Foundation
import Observation

struct CalendarCell: Identifiable, Equatable {
    let day: DayKey
    let filled: Set<EntrySection>
    let isToday: Bool
    let isFuture: Bool
    var id: DayKey { day }
}

struct CalendarMonth: Identifiable, Equatable {
    let month: DayKey
    let title: String
    let weeks: [[CalendarCell?]]
    var id: DayKey { month }
    var cells: [CalendarCell] { weeks.flatMap { $0 }.compactMap { $0 } }
}

/// One of the three numbers in the pinned strip.
struct PatternStat: Equatable, Identifiable {
    let id: String
    let value: String
    let of: String
    /// 0...1, drawn as the bar under the number.
    let fraction: Double
    let label: String
    let section: EntrySection
}

/// Months newest first, back to the first entry, and the current month's patterns.
@MainActor
@Observable
final class CalendarViewModel {
    private let journal: Journal
    private(set) var months: [CalendarMonth] = []
    private(set) var currentStreak = 0
    private(set) var longestStreak = 0
    private(set) var stats = MonthStats()
    private(set) var loadError: String?

    init(journal: Journal) { self.journal = journal }

    var weekdaySymbols: [String] { WeekLayout.symbols(journal.calendar) }

    var streakLine: String {
        if currentStreak > 0 { return String(localized: "\(currentStreak)-day streak · longest \(longestStreak)") }
        if longestStreak > 0 { return String(localized: "Longest streak \(longestStreak) days") }
        return String(localized: "Complete a day to start a streak")
    }

    var patterns: [PatternStat] {
        let soFar = max(stats.daysSoFar, 1)
        let promisesKept = String(localized: "Promises kept")
        let promises = stats.promisesChecked == 0
            ? PatternStat(id: "promises", value: "\u{2014}", of: "", fraction: 0, label: promisesKept, section: .tomorrow)
            : PatternStat(id: "promises", value: "\(stats.promisesKept)", of: "/ \(stats.promisesChecked)",
                          fraction: Double(stats.promisesKept) / Double(stats.promisesChecked), label: promisesKept, section: .tomorrow)
        let blocker = stats.topCause.map {
            PatternStat(id: "blocker", value: $0.title, of: "", fraction: Double(stats.topCauseDays) / Double(soFar),
                        label: String(localized: "Blocker · \(stats.topCauseDays) days", comment: "On how many days this month the top cause was chosen"), section: .fellShort)
        } ?? PatternStat(id: "blocker", value: String(localized: "None", comment: "No top cause this month"), of: "", fraction: 0,
                         label: String(localized: "No blocker yet"), section: .fellShort)
        return [
            PatternStat(id: "days", value: "\(stats.daysComplete)", of: "/ \(stats.daysSoFar)",
                        fraction: Double(stats.daysComplete) / Double(soFar), label: String(localized: "Days complete"), section: .accomplished),
            promises,
            blocker,
        ]
    }

    func load() async {
        let today = journal.today
        do {
            let first = try await journal.earliestDay().map { min($0, today) } ?? today
            var starts: [DayKey] = []
            var cursor = today.firstOfMonth
            while cursor >= first.firstOfMonth {
                starts.append(cursor)
                cursor = cursor.addingMonths(-1)
            }
            let entries = try await journal.entries(from: starts.last ?? today.firstOfMonth, through: today)
            months = starts.map { start in
                let grid = MonthGrid(containing: start, firstWeekday: journal.calendar.firstWeekday)
                let weeks = grid.weeks.map { week in
                    week.map { day in
                        day.map { CalendarCell(day: $0, filled: entries[$0]?.filledSections ?? [], isToday: $0 == today, isFuture: $0 > today) }
                    }
                }
                return CalendarMonth(month: start, title: DayFormat.monthTitle(start, today: today, calendar: journal.calendar), weeks: weeks)
            }
            let streaks = try await journal.streaks()
            currentStreak = streaks.current(today: today)
            longestStreak = streaks.longest()
            stats = try await journal.monthStats(for: today)
            loadError = nil
        } catch {
            loadError = String(describing: error)
        }
    }
}
