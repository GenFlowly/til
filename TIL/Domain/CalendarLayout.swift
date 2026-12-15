import Foundation

/// The weeks of one month as rows of seven cells; `nil` cells pad the first and last week.
struct MonthGrid: Sendable, Equatable {
    let month: DayKey
    let firstWeekday: Int

    init(containing day: DayKey, firstWeekday: Int) {
        month = day.firstOfMonth
        self.firstWeekday = firstWeekday
    }

    var leadingBlanks: Int { (month.weekday - firstWeekday + 7) % 7 }

    var days: [DayKey] { (0..<month.daysInMonth).map { month.adding(days: $0) } }

    var weeks: [[DayKey?]] {
        var cells: [DayKey?] = Array(repeating: nil, count: leadingBlanks) + days.map { Optional($0) }
        while cells.count % 7 != 0 { cells.append(nil) }
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }
}

enum WeekLayout {
    /// The seven days of the week containing `day`, starting on `firstWeekday` (1 = Sunday).
    static func days(containing day: DayKey, firstWeekday: Int) -> [DayKey] {
        let offset = (day.weekday - firstWeekday + 7) % 7
        let start = day.adding(days: -offset)
        return (0..<7).map { start.adding(days: $0) }
    }

    /// Weekday symbols reordered to start on `calendar.firstWeekday`.
    static func symbols(_ calendar: Calendar, short: Bool = true) -> [String] {
        // A DateFormatter, because Calendar's own symbols don't follow a locale set after the fact.
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = calendar.inAppLanguage.locale ?? .current
        let all = short ? formatter.veryShortStandaloneWeekdaySymbols! : formatter.standaloneWeekdaySymbols!
        let start = calendar.firstWeekday - 1
        return Array(all[start...] + all[..<start])
    }
}

extension Calendar {
    /// The same calendar in the language chosen in Settings, so month and weekday names follow a switch made while
    /// the app runs; unchanged when nothing is chosen.
    var inAppLanguage: Calendar {
        guard let locale = LanguageOverride.locale else { return self }
        var calendar = self
        calendar.locale = locale
        return calendar
    }
}

enum DayFormat {
    private static func style(_ calendar: Calendar) -> Date.FormatStyle {
        let calendar = calendar.inAppLanguage
        return Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
    }

    /// "Friday, December 11"
    static func long(_ day: DayKey, calendar: Calendar) -> String {
        day.date(in: calendar).formatted(style(calendar).weekday(.wide).month(.wide).day())
    }

    /// "Friday, Dec 11"
    static func medium(_ day: DayKey, calendar: Calendar) -> String {
        day.date(in: calendar).formatted(style(calendar).weekday(.wide).month(.abbreviated).day())
    }

    /// "December"
    static func monthName(_ day: DayKey, calendar: Calendar) -> String {
        day.date(in: calendar).formatted(style(calendar).month(.wide))
    }

    /// "2026"
    static func year(_ day: DayKey, calendar: Calendar) -> String {
        day.date(in: calendar).formatted(style(calendar).year())
    }

    /// "December" in the current year, "December 2025" before it.
    static func monthTitle(_ day: DayKey, today: DayKey, calendar: Calendar) -> String {
        day.year == today.year ? monthName(day, calendar: calendar) : day.date(in: calendar).formatted(style(calendar).month(.wide).year())
    }

    /// "Friday, December 11, 2026"
    static func full(_ day: DayKey, calendar: Calendar) -> String {
        day.date(in: calendar).formatted(style(calendar).weekday(.wide).month(.wide).day().year())
    }
}
