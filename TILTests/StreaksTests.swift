import Testing
@testable import TIL

@Suite("Streaks")
struct StreaksTests {
    let today = Fixtures.today

    private func run(endingDaysAgo end: Int, length: Int) -> [DayKey] {
        (0..<length).map { today.adding(days: -(end + $0)) }
    }

    @Test func noCompleteDaysMeansNoStreak() {
        let streaks = Streaks(completeDays: [])
        #expect(streaks.current(today: today) == 0)
        #expect(streaks.longest() == 0)
    }

    @Test func openTodayDoesNotBreakTheStreak() {
        let streaks = Streaks(completeDays: Set(run(endingDaysAgo: 1, length: 12)))
        #expect(streaks.current(today: today) == 12)
    }

    @Test func completingTodayExtendsTheStreak() {
        let streaks = Streaks(completeDays: Set(run(endingDaysAgo: 0, length: 13)))
        #expect(streaks.current(today: today) == 13)
    }

    @Test func missingYesterdayResetsTheStreak() {
        let streaks = Streaks(completeDays: Set(run(endingDaysAgo: 2, length: 5)))
        #expect(streaks.current(today: today) == 0)
        #expect(streaks.longest() == 5)
    }

    @Test func todayAloneCountsAsOne() {
        #expect(Streaks(completeDays: [today]).current(today: today) == 1)
    }

    @Test func longestPicksTheBiggestRun() {
        let days = run(endingDaysAgo: 1, length: 12) + run(endingDaysAgo: 40, length: 21) + run(endingDaysAgo: 80, length: 3)
        let streaks = Streaks(completeDays: Set(days))
        #expect(streaks.longest() == 21)
        #expect(streaks.current(today: today) == 12)
    }

    @Test func runsAcrossDaylightSavingAndYearEnd() {
        let dst = (0..<10).map { Fixtures.day("2026-03-03").adding(days: $0) }
        #expect(Streaks(completeDays: Set(dst)).longest() == 10)
        let newYear = (0..<4).map { Fixtures.day("2026-12-30").adding(days: $0) }
        #expect(Streaks(completeDays: Set(newYear)).current(today: Fixtures.day("2027-01-02")) == 4)
    }

    @Test func countsCompleteDaysInAMonth() {
        let days = run(endingDaysAgo: 1, length: 12) // Nov 29 ... Dec 10
        #expect(Streaks(completeDays: Set(days)).completeCount(inMonthOf: today) == 10)
        #expect(Streaks(completeDays: Set(days)).completeCount(inMonthOf: Fixtures.day("2026-11-05")) == 2)
    }
}
