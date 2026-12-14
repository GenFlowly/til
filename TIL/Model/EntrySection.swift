import SwiftUI

/// The three parts of a day's entry, in the order they are asked. Each owns a ring segment, clockwise from 12 o'clock.
enum EntrySection: String, CaseIterable, Identifiable, Sendable, Codable {
    case accomplished
    case fellShort
    case tomorrow

    var id: String { rawValue }

    /// 1, 2, 3: the step in the entry flow.
    var step: Int { (EntrySection.allCases.firstIndex(of: self) ?? 0) + 1 }

    var title: String {
        switch self {
        case .accomplished: "Accomplished"
        case .fellShort: "Fell short"
        case .tomorrow: "Tomorrow's promise"
        }
    }

    /// The section's name inside Today's answers card, where space is tighter: "Tomorrow" for the promise.
    var shortTitle: String {
        switch self {
        case .tomorrow: "Tomorrow"
        default: title
        }
    }

    /// The question at the top of the step.
    var question: String {
        switch self {
        case .accomplished: "What did you ship today?"
        case .fellShort: "Where did it fall short?"
        case .tomorrow: "One promise for tomorrow"
        }
    }

    /// Label of the Today row that opens the entry flow at this step.
    var addLabel: String {
        switch self {
        case .accomplished: "Add what you shipped"
        case .fellShort: "Add where it fell short"
        case .tomorrow: "Add tomorrow's promise"
        }
    }

    /// Fields asked in this section's step (the legacy field is shown, never asked).
    var fields: [EntryField] { EntryField.allCases.filter { $0.section == self && !$0.isLegacy } }

    var accent: Color {
        switch self {
        case .accomplished: TILColor.accentDone
        case .fellShort: TILColor.accentLearnt
        case .tomorrow: TILColor.accentNext
        }
    }

    var tint: Color {
        switch self {
        case .accomplished: TILColor.tintDone
        case .fellShort: TILColor.tintLearnt
        case .tomorrow: TILColor.tintNext
        }
    }

    var next: EntrySection? {
        let all = EntrySection.allCases
        let index = all.firstIndex(of: self)!
        return index + 1 < all.count ? all[index + 1] : nil
    }

    var previous: EntrySection? {
        let all = EntrySection.allCases
        let index = all.firstIndex(of: self)!
        return index > 0 ? all[index - 1] : nil
    }
}

/// One answer within a section. Raw values are persisted; never rename them.
enum EntryField: String, CaseIterable, Identifiable, Sendable, Codable {
    case outcome
    case helped
    /// v0 "Today I learnt" notes, migrated into Fell short. Shown and deletable, never asked again.
    case learnt
    case intended
    case cause
    case prevented
    case trigger
    case action
    case doneWhen = "done_when"

    var id: String { rawValue }

    var section: EntrySection {
        switch self {
        case .outcome, .helped: .accomplished
        case .learnt, .intended, .cause, .prevented: .fellShort
        case .trigger, .action, .doneWhen: .tomorrow
        }
    }

    var isLegacy: Bool { self == .learnt }

    /// Small caps label above the value, in the flow and the day view.
    var label: String {
        switch self {
        case .outcome: "Outcome"
        case .helped: "What helped"
        case .learnt: "Learnt"
        case .intended: "Intended"
        case .cause: "Cause"
        case .prevented: "What prevented it"
        case .trigger: "If"
        case .action: "Then I will"
        case .doneWhen: "Done when"
        }
    }

    var placeholder: String {
        switch self {
        case .outcome: "A concrete outcome. One line is enough"
        case .helped: "The action that helped"
        case .learnt: ""
        case .intended: "What you meant to do"
        case .cause: ""
        case .prevented: "What got in the way, specifically"
        case .trigger: "a trigger"
        case .action: "a specific action"
        case .doneWhen: "a measurable result"
        }
    }
}

/// Why a day fell short. Process, not self.
enum Cause: String, CaseIterable, Identifiable, Sendable, Codable {
    case planning, distraction, energy, skill, dependency
    var id: String { rawValue }
    var title: String { rawValue }
}

/// The answer to "Did it happen?" about yesterday's promise, stored on the day it was asked.
enum PromiseCheck: String, CaseIterable, Identifiable, Sendable, Codable {
    case yes, partly, no
    var id: String { rawValue }

    var buttonTitle: String {
        switch self {
        case .yes: "Yes"
        case .partly: "Partly"
        case .no: "No"
        }
    }

    /// Short summary once answered: "Yesterday's promise · Kept".
    var summary: String {
        switch self {
        case .yes: "Kept"
        case .partly: "Partly"
        case .no: "Not kept"
        }
    }
}
