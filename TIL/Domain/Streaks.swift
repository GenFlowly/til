import Foundation

/// Streak maths over the set of complete days (all three prompts filled).
struct Streaks: Sendable, Equatable {
    let completeDays: Set<DayKey>

    /// Consecutive complete days ending today, or ending yesterday while today is still open.
    func current(today: DayKey) -> Int {
        var cursor = completeDays.contains(today) ? today : today.adding(days: -1)
        var count = 0
        while completeDays.contains(cursor) {
            count += 1
            cursor = cursor.adding(days: -1)
        }
        return count
    }

    func longest() -> Int {
        var best = 0
        var run = 0
        var previous: DayKey?
        for day in completeDays.sorted() {
            if let previous, previous.adding(days: 1) == day { run += 1 } else { run = 1 }
            best = max(best, run)
            previous = day
        }
        return best
    }

    func completeCount(inMonthOf day: DayKey) -> Int {
        completeDays.filter { $0.isSameMonth(as: day) }.count
    }
}
