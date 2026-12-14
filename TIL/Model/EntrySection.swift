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
        case .accomplished: String(localized: "Accomplished")
        case .fellShort: String(localized: "Fell short")
        case .tomorrow: String(localized: "Tomorrow's promise")
        }
    }

    /// The section's name inside Today's answers card, where space is tighter: "Tomorrow" for the promise.
    var shortTitle: String {
        switch self {
        case .tomorrow: String(localized: "Tomorrow")
        default: title
        }
    }

    /// The question at the top of the step.
    var question: String {
        switch self {
        case .accomplished: String(localized: "What did you ship today?")
        case .fellShort: String(localized: "Where did it fall short?")
        case .tomorrow: String(localized: "One promise for tomorrow")
        }
    }

    /// Label of the Today row that opens the entry flow at this step.
    var addLabel: String {
        switch self {
        case .accomplished: String(localized: "Add what you shipped")
        case .fellShort: String(localized: "Add where it fell short")
        case .tomorrow: String(localized: "Add tomorrow's promise")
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
        case .outcome: String(localized: "Outcome")
        case .helped: String(localized: "What helped")
        case .learnt: String(localized: "Learnt")
        case .intended: String(localized: "Intended")
        case .cause: String(localized: "Cause")
        case .prevented: String(localized: "What prevented it")
        case .trigger: String(localized: "If", comment: "Label of the promise's trigger: If [standup ends]")
        case .action: String(localized: "Then I will", comment: "Label of the promise's action: Then I will [open the hardest ticket first]")
        case .doneWhen: String(localized: "Done when", comment: "Label of the promise's result: Done when [the ticket has a PR by 3pm]")
        }
    }

    var placeholder: String {
        switch self {
        case .outcome: String(localized: "A concrete outcome. One line is enough")
        case .helped: String(localized: "The action that helped")
        case .learnt: ""
        case .intended: String(localized: "What you meant to do")
        case .cause: ""
        case .prevented: String(localized: "What got in the way, specifically")
        case .trigger: String(localized: "a trigger", comment: "Placeholder after \"If\"; lowercase, mid-sentence")
        case .action: String(localized: "a specific action", comment: "Placeholder after \"then I will\"; lowercase, mid-sentence")
        case .doneWhen: String(localized: "a measurable result", comment: "Placeholder after \"Done when\"; lowercase, mid-sentence")
        }
    }
}

/// Why a day fell short. Process, not self.
enum Cause: String, CaseIterable, Identifiable, Sendable, Codable {
    case planning, distraction, energy, skill, dependency
    var id: String { rawValue }

    var title: String {
        switch self {
        case .planning: String(localized: "planning", comment: "Cause chip; lowercase in English")
        case .distraction: String(localized: "distraction", comment: "Cause chip; lowercase in English")
        case .energy: String(localized: "energy", comment: "Cause chip; lowercase in English")
        case .skill: String(localized: "skill", comment: "Cause chip; lowercase in English")
        case .dependency: String(localized: "dependency", comment: "Cause chip; lowercase in English")
        }
    }
}

/// The answer to "Did it happen?" about yesterday's promise, stored on the day it was asked.
enum PromiseCheck: String, CaseIterable, Identifiable, Sendable, Codable {
    case yes, partly, no
    var id: String { rawValue }

    var buttonTitle: String {
        switch self {
        case .yes: String(localized: "Yes", comment: "Answer to \"Did it happen?\"")
        case .partly: String(localized: "Partly", comment: "Answer to \"Did it happen?\", and how yesterday's promise went")
        case .no: String(localized: "No", comment: "Answer to \"Did it happen?\"")
        }
    }

    /// Short summary once answered: "Yesterday's promise · Kept".
    var summary: String {
        switch self {
        case .yes: String(localized: "Kept", comment: "How yesterday's promise went")
        case .partly: String(localized: "Partly", comment: "Answer to \"Did it happen?\", and how yesterday's promise went")
        case .no: String(localized: "Not kept", comment: "How yesterday's promise went")
        }
    }
}
