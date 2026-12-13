import Foundation

/// Sample journals for demos and UI tests.
enum DemoData {
    enum Scenario: String, Sendable {
        /// The 12 days before today complete, plus an older 21-day run; today empty. Yesterday made a promise.
        case streak
        /// `streak`, plus today's Accomplished and Fell short answered and yesterday's promise checked.
        case partial
    }

    static let outcomes = ["Shipped the sync retry fix", "Closed two review comments", "Finished the streak logic and its tests",
                           "Shipped the calendar view", "Merged the migration"]
    static let helped = ["Pairing with Mia", "Writing the test first", "Notifications off until noon", "A walk before the hard part"]
    static let intended = ["Finish the migration", "Cover the midnight rollover case", "Review three pull requests", "Write the release notes"]
    static let causes: [Cause] = [.planning, .distraction, .planning, .energy, .dependency, .planning, .skill]
    static let prevented = ["Estimated 2h, took 6", "Waited on the API review", "Slack pulled me out twice", "Underestimated the test setup"]
    static let triggers = ["standup ends", "I open my laptop", "lunch is over", "the first meeting ends"]
    static let actions = ["open the hardest ticket first", "write the failing test before the fix", "keep email closed until noon",
                          "start the release notes"]
    static let doneWhen = ["the ticket has a PR by 3pm", "the test is red before lunch", "inbox stays closed until 12", "the draft is shared by 4pm"]
    static let checks: [PromiseCheck] = [.yes, .yes, .partly, .yes, .no, .yes, .yes]

    static func completeEntry(_ day: DayKey, seed: Int) -> DayEntry {
        var entry = DayEntry(day: day, promiseCheck: checks[seed % checks.count])
        entry.set(.outcome, outcomes[seed % outcomes.count])
        if seed % 3 != 0 { entry.set(.helped, helped[seed % helped.count]) }
        entry.set(.intended, intended[seed % intended.count])
        entry.set(.cause, causes[seed % causes.count].rawValue)
        if seed % 2 == 0 { entry.set(.prevented, prevented[seed % prevented.count]) }
        entry.set(.trigger, triggers[seed % triggers.count])
        entry.set(.action, actions[seed % actions.count])
        if seed % 4 != 1 { entry.set(.doneWhen, doneWhen[seed % doneWhen.count]) }
        return entry
    }

    @MainActor
    static func seed(_ scenario: Scenario, into journal: Journal) async throws {
        let today = journal.today
        for offset in Array(1...12) + Array(40...60) {
            _ = try await journal.store.save(completeEntry(today.adding(days: -offset), seed: offset), at: journal.clock.now())
        }
        if scenario == .partial {
            var entry = DayEntry(day: today, promiseCheck: .yes)
            entry.set(.outcome, outcomes[0])
            entry.set(.helped, helped[0])
            entry.set(.intended, intended[0])
            entry.set(.cause, Cause.planning.rawValue)
            entry.set(.prevented, prevented[0])
            _ = try await journal.store.save(entry, at: journal.clock.now())
        }
        journal.touch()
    }
}
