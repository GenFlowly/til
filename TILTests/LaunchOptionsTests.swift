import Foundation
import Testing
@testable import TIL

@Suite("Launch options")
struct LaunchOptionsTests {
    @Test func defaultsWhenNothingIsPassed() {
        let options = LaunchOptions(arguments: ["TIL"], environment: [:])
        #expect(options == LaunchOptions())
        #expect(options.cloud == .live)
        #expect(options.databaseName == "til.sqlite")
        #expect(!options.resetDatabase)
        #expect(options.now == nil && options.seed == nil && options.colorScheme == nil && options.timeZone == nil)
        #expect(options.defaultsSuite == nil)
        #expect(options.autostart)
        #expect(options.makeDefaults() == .standard)
    }

    @Test func parsesEveryFlag() {
        let options = LaunchOptions(arguments: ["TIL", "-til-db", "ui.sqlite", "-til-reset", "-til-now", "2026-12-11T20:30:00-08:00",
                                                "-til-timezone", "America/Los_Angeles", "-til-seed", "partial", "-til-appearance", "dark",
                                                "-til-defaults", "ui-suite", "-til-no-autostart"])
        #expect(options.databaseName == "ui.sqlite")
        #expect(options.resetDatabase)
        #expect(options.now == Fixtures.now)
        #expect(options.timeZone == TimeZone(identifier: "America/Los_Angeles"))
        #expect(options.seed == .partial)
        #expect(options.colorScheme == .dark)
        #expect(options.defaultsSuite == "ui-suite")
        #expect(!options.autostart)
        #expect(options.clock.now() == Fixtures.now)
        #expect(options.calendar.timeZone.identifier == "America/Los_Angeles")
    }

    @Test func resetEmptiesTheSettingsSuite() {
        let suite = "til-launch-\(UUID().uuidString)"
        UserDefaults(suiteName: suite)!.set("dark", forKey: AppSettings.Keys.appearance)
        let kept = LaunchOptions(arguments: ["TIL", "-til-defaults", suite]).makeDefaults()
        #expect(kept.string(forKey: AppSettings.Keys.appearance) == "dark")
        let reset = LaunchOptions(arguments: ["TIL", "-til-defaults", suite, "-til-reset"]).makeDefaults()
        #expect(reset.string(forKey: AppSettings.Keys.appearance) == nil)
    }

    @Test func ignoresBadValuesAndDanglingFlags() {
        let options = LaunchOptions(arguments: ["TIL", "-til-now", "yesterday", "-til-seed", "nope", "-til-appearance", "sepia", "-til-db"])
        #expect(options.now == nil)
        #expect(options.seed == nil)
        #expect(options.colorScheme == nil)
        #expect(options.databaseName == "til.sqlite")
    }

    @Test func iCloudCanBeFixedAndStaysOffUnderUnitTests() {
        #expect(LaunchOptions(arguments: ["TIL", "-til-cloud", "offline"], environment: [:]).cloud == .offline)
        #expect(LaunchOptions(arguments: ["TIL", "-til-cloud", "sideways"], environment: [:]).cloud == .live)
        #expect(LaunchOptions(arguments: ["TIL"], environment: ["XCTestConfigurationFilePath": "/x"]).cloud == .off)
        #expect(LaunchOptions(arguments: ["TIL", "-til-cloud", "saved"], environment: ["XCTestConfigurationFilePath": "/x"]).cloud == .saved)
    }
}
