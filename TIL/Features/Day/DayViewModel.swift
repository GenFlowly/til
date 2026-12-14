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

    /// One of the last seven days in Today's header.
    struct WeekDay: Identifiable, Hashable {
        enum State: Hashable {
            /// All three sections written.
            case complete
            /// A past day that wasn't completed: a miss, not a reset.
            case missed
            /// Today, still open.
            case open
        }

        let day: DayKey
        let state: State
        var id: DayKey { day }
    }

    /// Today's one next action: the Write row's words and the step it opens.
    struct WritePrompt: Equatable {
        let title: String
        let detail: String
        let start: EntrySection
    }

    private let journal: Journal
    /// The Today tab follows the clock across midnight; a day opened from the calendar stays put.
    let followsToday: Bool
    private(set) var day: DayKey
    private(set) var entry: DayEntry
    private(set) var yesterdaysPromise: TomorrowPromise?
    /// Complete days, for the week in Today's header.
    private(set) var completeDays: Set<DayKey> = []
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
    var title: String { followsToday ? String(localized: "Today") : DayFormat.medium(day, calendar: journal.calendar) }
    var dateLine: String { DayFormat.long(day, calendar: journal.calendar) }

    /// Yesterday's promise is checked on today's page until answered.
    var asksPromiseCheck: Bool { isToday && yesterdaysPromise != nil && entry.promiseCheck == nil }

    /// How yesterday's promise went, once answered on today's page.
    var answeredPromiseCheck: PromiseCheck? {
        guard isToday, yesterdaysPromise != nil else { return nil }
        return entry.promiseCheck
    }

    /// A past day with nothing written: shown as missed, never fillable.
    var isMissedDay: Bool { !canAdd && entry.isEmpty }

    func load() async {
        if followsToday { day = journal.today }
        do {
            entry = try await journal.entry(for: day)
            yesterdaysPromise = isToday ? try await journal.yesterdaysPromise(before: day) : nil
            completeDays = try await journal.streaks().completeDays
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Today

    /// The seven days ending on this day, oldest first. This day's own state follows its entry as it is edited.
    var week: [WeekDay] {
        (0..<7).map { offset in
            let date = day.adding(days: offset - 6)
            if date == day { return WeekDay(day: date, state: entry.isComplete ? .complete : .open) }
            return WeekDay(day: date, state: completeDays.contains(date) ? .complete : .missed)
        }
    }

    /// "6 of 7 complete", for VoiceOver and tests.
    var weekSummary: String {
        String(localized: "\(week.filter { $0.state == .complete }.count) of \(week.count) complete", comment: "Days complete in the last 7, such as \"6 of 7 complete\"")
    }

    /// The one next action on Today, until all three sections are written. Opens the flow at the first section
    /// with nothing in it.
    func writePrompt(timeboxMinutes: Int) -> WritePrompt? {
        guard followsToday, canAdd, !entry.isComplete else { return nil }
        let total = EntrySection.allCases.count
        let start = EntrySection.allCases.first { !entry.filledSections.contains($0) } ?? .accomplished
        let written = entry.filledSections.count
        if written == 0 {
            let questions = NumberWords.questions(total)
            let detail = timeboxMinutes < 1 ? questions
                : String(localized: "\(questions), about \(NumberWords.minutes(timeboxMinutes))", comment: "Such as \"Three questions, about five minutes\"")
            let title = asksPromiseCheck ? String(localized: "Then write today") : String(localized: "Write today")
            return WritePrompt(title: title, detail: detail, start: start)
        }
        return WritePrompt(title: String(localized: "Finish today"), detail: NumberWords.questionsLeft(total - written), start: start)
    }

    /// Sections with something written, in the order they are asked.
    var writtenSections: [EntrySection] {
        EntrySection.allCases.filter { !rows(in: $0).isEmpty }
    }

    /// Under Today's answers: how to change them, and "Noted." once the day is complete.
    var todayFootnote: String? {
        guard !writtenSections.isEmpty else { return nil }
        return entry.isComplete ? String(localized: "Noted. Tap a line to change it.") : String(localized: "Tap a line to change it.")
    }

    /// An answer as Today shows it, without its field label: "Done when" reads as a sentence.
    func todayText(for row: Row) -> String {
        if row.kind == .field(.doneWhen) { return TomorrowPromise.doneWhenSentence(for: row.value) ?? row.value }
        return row.value
    }

    func rows(in section: EntrySection) -> [Row] {
        var rows: [Row] = []
        for field in EntryField.allCases where field.section == section {
            switch field {
            case .trigger:
                if let promise = entry.promise { rows.append(Row(kind: .promise, label: Self.promiseLabel, value: promise.sentence)) }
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
    /// The label of the promise row, which covers both the trigger and the action.
    private static var promiseLabel: String { String(localized: "If \u{2026} then", comment: "Label of the promise row: If [trigger] then [action]") }

    func showsAddRow(_ section: EntrySection) -> Bool {
        canAdd && section.fields.contains { !entry.has($0) }
    }

    func addLabel(_ section: EntrySection) -> String {
        entry.filledSections.contains(section) ? String(localized: "Add more") : section.addLabel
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
        let label = kind == .promise ? Self.promiseLabel : kind.fields.first?.label ?? ""
        if await save(next) {
            undo = Undo(message: String(localized: "Removed \u{201C}\(label)\u{201D}", comment: "Toast after a swipe delete; %@ is the field's label"), previous: previous)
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
