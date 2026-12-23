import Foundation
import Testing
@testable import TIL

/// The Today tab: the last seven days, the one next action, and the written answers.
@Suite("Today")
@MainActor
struct TodayViewModelTests {
    private func today(_ journal: Journal) async -> DayViewModel {
        let model = DayViewModel(journal: journal)
        await model.load()
        return model
    }

    private func seeded(_ scenario: DemoData.Scenario? = nil, clock: TestClock = TestClock(Fixtures.now)) async throws -> (DayViewModel, Journal) {
        let journal = try Fixtures.journal(clock: clock)
        if let scenario { try await DemoData.seed(scenario, into: journal) }
        return (await today(journal), journal)
    }

    /// Writes one answer in each section through the model, as Today's editors do.
    private func writeAllThree(_ model: DayViewModel) async {
        await model.update(.outcome, text: "Shipped the fix")
        await model.setCause(.planning)
        await model.updatePromise(trigger: "standup ends", action: "open the hardest ticket first")
    }

    // MARK: Week

    @Test func weekIsTheSevenDaysEndingTodayOldestFirst() async throws {
        let (model, _) = try await seeded(.streak)
        #expect(model.week.map(\.day) == (5...11).map { DayKey(year: 2026, month: 12, day: $0) })
        #expect(model.week.map(\.state) == Array(repeating: .complete, count: 6) + [.open])
        #expect(model.weekSummary == "6 of 7 complete")
    }

    @Test func aMissedDayIsARingNotAReset() async throws {
        let journal = try Fixtures.journal()
        for day in ["2026-12-06", "2026-12-07", "2026-12-09", "2026-12-10"] {
            _ = try await journal.store.save(Fixtures.complete(Fixtures.day(day)), at: Fixtures.now)
        }
        _ = try await journal.store.save(Fixtures.entry(Fixtures.day("2026-12-08"), [.outcome: "only one section"]), at: Fixtures.now)
        let model = await today(journal)
        #expect(model.week.map(\.state) == [.missed, .complete, .complete, .partial(sections: 1), .complete, .complete, .open],
                "an empty past day is missed, a partly written one is partial; the days around them stay complete")
        #expect(model.weekSummary == "4 of 7 complete, 1 partly written")
    }

    /// A past day with two of three sections showed the same hollow ring as an empty day, so a week with only a partly
    /// written day read "0 of 7 complete" and looked untouched. A complete day seven days back is outside the week.
    @Test func aPartlyWrittenDayIsNotShownAsMissed() async throws {
        let journal = try Fixtures.journal()
        _ = try await journal.store.save(Fixtures.complete(Fixtures.day("2026-12-04")), at: Fixtures.now)
        _ = try await journal.store.save(Fixtures.entry(Fixtures.day("2026-12-06"), [.outcome: "o", .action: "a"]), at: Fixtures.now)
        let model = await today(journal)
        #expect(model.week.first?.day == Fixtures.day("2026-12-05"))
        #expect(model.week.map(\.state) == [.missed, .partial(sections: 2), .missed, .missed, .missed, .missed, .open])
        #expect(model.weekSummary == "0 of 7 complete, 1 partly written")
    }

    @Test func todayFillsInWhenItsThirdSectionIsWritten() async throws {
        let (model, _) = try await seeded()
        #expect(model.weekSummary == "0 of 7 complete")
        #expect(model.week.last?.state == .open)
        await model.update(.outcome, text: "Shipped the fix")
        await model.setCause(.planning)
        #expect(model.week.last?.state == .open, "two of three sections is still open")
        await model.updatePromise(trigger: "", action: "write the test first")
        #expect(model.week.last?.state == .complete)
        #expect(model.weekSummary == "1 of 7 complete")
    }

    @Test func weekMovesOnAtMidnight() async throws {
        let clock = TestClock(Fixtures.now)
        let (model, _) = try await seeded(.streak, clock: clock)
        clock.date = ISO8601DateFormatter().date(from: "2026-12-12T00:05:00-08:00")!
        await model.load()
        #expect(model.week.first?.day == Fixtures.day("2026-12-06"))
        #expect(model.week.last?.day == Fixtures.day("2026-12-12"))
        #expect(model.week.map(\.state) == Array(repeating: .complete, count: 5) + [.missed, .open],
                "yesterday was left empty, so it shows as missed")
    }

    // MARK: Next action

    @Test func beforeWritingTheRowFollowsThePromiseCheckAndTheTimebox() async throws {
        let (model, _) = try await seeded(.streak)
        #expect(model.writePrompt(timeboxMinutes: 5) == .init(title: "Then write today", detail: "Three questions, about five minutes", start: .accomplished))
        #expect(model.writePrompt(timeboxMinutes: 3)?.detail == "Three questions, about three minutes")
        #expect(model.writePrompt(timeboxMinutes: 10)?.detail == "Three questions, about ten minutes")
        #expect(model.writePrompt(timeboxMinutes: 0)?.detail == "Three questions", "no time promised when the timebox is off")
        await model.answerPromise(.no)
        #expect(model.writePrompt(timeboxMinutes: 5)?.title == "Write today", "once the check is answered there is nothing to follow")
    }

    @Test func withoutAPromiseTheRowJustSaysWriteToday() async throws {
        let (model, _) = try await seeded()
        #expect(!model.asksPromiseCheck)
        #expect(model.writePrompt(timeboxMinutes: 5)?.title == "Write today")
    }

    @Test func partlyWrittenSaysWhatIsLeftAndStartsAtTheFirstGap() async throws {
        let (partial, _) = try await seeded(.partial)
        #expect(partial.writePrompt(timeboxMinutes: 5) == .init(title: "Finish today", detail: "One question left", start: .tomorrow))

        let (model, _) = try await seeded()
        await model.updatePromise(trigger: "", action: "write the test first")
        #expect(model.writePrompt(timeboxMinutes: 5) == .init(title: "Finish today", detail: "Two questions left", start: .accomplished),
                "the first unwritten section, not the one after the last written")
    }

    @Test func noNextActionWhenCompleteOrAwayFromTheTodayTab() async throws {
        let (model, journal) = try await seeded()
        await writeAllThree(model)
        #expect(model.entry.isComplete)
        #expect(model.writePrompt(timeboxMinutes: 5) == nil)

        _ = try await journal.store.save(Fixtures.entry(Fixtures.day("2026-12-10"), [.outcome: "o"]), at: Fixtures.now)
        let past = DayViewModel(journal: journal, day: Fixtures.day("2026-12-10"))
        await past.load()
        #expect(past.writePrompt(timeboxMinutes: 5) == nil, "past days are never filled in")

        let fresh = try Fixtures.journal()
        let fromCalendar = DayViewModel(journal: fresh, day: Fixtures.today)
        await fromCalendar.load()
        #expect(fromCalendar.writePrompt(timeboxMinutes: 5) == nil, "today from the calendar keeps its Add rows instead")
        #expect(EntrySection.allCases.allSatisfy(fromCalendar.showsAddRow))
    }

    // MARK: Answered check

    @Test func theCheckCollapsesToItsAnswerOnlyWhenThereWasAPromise() async throws {
        let (model, _) = try await seeded(.streak)
        #expect(model.answeredPromiseCheck == nil)
        await model.answerPromise(.partly)
        #expect(model.answeredPromiseCheck == .partly)
        #expect(PromiseCheck.partly.summary == "Partly")

        let (noPromise, _) = try await seeded()
        await noPromise.answerPromise(.yes)
        #expect(noPromise.answeredPromiseCheck == nil, "nothing was promised yesterday")
    }

    // MARK: Answers

    @Test func onlyWrittenSectionsAreShownWithAFootnote() async throws {
        let (empty, _) = try await seeded(.streak)
        #expect(empty.writtenSections.isEmpty)
        #expect(empty.todayFootnote == nil)

        let (model, _) = try await seeded(.partial)
        #expect(model.writtenSections == [.accomplished, .fellShort])
        #expect(model.todayFootnote == "Tap a line to change it.")
        await model.updatePromise(trigger: "lunch ends", action: "write the release notes")
        #expect(model.writtenSections == [.accomplished, .fellShort, .tomorrow])
        #expect(model.todayFootnote == "Noted. Tap a line to change it.")
    }

    @Test func removingASectionsLastAnswerBringsTheWriteRowBack() async throws {
        let (model, _) = try await seeded(.partial)
        await model.delete(.field(.intended))
        await model.delete(.field(.cause))
        #expect(model.writtenSections == [.accomplished, .fellShort], "one answer left in Fell short")
        await model.delete(.field(.prevented))
        #expect(model.writtenSections == [.accomplished])
        #expect(model.writePrompt(timeboxMinutes: 5) == .init(title: "Finish today", detail: "Two questions left", start: .fellShort))
        await model.undoLastDelete()
        #expect(model.writtenSections == [.accomplished, .fellShort])
        #expect(model.writePrompt(timeboxMinutes: 5)?.detail == "One question left")
    }

    @Test func doneWhenReadsAsASentenceOnToday() async throws {
        let (model, _) = try await seeded()
        await model.update(.outcome, text: "Shipped the fix")
        await model.update(.doneWhen, text: "the ticket has a PR by 3pm.")
        let tomorrow = model.rows(in: .tomorrow)
        #expect(tomorrow.map(\.label) == ["Done when"])
        #expect(tomorrow[0].value == "the ticket has a PR by 3pm.", "VoiceOver and editing keep the answer as written")
        #expect(model.todayText(for: tomorrow[0]) == "Done when the ticket has a PR by 3pm.")
        let outcome = model.rows(in: .accomplished)[0]
        #expect(model.todayText(for: outcome) == "Shipped the fix")
    }
}
