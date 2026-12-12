import Foundation
import Testing
@testable import TIL

@Suite("Entry editor")
@MainActor
struct EntryEditorViewModelTests {
    private func model(_ entry: DayEntry = DayEntry(day: Fixtures.today), focus: Prompt? = nil) -> EntryEditorViewModel {
        EntryEditorViewModel(entry: entry, focusing: focus)
    }

    private func texts(_ m: EntryEditorViewModel, _ p: Prompt) -> [String] { m.lines(for: p).map(\.text) }

    @Test func everyPromptStartsWithOneEmptyLine() {
        let m = model()
        for p in Prompt.allCases { #expect(texts(m, p) == [""]) }
        #expect(m.focus == nil)
        #expect(!m.isDirty)
        #expect(m.filledPrompts.isEmpty)
    }

    @Test func focusingAnEmptyPromptUsesItsLine() {
        let m = model(focus: .accomplished)
        #expect(m.focus == .init(prompt: .accomplished, line: m.lines(for: .accomplished)[0].id))
        #expect(m.lines(for: .accomplished).count == 1)
    }

    @Test func focusingAFilledPromptAddsAFreshLine() {
        let m = model(Fixtures.entry(Fixtures.today, learnt: ["one"]), focus: .learnt)
        #expect(texts(m, .learnt) == ["one", ""])
        #expect(m.focus?.line == m.lines(for: .learnt)[1].id)
        #expect(!m.isDirty, "an empty line is not a change")
    }

    @Test func returnAddsABulletAfterTheCurrentOne() {
        let m = model(focus: .learnt)
        let first = m.lines(for: .learnt)[0].id
        m.setText("First", line: first, in: .learnt)
        m.returnPressed(line: first, in: .learnt)
        #expect(texts(m, .learnt) == ["First", ""])
        #expect(m.focus == .init(prompt: .learnt, line: m.lines(for: .learnt)[1].id))
    }

    @Test func returnInTheMiddleInsertsBelow() {
        let m = model(Fixtures.entry(Fixtures.today, learnt: ["a", "c"]))
        let a = m.lines(for: .learnt)[0].id
        m.returnPressed(line: a, in: .learnt)
        let inserted = m.lines(for: .learnt)[1].id
        m.setText("b", line: inserted, in: .learnt)
        #expect(texts(m, .learnt) == ["a", "b", "c"])
    }

    @Test func returnOnAnEmptyBulletMovesToTheNextPrompt() {
        let m = model(focus: .learnt)
        let first = m.lines(for: .learnt)[0].id
        m.setText("one", line: first, in: .learnt)
        m.returnPressed(line: first, in: .learnt)
        let blank = m.lines(for: .learnt)[1].id
        m.returnPressed(line: blank, in: .learnt)
        #expect(texts(m, .learnt) == ["one"])
        #expect(m.focus?.prompt == .accomplished)
    }

    @Test func returnOnTheLastEmptyPromptFinishesEditing() {
        let m = model(focus: .improvement)
        m.returnPressed(line: m.lines(for: .improvement)[0].id, in: .improvement)
        #expect(m.focus == nil)
    }

    @Test func pastingSeveralLinesMakesSeveralBullets() {
        let m = model(focus: .learnt)
        m.setText("alpha\nbeta\n\ngamma", line: m.lines(for: .learnt)[0].id, in: .learnt)
        #expect(texts(m, .learnt) == ["alpha", "beta", "gamma"])
        #expect(m.focus?.line == m.lines(for: .learnt)[2].id)
        m.setText("gamma\n", line: m.lines(for: .learnt)[2].id, in: .learnt)
        #expect(texts(m, .learnt) == ["alpha", "beta", "gamma", ""])
        #expect(m.focus?.line == m.lines(for: .learnt)[3].id)
    }

    @Test func backspaceOnAnEmptyBulletRemovesIt() {
        let m = model(Fixtures.entry(Fixtures.today, learnt: ["a", "b"]), focus: .learnt)
        let blank = m.lines(for: .learnt)[2].id
        m.backspaceOnEmpty(line: blank, in: .learnt)
        #expect(texts(m, .learnt) == ["a", "b"])
        #expect(m.focus == .init(prompt: .learnt, line: m.lines(for: .learnt)[1].id))
    }

    @Test func backspaceOnTheFirstEmptyBulletFocusesTheOneBelow() {
        let m = model(Fixtures.entry(Fixtures.today, learnt: ["a"]))
        let first = m.lines(for: .learnt)[0].id
        m.setText("", line: first, in: .learnt)
        m.backspaceOnEmpty(line: first, in: .learnt)
        #expect(texts(m, .learnt) == [""], "the last line of a prompt is never removed")
    }

    @Test func backspaceOnALonelyEmptyLineJumpsToThePreviousPrompt() {
        let m = model(Fixtures.entry(Fixtures.today, learnt: ["a"]), focus: .accomplished)
        m.backspaceOnEmpty(line: m.lines(for: .accomplished)[0].id, in: .accomplished)
        #expect(m.focus == .init(prompt: .learnt, line: m.lines(for: .learnt)[0].id), "cursor goes to the end of the bullet above")
        #expect(texts(m, .learnt) == ["a"])
        #expect(texts(m, .accomplished) == [""])
    }

    @Test func nextWalksThePromptsThenFinishes() {
        let m = model(focus: .learnt)
        #expect(m.actionTitle == "Next")
        m.advance()
        #expect(m.focus?.prompt == .accomplished)
        m.advance()
        #expect(m.focus?.prompt == .improvement)
        #expect(m.actionTitle == "Done")
        m.advance()
        #expect(m.focus == nil)
    }

    @Test func leavingAPromptPrunesItsEmptyLines() {
        let m = model(Fixtures.entry(Fixtures.today, learnt: ["a"]), focus: .learnt)
        #expect(texts(m, .learnt) == ["a", ""])
        m.moveFocus(to: .improvement)
        #expect(texts(m, .learnt) == ["a"])
        let line = m.lines(for: .accomplished)[0].id
        m.didFocus(line: line, in: .accomplished)
        #expect(texts(m, .improvement) == [""])
        #expect(m.lines(for: .improvement).count == 1)
    }

    @Test func dirtyTracksRealChangesOnly() {
        let m = model(Fixtures.entry(Fixtures.today, learnt: ["a"]))
        let line = m.lines(for: .learnt)[0].id
        m.setText("a ", line: line, in: .learnt)
        #expect(!m.isDirty, "trailing spaces are trimmed on save")
        m.setText("b", line: line, in: .learnt)
        #expect(m.isDirty)
        m.setText("a", line: line, in: .learnt)
        #expect(!m.isDirty)
    }

    @Test func makeEntryKeepsIDsAndDropsBlanks() {
        let original = Fixtures.entry(Fixtures.today, learnt: ["keep"])
        let m = model(original, focus: .learnt)
        m.setText("  new one ", line: m.lines(for: .learnt)[1].id, in: .learnt)
        let made = m.makeEntry()
        #expect(made.bullets(for: .learnt).map(\.text) == ["keep", "new one"])
        #expect(made.bullets(for: .learnt)[0].id == original.bullets(for: .learnt)[0].id)
        #expect(made.filledPrompts == [.learnt])
    }

    @Test func dotsAndAddRows() {
        let m = model(Fixtures.entry(Fixtures.today, learnt: ["a"]))
        #expect(!m.showsDot(m.lines(for: .accomplished)[0], in: .accomplished))
        #expect(m.showsDot(m.lines(for: .learnt)[0], in: .learnt))
        #expect(m.showsAddRow(.learnt))
        #expect(!m.showsAddRow(.accomplished))
        m.moveFocus(to: .learnt)
        #expect(!m.showsAddRow(.learnt), "no Add row under the prompt being typed in")
    }

    @Test func unknownLineIDsAreIgnored() {
        let m = model()
        m.setText("x", line: UUID(), in: .learnt)
        m.returnPressed(line: UUID(), in: .learnt)
        m.backspaceOnEmpty(line: UUID(), in: .learnt)
        #expect(texts(m, .learnt) == [""])
    }
}
