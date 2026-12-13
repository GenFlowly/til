import Foundation
import Observation

/// One pass through the template: three short steps, then a calm acknowledgement.
/// Every step change and every close saves, so writing is never lost.
@MainActor
@Observable
final class EntryFlowViewModel {
    enum Stage: Equatable {
        case step(EntrySection)
        case saved
    }

    private let journal: Journal
    let day: DayKey
    private(set) var stage: Stage
    private(set) var draft: DayEntry
    /// Last saved version, to skip saves that change nothing.
    private(set) var saved: DayEntry
    private(set) var yesterdaysPromise: TomorrowPromise?
    /// Current streak not counting today: "Day N" is this streak plus one.
    private(set) var streakBeforeToday = 0
    private(set) var streakAfterSave = 0
    private(set) var loaded = false
    private(set) var saveError: String?
    let openedAt: Date
    private(set) var finishedAt: Date?
    /// The field that should have the cursor. The screen mirrors it into SwiftUI focus.
    var focus: EntryField?

    init(journal: Journal, day: DayKey, start: EntrySection) {
        self.journal = journal
        self.day = day
        stage = .step(start)
        draft = DayEntry(day: day)
        saved = DayEntry(day: day)
        openedAt = journal.clock.now()
    }

    var section: EntrySection? {
        if case .step(let section) = stage { return section }
        return nil
    }

    func load() async {
        do {
            let entry = try await journal.entry(for: day)
            draft = entry
            saved = entry
            yesterdaysPromise = try await journal.yesterdaysPromise(before: day)
            let streaks = try await journal.streaks()
            let yesterday = day.adding(days: -1)
            // A streak only carries into today if yesterday was complete.
            streakBeforeToday = streaks.completeDays.contains(yesterday) ? streaks.current(today: yesterday) : 0
        } catch {
            saveError = error.localizedDescription
        }
        loaded = true
        if let section { focus = section.textFields.first }
    }

    // MARK: Reading

    func value(_ field: EntryField) -> String { draft.value(field) }

    var dayNumber: Int { streakBeforeToday + 1 }

    var stepLabel: String {
        guard let section else { return "" }
        return "\(section.step) of \(EntrySection.allCases.count)"
    }

    var actionTitle: String { section == .tomorrow ? "Done" : "Next" }

    /// "Today" for the first two steps, "Tomorrow" for the promise.
    var eyebrow: String { section == .tomorrow ? "Tomorrow" : "Today" }

    /// Yesterday's promise is asked once, at the top of the first step, until it is answered.
    var asksPromiseCheck: Bool { section == .accomplished && yesterdaysPromise != nil && draft.promiseCheck == nil }

    /// Earlier answers, one line each, so the step keeps its context without the whole template on screen.
    var answeredLines: [(section: EntrySection?, text: String)] {
        guard let section else { return [] }
        var lines: [(EntrySection?, String)] = []
        if yesterdaysPromise != nil, let check = draft.promiseCheck, section != .tomorrow {
            lines.append((nil, "Yesterday\u{2019}s promise · \(check.summary)"))
        }
        for earlier in EntrySection.allCases where earlier.step < section.step {
            let summary = draft.summary(of: earlier)
            if !summary.isEmpty { lines.append((earlier, summary)) }
        }
        return lines
    }

    // MARK: Writing

    func set(_ field: EntryField, _ text: String) { draft.set(field, text) }

    func answerPromise(_ check: PromiseCheck) {
        draft.promiseCheck = check
        Task { await save() }
    }

    func toggleCause(_ cause: Cause) {
        if draft.cause == cause { draft.remove(.cause) } else { draft.set(.cause, cause.rawValue) }
    }

    /// Return in a field: on to the next field of this step, or on to the next step after the last one.
    func submit(from field: EntryField) async {
        guard let section else { return }
        let fields = section.textFields
        if let index = fields.firstIndex(of: field), index + 1 < fields.count {
            focus = fields[index + 1]
        } else {
            await advance()
        }
    }

    /// Next / Done.
    func advance() async {
        guard let section else { return }
        await save()
        if let next = section.next {
            stage = .step(next)
            focus = next.textFields.first
        } else {
            await finish()
        }
    }

    func finish() async {
        await save()
        finishedAt = journal.clock.now()
        streakAfterSave = (try? await journal.streaks().current(today: day)) ?? streakAfterSave
        focus = nil
        stage = .saved
    }

    /// Saves when something changed since the last save. Called on every step change and when the sheet closes.
    func save() async {
        guard draft.normalized != saved.normalized else { return }
        do {
            let receipt = try await journal.save(draft, editingSince: day)
            saved = receipt.entry
            saveError = nil
        } catch {
            saveError = error.localizedDescription
        }
    }

    // MARK: Saved screen

    var savedDetail: String {
        let entry = saved
        if entry.isComplete {
            return "Day \(max(streakAfterSave, 1)) kept. \(durationText)."
        }
        let count = entry.filledSections.count
        return count == 0 ? "Nothing written yet. Come back any time." : "\(count) of 3 today. Add the rest any time."
    }

    var durationText: String {
        let seconds = (finishedAt ?? journal.clock.now()).timeIntervalSince(openedAt)
        let minutes = Int(seconds / 60)
        switch minutes {
        case ..<1: return "Under a minute"
        case 1: return "One minute"
        default:
            let formatter = NumberFormatter()
            formatter.numberStyle = .spellOut
            formatter.locale = journal.calendar.locale ?? .current
            let words = formatter.string(from: NSNumber(value: minutes)) ?? "\(minutes)"
            return words.prefix(1).uppercased() + words.dropFirst() + " minutes"
        }
    }

    // MARK: Timebox

    /// Countdown state for a timebox of `minutes` (nil when the countdown is off).
    func timer(at now: Date, minutes: Int) -> (progress: Double, text: String)? {
        guard minutes > 0 else { return nil }
        let total = Double(minutes * 60)
        let used = min(total, max(0, now.timeIntervalSince(openedAt)))
        let left = Int((total - used).rounded(.up))
        return (used / total, String(format: "%d:%02d", left / 60, left % 60))
    }
}

extension EntrySection {
    /// The fields typed into in this step, in Return order. The cause is chosen with chips instead.
    var textFields: [EntryField] { fields.filter { $0 != .cause } }
}
