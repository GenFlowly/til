import Foundation
import Observation

/// One day's answers as a list of rows, with in-place edits, deletes and a short-lived undo.
@MainActor
@Observable
final class DayViewModel {
    /// A row is one field, except the promise, which reads "If … then …" and covers the trigger and the action.
    enum RowKind: Hashable {
        case field(EntryField)
        case promise

        var fields: [EntryField] {
            switch self {
            case .field(let field): [field]
            case .promise: [.trigger, .action]
            }
        }

        var id: String {
            switch self {
            case .field(let field): field.rawValue
            case .promise: "promise"
            }
        }
    }

    struct Row: Identifiable, Hashable {
        let kind: RowKind
        let label: String
        let value: String
        var cause: Cause?
        var id: String { kind.id }
    }

    struct Undo: Identifiable, Equatable {
        let id = UUID()
        let message: String
        let previous: DayEntry
    }

    private let journal: Journal
    /// The Today tab follows the clock across midnight; a day opened from the calendar stays put.
    let followsToday: Bool
    private(set) var day: DayKey
    private(set) var entry: DayEntry
    private(set) var yesterdaysPromise: TomorrowPromise?
    private(set) var streak = 0
    private(set) var undo: Undo?
    private(set) var errorMessage: String?

    init(journal: Journal, day: DayKey? = nil) {
        self.journal = journal
        followsToday = day == nil
        let start = day ?? journal.today
        self.day = start
        entry = DayEntry(day: start)
    }

    var isToday: Bool { day == journal.today }
    var canAdd: Bool { journal.canAdd(to: day) }
    var title: String { followsToday ? "Today" : DayFormat.medium(day, calendar: journal.calendar) }
    var dateLine: String { DayFormat.long(day, calendar: journal.calendar) }

    /// Yesterday's promise is checked on today's page until answered.
    var asksPromiseCheck: Bool { isToday && yesterdaysPromise != nil && entry.promiseCheck == nil }

    var promiseCheckLine: String? {
        guard isToday, yesterdaysPromise != nil, let check = entry.promiseCheck else { return nil }
        return "Yesterday\u{2019}s promise · \(check.summary)"
    }

    /// A past day with nothing written: shown as missed, never fillable.
    var isMissedDay: Bool { !canAdd && entry.isEmpty }

    func load() async {
        if followsToday { day = journal.today }
        do {
            entry = try await journal.entry(for: day)
            yesterdaysPromise = isToday ? try await journal.yesterdaysPromise(before: day) : nil
            streak = try await journal.streaks().current(today: journal.today)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func rows(in section: EntrySection) -> [Row] {
        var rows: [Row] = []
        for field in EntryField.allCases where field.section == section {
            switch field {
            case .trigger:
                if let promise = entry.promise { rows.append(Row(kind: .promise, label: "If \u{2026} then", value: promise.sentence)) }
            case .action:
                continue
            case .cause:
                if let cause = entry.cause { rows.append(Row(kind: .field(.cause), label: field.label, value: cause.title, cause: cause)) }
            default:
                if entry.has(field) { rows.append(Row(kind: .field(field), label: field.label, value: DayEntry.trimmed(entry.value(field)))) }
            }
        }
        return rows
    }

    /// Today only, while the section still has something unasked.
    func showsAddRow(_ section: EntrySection) -> Bool {
        canAdd && section.fields.contains { !entry.has($0) }
    }

    func addLabel(_ section: EntrySection) -> String {
        entry.filledSections.contains(section) ? "Add more" : section.addLabel
    }

    func editText(for kind: RowKind) -> String {
        switch kind {
        case .field(let field): DayEntry.trimmed(entry.value(field))
        case .promise: ""
        }
    }

    // MARK: Changes

    /// Saves an edited value. Clearing it deletes the field, with the same undo as a swipe.
    func update(_ field: EntryField, text: String) async {
        let trimmed = DayEntry.trimmed(text)
        guard trimmed != DayEntry.trimmed(entry.value(field)) else { return }
        if trimmed.isEmpty { return await delete(.field(field)) }
        var next = entry
        next.set(field, trimmed)
        await save(next)
    }

    func updatePromise(trigger: String, action: String) async {
        let trigger = DayEntry.trimmed(trigger), action = DayEntry.trimmed(action)
        guard trigger != DayEntry.trimmed(entry.value(.trigger)) || action != DayEntry.trimmed(entry.value(.action)) else { return }
        if trigger.isEmpty && action.isEmpty { return await delete(.promise) }
        var next = entry
        next.set(.trigger, trigger)
        next.set(.action, action)
        await save(next)
    }

    func setCause(_ cause: Cause) async {
        guard entry.cause != cause else { return }
        var next = entry
        next.set(.cause, cause.rawValue)
        await save(next)
    }

    func delete(_ kind: RowKind) async {
        let previous = entry
        var next = entry
        for field in kind.fields { next.remove(field) }
        guard next != previous else { return }
        let label = kind == .promise ? "If \u{2026} then" : kind.fields.first?.label ?? ""
        if await save(next) {
            undo = Undo(message: "Removed \u{201C}\(label)\u{201D}", previous: previous)
        }
    }

    func undoLastDelete() async {
        guard let undo else { return }
        self.undo = nil
        await save(undo.previous, restoring: true)
    }

    func dismissUndo(_ id: UUID) {
        if undo?.id == id { undo = nil }
    }

    func answerPromise(_ check: PromiseCheck) async {
        var next = entry
        next.promiseCheck = check
        await save(next)
    }

    @discardableResult
    private func save(_ next: DayEntry, restoring: Bool = false) async -> Bool {
        do {
            let receipt = try await journal.save(next, restoring: restoring)
            entry = receipt.entry
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
