import Foundation
import Testing
@testable import TIL

@Suite("Launch options")
struct LaunchOptionsTests {
    @Test func defaultsWhenNothingIsPassed() {
        let options = LaunchOptions(arguments: ["TIL"])
        #expect(options == LaunchOptions())
        #expect(options.databaseName == "til.sqlite")
        #expect(!options.resetDatabase)
        #expect(options.now == nil && options.seed == nil && options.colorScheme == nil && options.timeZone == nil)
    }

    @Test func parsesEveryFlag() {
        let options = LaunchOptions(arguments: ["TIL", "-til-db", "ui.sqlite", "-til-reset", "-til-now", "2026-12-11T20:30:00-08:00",
                                                "-til-timezone", "America/Los_Angeles", "-til-seed", "partial", "-til-appearance", "dark"])
        #expect(options.databaseName == "ui.sqlite")
        #expect(options.resetDatabase)
        #expect(options.now == Fixtures.now)
        #expect(options.timeZone == TimeZone(identifier: "America/Los_Angeles"))
        #expect(options.seed == .partial)
        #expect(options.colorScheme == .dark)
        #expect(options.clock.now() == Fixtures.now)
        #expect(options.calendar.timeZone.identifier == "America/Los_Angeles")
    }

    @Test func ignoresBadValuesAndDanglingFlags() {
        let options = LaunchOptions(arguments: ["TIL", "-til-now", "yesterday", "-til-seed", "nope", "-til-appearance", "sepia", "-til-db"])
        #expect(options.now == nil)
        #expect(options.seed == nil)
        #expect(options.colorScheme == nil)
        #expect(options.databaseName == "til.sqlite")
    }
}
