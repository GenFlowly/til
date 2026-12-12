import Testing
@testable import TIL

@Suite("DayEntry")
struct DayEntryTests {
    @Test func blankBulletsDoNotCountAsFilled() {
        let entry = Fixtures.entry(Fixtures.today, learnt: ["  ", "\n"], accomplished: ["Shipped"])
        #expect(entry.filledPrompts == [.accomplished])
        #expect(!entry.isComplete)
        #expect(!entry.isEmpty)
    }

    @Test func completeNeedsAllThree() {
        #expect(Fixtures.complete(Fixtures.today).isComplete)
        #expect(!Fixtures.entry(Fixtures.today, learnt: ["a"], accomplished: ["b"]).isComplete)
    }

    @Test func normalizedTrimsAndDropsBlanksButKeepsIDs() {
        let kept = Bullet(text: "  keep me \n")
        let entry = DayEntry(day: Fixtures.today, bullets: [.learnt: [kept, Bullet(text: "   ")], .improvement: [Bullet(text: "")]])
        let normalized = entry.normalized
        #expect(normalized.bullets(for: .learnt) == [Bullet(id: kept.id, text: "keep me")])
        #expect(normalized.bullets(for: .improvement).isEmpty)
        #expect(normalized.isEmpty == false)
    }

    @Test func settingNoBulletsClearsThePrompt() {
        var entry = Fixtures.complete(Fixtures.today)
        entry.setBullets([], for: .learnt)
        #expect(entry.filledPrompts == [.accomplished, .improvement])
    }

    @Test func promptOrderIsFixed() {
        #expect(Prompt.allCases == [.learnt, .accomplished, .improvement])
        #expect(Prompt.learnt.next == .accomplished)
        #expect(Prompt.improvement.next == nil)
        #expect(Prompt.learnt.previous == nil)
        #expect(Prompt.allCases.map(\.rawValue) == ["learnt", "accomplished", "improvement"])
    }
}
