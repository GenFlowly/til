import SwiftUI
import UserNotifications

enum Appearance: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: String(app: "System", comment: "Appearance: follow the iPhone's setting")
        case .light: String(app: "Light", comment: "Appearance")
        case .dark: String(app: "Dark", comment: "Appearance")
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
        /// iOS's own key: what iOS Settings › Apps › TIL › Language writes, and what the next launch reads.
        static let appleLanguages = "AppleLanguages"
    }

    /// Countdown lengths offered in Settings; 0 turns the countdown off.
    static let timeboxOptions = [0, 3, 5, 10]
    /// Until the person picks a length nothing is saved, so this reaches everyone who never chose one.
    static let defaultTimebox = 3
    /// 9:00 pm.
    static let defaultQuestionMinutes = 21 * 60

    private let defaults: UserDefaults
    /// The persistent domain `defaults` writes to, for reading `AppleLanguages` without the launch arguments on top.
    private let domain: String
    private let scheduler: any DailyQuestionScheduler
    /// Puts a chosen language in force for the running app. Tests record instead, as the real one is process-wide.
    private let applyLanguage: (String?) -> Void

    var appearance: Appearance {
        didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) }
    }

    /// The chosen language's code, or nil for System. Kept only as iOS's `AppleLanguages`, the key iOS Settings › Apps
    /// › TIL › Language writes too, so the two places always agree and the next launch comes up in it by itself. Until
    /// then `LanguageOverride` makes the running app answer in it; the reminder is rescheduled so it follows too.
    var language: String? {
        didSet {
            if let language {
                defaults.set([language], forKey: Keys.appleLanguages)
            } else {
                defaults.removeObject(forKey: Keys.appleLanguages)
            }
            applyLanguage(languageInUse.code)
            if dailyQuestionEnabled { Task { await scheduler.schedule(minutesAfterMidnight: dailyQuestionMinutes) } }
        }
    }

    /// What the app's text is in right now: the choice, or what iOS picks for the iPhone's own languages.
    var languageInUse: AppLanguage {
        LanguageCatalog.language(for: language) ?? LanguageCatalog.systemChoice()
    }

    /// For SwiftUI's `\.locale`: the language in use, with the iPhone's region, calendar and clock.
    var locale: Locale { .inAppLanguage(languageInUse.code) }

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

    init(defaults: UserDefaults = .standard, domain: String = Bundle.main.bundleIdentifier ?? "com.genflowly.til",
         scheduler: any DailyQuestionScheduler = NotificationScheduler(),
         applyLanguage: @escaping (String?) -> Void = LanguageOverride.apply) {
        self.defaults = defaults
        self.domain = domain
        self.scheduler = scheduler
        self.applyLanguage = applyLanguage
        appearance = Appearance(rawValue: defaults.string(forKey: Keys.appearance) ?? "") ?? .system
        dailyQuestionEnabled = defaults.bool(forKey: Keys.dailyQuestionEnabled)
        dailyQuestionMinutes = (defaults.object(forKey: Keys.dailyQuestionMinutes) as? Int) ?? AppSettings.defaultQuestionMinutes
        let timebox = (defaults.object(forKey: Keys.timeboxMinutes) as? Int) ?? AppSettings.defaultTimebox
        timeboxMinutes = AppSettings.timeboxOptions.contains(timebox) ? timebox : AppSettings.defaultTimebox
        // The backing store, not the property: @Observable runs didSet even here, and that would write the store back
        // (dropping a choice the app can't show) and put the language in force twice.
        _language = Self.storedLanguage(in: defaults, domain: domain)
        applyLanguage(languageInUse.code)
    }

    /// The first entry of the stored `AppleLanguages`, as a shipped code ("es-ES" from iOS Settings reads as "es"); nil
    /// when nothing is stored or the app ships nothing for it. Read from the persistent domain so a `-AppleLanguages`
    /// launch argument, which sits on top of every lookup, doesn't count as a choice.
    static func storedLanguage(in defaults: UserDefaults, domain: String) -> String? {
        guard let stored = defaults.persistentDomain(forName: domain)?[Keys.appleLanguages] as? [String],
              let first = stored.first else { return nil }
        return LanguageCatalog.match(first)?.code
    }

    /// Schedules the daily question again with today's strings, when it is on. Called on every launch so a reminder
    /// scheduled in one language arrives in the one the app is in now. Never asks for permission.
    func refreshDailyQuestion() async {
        guard dailyQuestionEnabled else { return }
        await scheduler.schedule(minutesAfterMidnight: dailyQuestionMinutes)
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
        minutes == 0 ? String(app: "Off", comment: "Timebox or iCloud switched off") : String(app: "\(minutes) min", comment: "Timebox length")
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

    /// The question as it reads in the language the app is in now.
    static func content() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = String(app: "What went well today?", comment: "First question of the day, at the top of step 1 and in the daily reminder")
        content.body = String(app: "Three short answers. One line each is enough.")
        content.sound = .default
        return content
    }

    func schedule(minutesAfterMidnight minutes: Int) async {
        let content = Self.content()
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
    /// The Settings sheet is presented from the root, above the screens, so a language change can rebuild the screens
    /// underneath without closing it.
    var settingsPresented = false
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
