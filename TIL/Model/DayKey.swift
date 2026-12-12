import Foundation

/// A calendar day as the person experienced it (their local date when they wrote the entry).
/// Arithmetic runs on a fixed UTC Gregorian calendar so daylight-saving shifts never skip or repeat a day.
struct DayKey: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The local calendar day containing `date` in `calendar`'s time zone.
    init(date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year!, month: parts.month!, day: parts.day!)
    }

    /// Parses `yyyy-MM-dd`. Rejects dates that do not exist (2026-02-30).
    init?(string: String) {
        let parts = string.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else { return nil }
        let candidate = DayKey(year: y, month: m, day: d)
        guard let date = candidate.utcMidnight, DayKey(date: date, calendar: DayKey.utc) == candidate else { return nil }
        self = candidate
    }

    var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    private var utcMidnight: Date? {
        DayKey.utc.date(from: DateComponents(year: year, month: month, day: day))
    }

    func adding(days: Int) -> DayKey {
        let date = DayKey.utc.date(byAdding: .day, value: days, to: utcMidnight!)!
        return DayKey(date: date, calendar: DayKey.utc)
    }

    /// Whole days from `self` to `other` (positive when `other` is later).
    func days(to other: DayKey) -> Int {
        DayKey.utc.dateComponents([.day], from: utcMidnight!, to: other.utcMidnight!).day!
    }

    /// 1 = Sunday ... 7 = Saturday, matching `Calendar.firstWeekday`.
    var weekday: Int { DayKey.utc.component(.weekday, from: utcMidnight!) }

    var firstOfMonth: DayKey { DayKey(year: year, month: month, day: 1) }

    var daysInMonth: Int { DayKey.utc.range(of: .day, in: .month, for: utcMidnight!)!.count }

    func addingMonths(_ months: Int) -> DayKey {
        let date = DayKey.utc.date(byAdding: .month, value: months, to: firstOfMonth.utcMidnight!)!
        return DayKey(date: date, calendar: DayKey.utc)
    }

    func isSameMonth(as other: DayKey) -> Bool { year == other.year && month == other.month }

    /// Noon of this day in `calendar`'s time zone, for display formatting (noon never falls in a DST gap).
    func date(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }
}
