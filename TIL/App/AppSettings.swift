import SwiftUI
import UserNotifications

enum Appearance: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: String(localized: "System", comment: "Appearance: follow the iPhone's setting")
        case .light: String(localized: "Light", comment: "Appearance")
        case .dark: String(localized: "Dark", comment: "Appearance")
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// The person's choices, kept in UserDefaults. Every knob the app has lives here and in the Settings sheet.
@MainActor
@Observable
final class AppSettings {
    enum Keys {
        static let appearance = "appearance"
        static let dailyQuestionEnabled = "dailyQuestion.enabled"
        static let dailyQuestionMinutes = "dailyQuestion.minutes"
        static let timeboxMinutes = "timebox.minutes"
    }

    /// Countdown lengths offered in Settings; 0 turns the countdown off.
    static let timeboxOptions = [0, 3, 5, 10]
    /// Until the person picks a length nothing is saved, so this reaches everyone who never chose one.
    static let defaultTimebox = 3
    /// 9:00 pm.
    static let defaultQuestionMinutes = 21 * 60

    private let defaults: UserDefaults
    private let scheduler: any DailyQuestionScheduler

    var appearance: Appearance {
        didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) }
    }

    /// Minutes after midnight for the daily question.
    var dailyQuestionMinutes: Int {
        didSet {
            defaults.set(dailyQuestionMinutes, forKey: Keys.dailyQuestionMinutes)
            if dailyQuestionEnabled { Task { await scheduler.schedule(minutesAfterMidnight: dailyQuestionMinutes) } }
        }
    }

    var timeboxMinutes: Int {
        didSet { defaults.set(timeboxMinutes, forKey: Keys.timeboxMinutes) }
    }

    private(set) var dailyQuestionEnabled: Bool {
        didSet { defaults.set(dailyQuestionEnabled, forKey: Keys.dailyQuestionEnabled) }
    }

    /// Set when the person turned the question on but notifications are off for the app.
    private(set) var notificationsDenied = false

    init(defaults: UserDefaults = .standard, scheduler: any DailyQuestionScheduler = NotificationScheduler()) {
        self.defaults = defaults
        self.scheduler = scheduler
        appearance = Appearance(rawValue: defaults.string(forKey: Keys.appearance) ?? "") ?? .system
        dailyQuestionEnabled = defaults.bool(forKey: Keys.dailyQuestionEnabled)
        dailyQuestionMinutes = (defaults.object(forKey: Keys.dailyQuestionMinutes) as? Int) ?? AppSettings.defaultQuestionMinutes
        let timebox = (defaults.object(forKey: Keys.timeboxMinutes) as? Int) ?? AppSettings.defaultTimebox
        timeboxMinutes = AppSettings.timeboxOptions.contains(timebox) ? timebox : AppSettings.defaultTimebox
    }

    /// Turning the question on asks for notification permission first; if it is refused the switch goes back off.
    func setDailyQuestion(_ on: Bool) async {
        notificationsDenied = false
        guard on else {
            dailyQuestionEnabled = false
            await scheduler.cancel()
            return
        }
        if await scheduler.requestAuthorization() {
            dailyQuestionEnabled = true
            await scheduler.schedule(minutesAfterMidnight: dailyQuestionMinutes)
        } else {
            dailyQuestionEnabled = false
            notificationsDenied = true
        }
    }

    /// The question time as a date today, for the time picker.
    func questionTime(calendar: Calendar) -> Date {
        calendar.date(bySettingHour: dailyQuestionMinutes / 60, minute: dailyQuestionMinutes % 60, second: 0, of: Date()) ?? Date()
    }

    func setQuestionTime(_ date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        dailyQuestionMinutes = (parts.hour ?? 21) * 60 + (parts.minute ?? 0)
    }

    static func timeboxTitle(_ minutes: Int) -> String {
        minutes == 0 ? String(localized: "Off", comment: "Timebox or iCloud switched off") : String(localized: "\(minutes) min", comment: "Timebox length")
    }
}

/// Schedules the daily question. Behind a protocol so tests never touch the real notification centre.
protocol DailyQuestionScheduler: Sendable {
    func requestAuthorization() async -> Bool
    func schedule(minutesAfterMidnight: Int) async
    func cancel() async
}

struct NotificationScheduler: DailyQuestionScheduler {
    static let identifier = "til.daily-question"

    func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func schedule(minutesAfterMidnight minutes: Int) async {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "What did you ship today?")
        content.body = String(localized: "Three short answers. One line each is enough.")
        content.sound = .default
        var when = DateComponents()
        when.hour = minutes / 60
        when.minute = minutes % 60
        let request = UNNotificationRequest(identifier: Self.identifier, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true))
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
        try? await center.add(request)
    }

    func cancel() async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.identifier])
    }
}

/// Requests that come from outside the screens (a tapped notification).
@MainActor
@Observable
final class AppRouter {
    static let shared = AppRouter()
    /// Bumped each time the daily question is tapped; the root view opens the entry flow.
    private(set) var entryFlowRequests = 0
    func requestEntryFlow() { entryFlowRequests += 1 }
}

/// Opens the entry flow when the daily question notification is tapped, and shows it as a banner when the app is open.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    // Completion-handler versions on purpose. UIKit asserts that a tap's completion handler is called on the main
    // thread; the async version finished on a background thread and crashed the app on every notification tap.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        nonisolated(unsafe) let done = completionHandler
        DispatchQueue.main.async {
            MainActor.assumeIsolated { AppRouter.shared.requestEntryFlow() }
            done()
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
