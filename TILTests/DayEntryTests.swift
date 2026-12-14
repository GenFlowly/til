import Testing
@testable import TIL

@Suite("DayEntry")
struct DayEntryTests {
    @Test func anyFieldFillsItsSection() {
        #expect(Fixtures.entry(Fixtures.today, [.helped: "Pairing"]).filledSections == [.accomplished])
        #expect(Fixtures.entry(Fixtures.today, [.cause: "energy"]).filledSections == [.fellShort])
        #expect(Fixtures.entry(Fixtures.today, [.doneWhen: "PR by 3"]).filledSections == [.tomorrow])
        #expect(Fixtures.entry(Fixtures.today, [.learnt: "v0 note"]).filledSections == [.fellShort], "migrated notes fill Fell short")
    }

    @Test func blankValuesDoNotCount() {
        let entry = Fixtures.entry(Fixtures.today, [.outcome: "  ", .intended: "\n", .action: "Ship"])
        #expect(entry.filledSections == [.tomorrow])
        #expect(!entry.isComplete)
        #expect(!entry.isEmpty)
        #expect(Fixtures.entry(Fixtures.today, [.outcome: " "]).isEmpty)
    }

    @Test func completeNeedsAllThreeSections() {
        #expect(Fixtures.complete(Fixtures.today).isComplete)
        #expect(!Fixtures.entry(Fixtures.today, [.outcome: "a", .intended: "b"]).isComplete)
    }

    @Test func aPromiseCheckAloneIsNotWriting() {
        let entry = Fixtures.entry(Fixtures.today, check: .yes)
        #expect(entry.isEmpty)
        #expect(entry.filledSections.isEmpty)
    }

    @Test func normalizedTrimsAndDropsBlanksAndUnknownCauses() {
        let entry = Fixtures.entry(Fixtures.today, [.outcome: "  keep me \n", .helped: "   ", .cause: "laziness"], check: .partly)
        let normalized = entry.normalized
        #expect(normalized.value(.outcome) == "keep me")
        #expect(!normalized.has(.helped))
        #expect(!normalized.has(.cause), "only the five causes are stored")
        #expect(normalized.promiseCheck == .partly)
        #expect(Fixtures.entry(Fixtures.today, [.cause: " skill "]).normalized.cause == .skill)
    }

    @Test func settingEmptyTextRemovesTheField() {
        var entry = Fixtures.complete(Fixtures.today)
        entry.set(.outcome, "")
        #expect(entry.filledSections == [.fellShort, .tomorrow])
        entry.remove(.cause)
        #expect(entry.filledSections == [.tomorrow])
    }

    @Test func promiseSentence() {
        let both = Fixtures.entry(Fixtures.today, [.trigger: "standup ends", .action: "open the hardest ticket first.", .doneWhen: "PR by 3pm"])
        #expect(both.promise?.sentence == "If standup ends, I will open the hardest ticket first.")
        #expect(both.promise?.doneWhenSentence == "Done when PR by 3pm.")
        #expect(Fixtures.entry(Fixtures.today, [.action: "write the test first"]).promise?.sentence == "I will write the test first.")
        #expect(Fixtures.entry(Fixtures.today, [.trigger: "lunch ends"]).promise?.sentence == "If lunch ends\u{2026}")
        #expect(Fixtures.entry(Fixtures.today, [.doneWhen: "done"]).promise == nil, "no promise without a trigger or an action")
    }

    @Test func doneWhenReadsAsOneSentence() {
        #expect(TomorrowPromise.doneWhenSentence(for: "  the PR is merged. ") == "Done when the PR is merged.", "no doubled full stop")
        #expect(TomorrowPromise.doneWhenSentence(for: "the draft is shared!") == "Done when the draft is shared.")
        #expect(TomorrowPromise.doneWhenSentence(for: "   ") == nil)
    }

    @Test func summariesForAnsweredRows() {
        let entry = Fixtures.full(Fixtures.today)
        #expect(entry.summary(of: .accomplished) == "Shipped the fix · Pairing")
        #expect(entry.summary(of: .fellShort) == "planning · Estimated 2h, took 6")
        #expect(entry.summary(of: .tomorrow) == "If standup ends, I will open the hardest ticket first.")
        #expect(Fixtures.entry(Fixtures.today, [.intended: "Ship it"]).summary(of: .fellShort) == "Ship it")
    }

    @Test func sectionAndFieldOrderIsFixed() {
        #expect(EntrySection.allCases == [.accomplished, .fellShort, .tomorrow])
        #expect(EntrySection.accomplished.next == .fellShort && EntrySection.tomorrow.next == nil)
        #expect(EntrySection.fellShort.previous == .accomplished)
        #expect(EntrySection.accomplished.textFields == [.outcome, .helped])
        #expect(EntrySection.fellShort.textFields == [.intended, .prevented])
        #expect(EntrySection.tomorrow.textFields == [.trigger, .action, .doneWhen])
        #expect(EntrySection.fellShort.fields.contains(.cause) && !EntrySection.fellShort.fields.contains(.learnt))
        #expect(EntryField.allCases.map(\.rawValue) == ["outcome", "helped", "learnt", "intended", "cause", "prevented",
                                                       "trigger", "action", "done_when"], "raw values are persisted")
    }
}
