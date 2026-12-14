import Foundation
import Testing
@testable import TIL

@Suite("Entry flow")
@MainActor
struct EntryFlowViewModelTests {
    private func model(seed: DemoData.Scenario? = nil, start: EntrySection = .accomplished, clock: TestClock = TestClock(Fixtures.now)) async throws -> (EntryFlowViewModel, Journal) {
        let journal = try Fixtures.journal(clock: clock)
        if let seed { try await DemoData.seed(seed, into: journal) }
        let model = EntryFlowViewModel(journal: journal, day: Fixtures.today, start: start)
        await model.load()
        return (model, journal)
    }

    @Test func startsInTheFirstFieldWithNoPromiseOnAFirstDay() async throws {
        let (model, _) = try await model()
        #expect(model.stage == .step(.accomplished))
        #expect(model.focus == .outcome)
        #expect(model.stepLabel == "1 of 3")
        #expect(model.actionTitle == "Next")
        #expect(model.eyebrow == "Today")
        #expect(!model.asksPromiseCheck)
        #expect(model.dayNumber == 1)
        #expect(model.answeredLines.isEmpty)
    }

    @Test func asksAboutYesterdaysPromiseOnceThenCollapsesIt() async throws {
        let (model, journal) = try await model(seed: .streak)
        #expect(model.dayNumber == 13, "12-day streak, so today is day 13")
        #expect(model.asksPromiseCheck)
        #expect(model.yesterdaysPromise != nil)
        model.answerPromise(.partly)
        #expect(!model.asksPromiseCheck)
        #expect(model.answeredLines.map(\.text) == ["Yesterday\u{2019}s promise · Partly"])
        await model.save()
        #expect(try await journal.entry(for: Fixtures.today).promiseCheck == .partly)
    }

    @Test func returnMovesThroughFieldsThenSteps() async throws {
        let (model, journal) = try await model()
        model.set(.outcome, "Shipped the fix")
        await model.submit(from: .outcome)
        #expect(model.focus == .helped)
        #expect(model.stage == .step(.accomplished))
        model.set(.helped, "Pairing")
        await model.submit(from: .helped)
        #expect(model.stage == .step(.fellShort))
        #expect(model.focus == .intended)
        #expect(try await journal.entry(for: Fixtures.today).value(.outcome) == "Shipped the fix", "each step change saves")
        #expect(model.answeredLines.map(\.text) == ["Shipped the fix · Pairing"])
        model.toggleCause(.energy)
        #expect(model.draft.cause == .energy)
        model.toggleCause(.energy)
        #expect(model.draft.cause == nil, "tapping the chosen cause again clears it")
        model.toggleCause(.planning)
        await model.advance()
        #expect(model.stage == .step(.tomorrow))
        #expect(model.actionTitle == "Done")
        #expect(model.eyebrow == "Tomorrow")
        #expect(model.focus == .trigger)
        model.set(.trigger, "standup ends")
        await model.submit(from: .trigger)
        #expect(model.focus == .action)
        model.set(.action, "open the hardest ticket first")
        await model.submit(from: .action)
        #expect(model.focus == .doneWhen)
        model.set(.doneWhen, "PR by 3pm")
        await model.submit(from: .doneWhen)
        #expect(model.stage == .saved)
        let saved = try await journal.entry(for: Fixtures.today)
        #expect(saved.isComplete)
        #expect(saved.promise?.sentence == "If standup ends, I will open the hardest ticket first.")
        #expect(model.savedDetail == "Day 1 kept. Under a minute.")
    }

    @Test func startsAtTheRequestedStepWithEarlierAnswersShown() async throws {
        let journal = try Fixtures.journal()
        try await DemoData.seed(.partial, into: journal)
        let model = EntryFlowViewModel(journal: journal, day: Fixtures.today, start: .tomorrow)
        await model.load()
        #expect(model.stage == .step(.tomorrow))
        #expect(model.focus == .trigger)
        #expect(model.answeredLines.map(\.text) == ["Shipped the sync retry fix · Pairing with Mia", "planning · Estimated 2h, took 6"])
    }

    @Test func savingWithNothingChangedWritesNothing() async throws {
        let (model, journal) = try await model()
        await model.save()
        #expect(journal.revision == 0)
        model.set(.outcome, "Something")
        await model.save()
        #expect(journal.revision == 1)
        await model.save()
        #expect(journal.revision == 1)
    }

    @Test func savedSummaryForAPartialDay() async throws {
        let (model, _) = try await model(start: .tomorrow)
        model.set(.action, "write the test first")
        await model.finish()
        #expect(model.savedDetail == "1 of 3 today. Add the rest any time.")
        #expect(model.saved.promise?.sentence == "I will write the test first.")
    }

    @Test func durationIsSpelledOut() async throws {
        let clock = TestClock(Fixtures.now)
        let (model, _) = try await model(clock: clock)
        model.set(.outcome, "o")
        clock.date = Fixtures.now.addingTimeInterval(4 * 60 + 20)
        await model.finish()
        #expect(model.durationText == "Four minutes")
    }

    @Test func timerCountsDownAndNeverGoesNegative() async throws {
        let (model, _) = try await model()
        #expect(model.timer(at: Fixtures.now, minutes: 0) == nil, "off")
        #expect(model.timer(at: Fixtures.now, minutes: 5)?.text == "5:00")
        #expect(model.timer(at: Fixtures.now.addingTimeInterval(61), minutes: 5)?.text == "3:59")
        #expect(model.timer(at: Fixtures.now.addingTimeInterval(900), minutes: 3)?.text == "0:00")
        #expect(model.timer(at: Fixtures.now.addingTimeInterval(900), minutes: 3)?.progress == 1)
    }
}

@Suite("Day view")
@MainActor
struct DayViewModelTests {
    private func pastDay() async throws -> (DayViewModel, Journal) {
        let journal = try Fixtures.journal()
        _ = try await journal.store.save(Fixtures.full(Fixtures.day("2026-12-10")), at: Fixtures.now)
        let model = DayViewModel(journal: journal, day: Fixtures.day("2026-12-10"))
        await model.load()
        return (model, journal)
    }

    @Test func rowsFollowTheTemplateWithOnePromiseRow() async throws {
        let (model, _) = try await pastDay()
        #expect(model.title == "Thursday, Dec 10")
        #expect(model.rows(in: .accomplished).map(\.label) == ["Outcome", "What helped"])
        #expect(model.rows(in: .fellShort).map(\.label) == ["Intended", "Cause", "What prevented it"])
        #expect(model.rows(in: .fellShort)[1].cause == .planning)
        let tomorrow = model.rows(in: .tomorrow)
        #expect(tomorrow.map(\.label) == ["If \u{2026} then", "Done when"])
        #expect(tomorrow[0].value == "If standup ends, I will open the hardest ticket first.")
        #expect(!model.canAdd)
        #expect(EntrySection.allCases.allSatisfy { !model.showsAddRow($0) }, "past days never offer Add")
        #expect(!model.asksPromiseCheck)
    }

    @Test func deleteThenUndo() async throws {
        let (model, journal) = try await pastDay()
        await model.delete(.field(.helped))
        #expect(model.rows(in: .accomplished).map(\.label) == ["Outcome"])
        #expect(model.undo?.message == "Removed \u{201C}What helped\u{201D}")
        #expect(!(try await journal.entry(for: Fixtures.day("2026-12-10")).has(.helped)))
        await model.undoLastDelete()
        #expect(model.undo == nil)
        #expect(model.rows(in: .accomplished).map(\.label) == ["Outcome", "What helped"])
        #expect(try await journal.entry(for: Fixtures.day("2026-12-10")).has(.helped))
    }

    @Test func deletingThePromiseRowRemovesTriggerAndAction() async throws {
        let (model, _) = try await pastDay()
        await model.delete(.promise)
        #expect(model.rows(in: .tomorrow).map(\.label) == ["Done when"])
        #expect(model.undo?.message == "Removed \u{201C}If \u{2026} then\u{201D}")
        await model.delete(.field(.doneWhen))
        #expect(model.rows(in: .tomorrow).isEmpty)
        #expect(model.entry.filledSections == [.accomplished, .fellShort])
    }

    @Test func editsSaveAndClearingDeletes() async throws {
        let (model, journal) = try await pastDay()
        await model.update(.outcome, text: "  Shipped the fix and the tests ")
        #expect(try await journal.entry(for: model.day).value(.outcome) == "Shipped the fix and the tests")
        await model.update(.prevented, text: "   ")
        #expect(!model.entry.has(.prevented))
        #expect(model.undo?.message == "Removed \u{201C}What prevented it\u{201D}")
        await model.setCause(.skill)
        #expect(model.entry.cause == .skill)
        await model.updatePromise(trigger: "lunch ends", action: "write the test first")
        #expect(model.rows(in: .tomorrow).first?.value == "If lunch ends, I will write the test first.")
        #expect(model.editText(for: .field(.outcome)) == "Shipped the fix and the tests")
    }

    @Test func pastDaysCanNotGainAnswers() async throws {
        let journal = try Fixtures.journal()
        _ = try await journal.store.save(Fixtures.entry(Fixtures.day("2026-12-10"), [.outcome: "o"]), at: Fixtures.now)
        let model = DayViewModel(journal: journal, day: Fixtures.day("2026-12-10"))
        await model.load()
        await model.update(.helped, text: "Backfilled")
        #expect(!model.entry.has(.helped))
        #expect(model.errorMessage == "Past days can be corrected, not filled in.")
    }

    @Test func aMissedDayIsShownAsMissed() async throws {
        let journal = try Fixtures.journal()
        let model = DayViewModel(journal: journal, day: Fixtures.day("2026-12-09"))
        await model.load()
        #expect(model.isMissedDay)
    }

    /// Add rows are what today shows when opened from the calendar; the Today tab uses one Write row instead.
    @Test func todayAsksThePromiseAndKnowsWhatIsStillUnasked() async throws {
        let journal = try Fixtures.journal()
        try await DemoData.seed(.streak, into: journal)
        let model = DayViewModel(journal: journal)
        await model.load()
        #expect(model.title == "Today")
        #expect(model.dateLine == "Friday, December 11")
        #expect(model.weekSummary == "6 of 7 complete")
        #expect(!model.isMissedDay)
        #expect(model.asksPromiseCheck)
        #expect(model.answeredPromiseCheck == nil)
        #expect(EntrySection.allCases.allSatisfy(model.showsAddRow))
        #expect(model.addLabel(.accomplished) == "Add what you shipped")
        await model.answerPromise(.yes)
        #expect(!model.asksPromiseCheck)
        #expect(model.answeredPromiseCheck == .yes)
        await model.update(.outcome, text: "Shipped")
        #expect(model.addLabel(.accomplished) == "Add more", "What helped is still unasked")
        await model.update(.helped, text: "Pairing")
        #expect(!model.showsAddRow(.accomplished))
    }

    @Test func todayFollowsTheClockAcrossMidnight() async throws {
        let clock = TestClock(Fixtures.now)
        let journal = try Fixtures.journal(clock: clock)
        let model = DayViewModel(journal: journal)
        await model.load()
        #expect(model.day == Fixtures.today)
        clock.date = ISO8601DateFormatter().date(from: "2026-12-12T00:05:00-08:00")!
        await model.load()
        #expect(model.day == Fixtures.day("2026-12-12"))
    }

    @Test func reportsStoreFailures() async throws {
        let model = DayViewModel(journal: try Fixtures.journal(store: BrokenStore()))
        await model.load()
        #expect(model.errorMessage != nil)
    }
}

@Suite("Calendar")
@MainActor
struct CalendarViewModelTests {
    @Test func monthsNewestFirstBackToTheFirstEntry() async throws {
        let journal = try Fixtures.journal()
        try await DemoData.seed(.partial, into: journal)
        let model = CalendarViewModel(journal: journal)
        await model.load()
        #expect(model.months.map(\.title) == ["December", "November", "October"], "the 21-day run starts in October")
        let december = model.months[0]
        #expect(december.cells.count == 31)
        #expect(december.cells.first { $0.isToday }?.day == Fixtures.today)
        #expect(december.cells.filter(\.isFuture).count == 20)
        #expect(december.cells.first { $0.day.day == 10 }?.filled.count == 3)
        #expect(december.cells.first { $0.isToday }?.filled == [.accomplished, .fellShort])
        #expect(model.streakLine == "12-day streak · longest 21")
    }

    @Test func patternStripForTheCurrentMonth() async throws {
        let journal = try Fixtures.journal()
        try await DemoData.seed(.partial, into: journal)
        let model = CalendarViewModel(journal: journal)
        await model.load()
        let patterns = model.patterns
        #expect(patterns.map(\.label)[0] == "Days complete")
        #expect(patterns[0].value == "10" && patterns[0].of == "/ 11")
        #expect(patterns[1].label == "Promises kept")
        #expect(patterns[1].of == "/ 11")
        #expect(Int(patterns[1].value)! == model.stats.promisesKept)
        #expect(patterns[2].value == "planning")
        #expect(patterns[2].label.hasPrefix("Blocker · "))
    }

    @Test func anEmptyJournalShowsOnlyThisMonth() async throws {
        let model = CalendarViewModel(journal: try Fixtures.journal())
        await model.load()
        #expect(model.months.map(\.title) == ["December"])
        #expect(model.streakLine == "Complete a day to start a streak")
        #expect(model.patterns[1].value == "\u{2014}")
        #expect(model.patterns[2].label == "No blocker yet")
    }

    @Test func earlierYearsAreNamed() async throws {
        let journal = try Fixtures.journal()
        _ = try await journal.store.save(Fixtures.complete(Fixtures.day("2025-11-20")), at: Fixtures.now)
        let model = CalendarViewModel(journal: journal)
        await model.load()
        #expect(model.months.count == 14)
        #expect(model.months.last?.title == "November 2025")
        #expect(model.streakLine == "Longest streak 1 day")
    }
}
