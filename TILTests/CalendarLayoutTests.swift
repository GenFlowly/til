import Foundation
import Testing
@testable import TIL

@Suite("Calendar layout and formatting")
struct CalendarLayoutTests {
    @Test func december2026StartsOnTuesday() {
        let grid = MonthGrid(containing: Fixtures.day("2026-12-19"), firstWeekday: 1)
        #expect(grid.leadingBlanks == 2)
        #expect(grid.weeks.count == 5)
        #expect(grid.weeks.allSatisfy { $0.count == 7 })
        #expect(grid.weeks[0][2] == Fixtures.day("2026-12-01"))
        #expect(grid.weeks.flatMap { $0 }.compactMap { $0 }.count == 31)
        #expect(grid.weeks[4][4] == Fixtures.day("2026-12-31"))
        #expect(grid.weeks[4][5] == nil)
    }

    @Test func mondayFirstShiftsTheGrid() {
        #expect(MonthGrid(containing: Fixtures.day("2026-12-01"), firstWeekday: 2).leadingBlanks == 1)
    }

    @Test func februaryStartingOnSundayFitsFourRows() {
        let grid = MonthGrid(containing: Fixtures.day("2026-02-14"), firstWeekday: 1)
        #expect(grid.leadingBlanks == 0)
        #expect(grid.weeks.count == 4)
    }

    @Test func weekContainingAFriday() {
        let sunday = WeekLayout.days(containing: Fixtures.today, firstWeekday: 1)
        #expect(sunday.first == Fixtures.day("2026-12-06"))
        #expect(sunday.last == Fixtures.day("2026-12-12"))
        let monday = WeekLayout.days(containing: Fixtures.today, firstWeekday: 2)
        #expect(monday.first == Fixtures.day("2026-12-07"))
        #expect(monday.last == Fixtures.day("2026-12-13"))
        let fromSunday = WeekLayout.days(containing: Fixtures.day("2026-12-06"), firstWeekday: 2)
        #expect(fromSunday.first == Fixtures.day("2026-11-30"))
    }

    @Test func weekdaySymbolsFollowFirstWeekday() {
        var calendar = Fixtures.calendar
        #expect(WeekLayout.symbols(calendar) == ["S", "M", "T", "W", "T", "F", "S"])
        calendar.firstWeekday = 2
        #expect(WeekLayout.symbols(calendar) == ["M", "T", "W", "T", "F", "S", "S"])
    }

    @Test func formatsDays() {
        #expect(DayFormat.long(Fixtures.today, calendar: Fixtures.calendar) == "Friday, December 11")
        #expect(DayFormat.medium(Fixtures.day("2026-12-10"), calendar: Fixtures.calendar) == "Thursday, Dec 10")
        #expect(DayFormat.monthName(Fixtures.today, calendar: Fixtures.calendar) == "December")
        #expect(DayFormat.year(Fixtures.today, calendar: Fixtures.calendar) == "2026")
    }
}
