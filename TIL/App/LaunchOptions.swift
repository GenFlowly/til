import SwiftUI

/// Launch arguments used by UI tests and demos. Production launches pass none of these.
///   -til-db <name>          database file name in Application Support, or ":memory:"
///   -til-reset              delete the database (and the settings suite, when one is given) before opening it
///   -til-now <ISO 8601>     freeze the clock, e.g. 2026-12-11T20:30:00-08:00
///   -til-timezone <id>      calendar time zone, e.g. America/Los_Angeles
///   -til-seed <scenario>    load demo data: streak | partial
///   -til-appearance <mode>  light | dark, overriding the Settings choice
///   -til-defaults <suite>   keep settings in this UserDefaults suite instead of the standard one
///   -til-no-autostart       don't open the entry flow on launch
///   -til-cloud <state>      pretend iCloud is: off | saved | saving | full | downloading | offline | restore
///                           (restore: downloading, then the seeded days arrive). Without it the app uses real iCloud,
///                           except when hosting unit tests, where sync stays off.
struct LaunchOptions: Equatable {
    enum Cloud: String, Equatable {
        case live, off, saved, saving, full, downloading, offline, restore
    }

    var databaseName = "til.sqlite"
    var resetDatabase = false
    var now: Date?
    var timeZone: TimeZone?
    var seed: DemoData.Scenario?
    var colorScheme: ColorScheme?
    var defaultsSuite: String?
    var autostart = true
    var cloud = Cloud.live

    init() {}

    init(arguments: [String], environment: [String: String] = ProcessInfo.processInfo.environment) {
        func value(_ flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }
        if let name = value("-til-db"), !name.isEmpty { databaseName = name }
        resetDatabase = arguments.contains("-til-reset")
        if let raw = value("-til-now") { now = ISO8601DateFormatter().date(from: raw) }
        if let raw = value("-til-timezone") { timeZone = TimeZone(identifier: raw) }
        if let raw = value("-til-seed") { seed = DemoData.Scenario(rawValue: raw) }
        switch value("-til-appearance") {
        case "dark": colorScheme = .dark
        case "light": colorScheme = .light
        default: colorScheme = nil
        }
        if let suite = value("-til-defaults"), !suite.isEmpty { defaultsSuite = suite }
        autostart = !arguments.contains("-til-no-autostart")
        if let raw = value("-til-cloud"), let mode = Cloud(rawValue: raw) {
            cloud = mode
        } else if environment["XCTestConfigurationFilePath"] != nil {
            cloud = .off
        }
    }

    var clock: AppClock { now.map(AppClock.fixed) ?? .system }

    var calendar: Calendar {
        guard let timeZone else { return .autoupdatingCurrent }
        var calendar = Calendar.current
        calendar.timeZone = timeZone
        return calendar
    }

    /// Real iCloud sync, or a fixed state for tests and demos.
    @MainActor
    func makeCloud(store: any SyncStore) -> CloudSync {
        switch cloud {
        case .live: CloudSync(store: store, clock: clock)
        case .off: CloudSync(fixed: .off, clock: clock)
        case .saved: CloudSync(fixed: .saved(clock.now()), clock: clock)
        case .saving: CloudSync(fixed: .saving, clock: clock)
        case .full: CloudSync(fixed: .full, clock: clock)
        case .downloading: CloudSync(fixed: .saved(nil), restore: .downloading(days: 41), clock: clock)
        case .offline: CloudSync(fixed: .saved(nil), restore: .offline, clock: clock)
        case .restore: CloudSync(fixed: .saved(nil), restore: .downloading(days: 0), clock: clock, finishesRestoreAfter: .seconds(5))
        }
    }

    /// The persistent domain `makeDefaults()` writes to.
    var defaultsDomain: String { defaultsSuite ?? Bundle.main.bundleIdentifier ?? "com.genflowly.til" }

    /// The settings store, emptied first when the database is being reset.
    func makeDefaults() -> UserDefaults {
        guard let suite = defaultsSuite, let defaults = UserDefaults(suiteName: suite) else { return .standard }
        if resetDatabase { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }
}
