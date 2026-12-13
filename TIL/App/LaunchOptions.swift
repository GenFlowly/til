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
struct LaunchOptions: Equatable {
    var databaseName = "til.sqlite"
    var resetDatabase = false
    var now: Date?
    var timeZone: TimeZone?
    var seed: DemoData.Scenario?
    var colorScheme: ColorScheme?
    var defaultsSuite: String?
    var autostart = true

    init() {}

    init(arguments: [String]) {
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
    }

    var clock: AppClock { now.map(AppClock.fixed) ?? .system }

    var calendar: Calendar {
        guard let timeZone else { return .autoupdatingCurrent }
        var calendar = Calendar.current
        calendar.timeZone = timeZone
        return calendar
    }

    /// The settings store, emptied first when the database is being reset.
    func makeDefaults() -> UserDefaults {
        guard let suite = defaultsSuite, let defaults = UserDefaults(suiteName: suite) else { return .standard }
        if resetDatabase { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }
}
