import Foundation

/// One day as sync sees it. Every answer carries the time it was last set, and a cleared answer keeps the time it
/// was cleared (with no text), so two devices that changed the same day merge answer by answer instead of one
/// overwriting the other.
struct DayState: Codable, Equatable, Sendable {
    /// The promise check travels as one more answer under this key.
    static let promiseCheckKey = "promise_check"

    var day: String
    /// Current answers, by `EntryField` raw value or `promiseCheckKey`.
    var values: [String: String] = [:]
    /// Seconds since 1970 when each key was last set or cleared. A key here but not in `values` was cleared.
    var stamps: [String: Double] = [:]
    /// When the day first reached all three sections, on whichever device got there first.
    var completedAt: Double?

    /// Nothing written. A cleared day still has stamps, so the clearing can reach other devices.
    var isEmpty: Bool { values.isEmpty }

    /// Answer by answer, the later change wins, whether it set or cleared the answer. Changes made at the same
    /// instant fall back to a fixed order (a set value over a clear, then the larger text), so every device
    /// settles on the same day.
    func merged(with other: DayState) -> DayState {
        var result = DayState(day: day)
        let keys = Set(stamps.keys).union(values.keys).union(other.stamps.keys).union(other.values.keys)
        for key in keys {
            let mine = Change(value: values[key], stamp: stamps[key] ?? 0)
            let theirs = Change(value: other.values[key], stamp: other.stamps[key] ?? 0)
            let winner = mine.isAfter(theirs) ? mine : theirs
            result.stamps[key] = winner.stamp
            result.values[key] = winner.value
        }
        result.completedAt = [completedAt, other.completedAt].compactMap { $0 }.min()
        return result
    }
}

private struct Change {
    let value: String?
    let stamp: Double

    func isAfter(_ other: Change) -> Bool {
        if stamp != other.stamp { return stamp > other.stamp }
        switch (value, other.value) {
        case (nil, nil): return true
        case (nil, _?): return false
        case (_?, nil): return true
        case let (mine?, theirs?): return mine >= theirs
        }
    }
}
