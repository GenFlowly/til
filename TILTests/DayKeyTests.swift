import Foundation
import Testing
@testable import TIL

@Suite("DayKey")
struct DayKeyTests {
    @Test func usesTheLocalDateNotUTC() {
        // 11 pm on Dec 11 in Los Angeles is already Dec 12 in UTC.
        let late = ISO8601DateFormatter().date(from: "2026-12-11T23:30:00-08:00")!
        #expect(DayKey(date: late, calendar: Fixtures.calendar) == Fixtures.day("2026-12-11"))
        var tokyo = Fixtures.calendar
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        #expect(DayKey(date: late, calendar: tokyo) == Fixtures.day("2026-12-12"))
    }

    @Test(arguments: ["2026-12-11", "2028-02-29", "2026-01-01", "1999-12-31"])
    func roundTripsValidStrings(_ string: String) {
        #expect(DayKey(string: string)?.description == string)
    }

    @Test(arguments: ["2026-02-30", "2027-02-29", "2026-13-01", "2026-1-1", "26-12-11", "2026-12-11T00", "", "abcd-ef-gh", "2026-00-10"])
    func rejectsInvalidStrings(_ string: String) {
        #expect(DayKey(string: string) == nil)
    }

    @Test func addsDaysAcrossMonthYearAndLeapDay() {
        #expect(Fixtures.day("2026-12-31").adding(days: 1) == Fixtures.day("2027-01-01"))
        #expect(Fixtures.day("2028-02-28").adding(days: 1) == Fixtures.day("2028-02-29"))
        #expect(Fixtures.day("2028-03-01").adding(days: -1) == Fixtures.day("2028-02-29"))
        #expect(Fixtures.day("2026-12-11").adding(days: -365) == Fixtures.day("2025-12-11"))
    }

    @Test func daylightSavingNeverSkipsOrRepeatsADay() {
        // US clocks change on 8 March and 1 November 2026.
        #expect(Fixtures.day("2026-03-07").adding(days: 2) == Fixtures.day("2026-03-09"))
        #expect(Fixtures.day("2026-10-31").adding(days: 2) == Fixtures.day("2026-11-02"))
        #expect(Fixtures.day("2026-03-01").days(to: Fixtures.day("2026-03-31")) == 30)
    }

    @Test func weekdayAndMonthFacts() {
        #expect(Fixtures.day("2026-12-01").weekday == 3) // Tuesday
        #expect(Fixtures.day("2026-12-11").weekday == 6) // Friday
        #expect(Fixtures.day("2028-02-10").daysInMonth == 29)
        #expect(Fixtures.day("2026-02-10").daysInMonth == 28)
        #expect(Fixtures.day("2026-01-31").addingMonths(1) == Fixtures.day("2026-02-01"))
        #expect(Fixtures.day("2026-01-15").addingMonths(-1) == Fixtures.day("2025-12-01"))
    }

    @Test func ordersChronologically() {
        let days = ["2026-12-11", "2025-12-31", "2026-01-02", "2026-12-02"].map(Fixtures.day)
        #expect(days.sorted().map(\.description) == ["2025-12-31", "2026-01-02", "2026-12-02", "2026-12-11"])
    }

    @Test func displayDateIsTheSameDayInTheCalendarTimeZone() {
        let key = Fixtures.day("2026-03-08")
        #expect(DayKey(date: key.date(in: Fixtures.calendar), calendar: Fixtures.calendar) == key)
    }
}
