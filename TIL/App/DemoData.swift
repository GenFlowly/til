import Foundation

/// Sample journals for demos and UI tests.
enum DemoData {
    enum Scenario: String, Sendable {
        /// The 12 days before today complete, plus an older 21-day run; today empty.
        case streak
        /// `streak`, plus today's learnt and accomplished prompts filled.
        case partial
    }

    static let learnt = [
        "@Query refreshes the view on its own",
        "Previews need the model container",
        "Actor isolation errors come from the closure, not the call site",
        "Marking the closure @MainActor fixed all four warnings",
    ]
    static let accomplished = ["Shipped the calendar view", "Closed two review comments", "Finished the streak logic and its tests"]
    static let improvement = ["Start with the hardest task before opening email", "Write the test before the fix"]

    static func completeEntry(_ day: DayKey, seed: Int) -> DayEntry {
        var entry = DayEntry(day: day)
        entry.setBullets([Bullet(text: learnt[seed % learnt.count]), Bullet(text: learnt[(seed + 1) % learnt.count])], for: .learnt)
        entry.setBullets([Bullet(text: accomplished[seed % accomplished.count])], for: .accomplished)
        entry.setBullets([Bullet(text: improvement[seed % improvement.count])], for: .improvement)
        return entry
    }

    @MainActor
    static func seed(_ scenario: Scenario, into journal: Journal) async throws {
        let today = journal.today
        for offset in 1...12 {
            _ = try await journal.store.save(completeEntry(today.adding(days: -offset), seed: offset), at: journal.clock.now())
        }
        for offset in 40...60 {
            _ = try await journal.store.save(completeEntry(today.adding(days: -offset), seed: offset), at: journal.clock.now())
        }
        if scenario == .partial {
            var entry = DayEntry(day: today)
            entry.setBullets([Bullet(text: learnt[0]), Bullet(text: learnt[1])], for: .learnt)
            entry.setBullets([Bullet(text: accomplished[0]), Bullet(text: accomplished[1])], for: .accomplished)
            _ = try await journal.store.save(entry, at: journal.clock.now())
        }
        journal.touch()
    }
}
