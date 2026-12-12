import Foundation
import Observation

@MainActor
@Observable
final class DayDetailViewModel {
    private let journal: Journal
    private(set) var day: DayKey
    private(set) var entry: DayEntry
    private(set) var loadError: String?

    init(journal: Journal, day: DayKey) {
        self.journal = journal
        self.day = day
        entry = DayEntry(day: day)
    }

    var title: String { DayFormat.medium(day, calendar: journal.calendar) }
    var previousTitle: String { DayFormat.medium(day.adding(days: -1), calendar: journal.calendar) }
    var nextTitle: String { DayFormat.medium(day.adding(days: 1), calendar: journal.calendar) }
    var canShowNext: Bool { day < journal.today }
    var isEditable: Bool { journal.isEditable(day) }

    func load() async {
        do {
            entry = try await journal.entry(for: day)
            loadError = nil
        } catch {
            loadError = String(describing: error)
        }
    }

    func showPrevious() async {
        day = day.adding(days: -1)
        await load()
    }

    func showNext() async {
        guard canShowNext else { return }
        day = day.adding(days: 1)
        await load()
    }
}
