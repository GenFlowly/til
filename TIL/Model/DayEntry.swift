import Foundation

/// Everything recorded for one day: one text answer per field, plus the check on yesterday's promise.
struct DayEntry: Hashable, Sendable, Codable {
    let day: DayKey
    private(set) var values: [EntryField: String]
    var promiseCheck: PromiseCheck?

    init(day: DayKey, values: [EntryField: String] = [:], promiseCheck: PromiseCheck? = nil) {
        self.day = day
        self.values = values.filter { !$0.value.isEmpty }
        self.promiseCheck = promiseCheck
    }

    /// The text for `field`, or "" when there is none.
    func value(_ field: EntryField) -> String { values[field] ?? "" }

    func has(_ field: EntryField) -> Bool { !DayEntry.trimmed(value(field)).isEmpty }

    mutating func set(_ field: EntryField, _ text: String) {
        values[field] = text.isEmpty ? nil : text
    }

    mutating func remove(_ field: EntryField) { values[field] = nil }

    /// Fields with visible text.
    var filledFields: Set<EntryField> { Set(EntryField.allCases.filter(has)) }

    /// Sections with at least one answer. Drives the day ring.
    var filledSections: Set<EntrySection> { Set(filledFields.map(\.section)) }

    var isComplete: Bool { filledSections.count == EntrySection.allCases.count }

    /// Nothing written (a promise check alone doesn't count as writing).
    var isEmpty: Bool { filledFields.isEmpty }

    var cause: Cause? { Cause(rawValue: DayEntry.trimmed(value(.cause))) }

    /// The if-then promise made for tomorrow, when there is one.
    var promise: TomorrowPromise? {
        TomorrowPromise(trigger: DayEntry.trimmed(value(.trigger)), action: DayEntry.trimmed(value(.action)),
                        doneWhen: DayEntry.trimmed(value(.doneWhen)))
    }

    /// Trimmed copy without blank values or unknown causes, as stored.
    var normalized: DayEntry {
        var copy = DayEntry(day: day, promiseCheck: promiseCheck)
        for field in EntryField.allCases {
            let text = DayEntry.trimmed(value(field))
            guard !text.isEmpty else { continue }
            if field == .cause, Cause(rawValue: text) == nil { continue }
            copy.set(field, text)
        }
        return copy
    }

    /// One line per section for summaries ("Shipped the fix · pairing with Mia").
    func summary(of section: EntrySection) -> String {
        switch section {
        case .accomplished:
            return [value(.outcome), value(.helped), value(.learnt)].map(DayEntry.trimmed).filter { !$0.isEmpty }.joined(separator: " · ")
        case .fellShort:
            let detail = has(.prevented) ? value(.prevented) : has(.intended) ? value(.intended) : value(.learnt)
            return [cause?.title ?? "", DayEntry.trimmed(detail)].filter { !$0.isEmpty }.joined(separator: " · ")
        case .tomorrow:
            return promise?.sentence ?? DayEntry.trimmed(value(.doneWhen))
        }
    }

    static func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// "If standup ends, I will open the hardest ticket first." plus how to tell it's done.
struct TomorrowPromise: Hashable, Sendable {
    let trigger: String
    let action: String
    let doneWhen: String

    /// Nil when neither the trigger nor the action is written.
    init?(trigger: String, action: String, doneWhen: String) {
        guard !trigger.isEmpty || !action.isEmpty else { return nil }
        self.trigger = trigger
        self.action = action
        self.doneWhen = doneWhen
    }

    var sentence: String {
        let action = TomorrowPromise.stripped(self.action)
        let trigger = TomorrowPromise.stripped(self.trigger)
        switch (trigger.isEmpty, action.isEmpty) {
        case (false, false): return String(localized: "If \(trigger), I will \(action).")
        case (true, false): return String(localized: "I will \(action).")
        default: return String(localized: "If \(trigger)\u{2026}", comment: "A promise with a trigger and no action yet")
        }
    }

    var doneWhenSentence: String? { TomorrowPromise.doneWhenSentence(for: doneWhen) }

    /// "Done when the ticket has a PR by 3pm." for a written result, nil for a blank one.
    static func doneWhenSentence(for text: String) -> String? {
        let text = DayEntry.trimmed(text)
        return text.isEmpty ? nil : String(localized: "Done when \(stripped(text)).")
    }

    /// Drops a trailing full stop so the sentence doesn't end in "..".
    private static func stripped(_ text: String) -> String {
        var text = text
        while let last = text.last, last == "." || last == "!" { text.removeLast() }
        return text
    }
}
