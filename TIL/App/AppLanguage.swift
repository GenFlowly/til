import Foundation

/// A language the app ships, named in itself ("Deutsch", "日本語"), so a person finds their own without reading another.
struct AppLanguage: Identifiable, Hashable, Sendable {
    let code: String
    let name: String
    var id: String { code }
}

/// The languages in the app bundle, and which one iOS would pick when nobody chose.
enum LanguageCatalog {
    static let english = AppLanguage(code: "en", name: "English")

    /// Every `.lproj` the bundle ships except Base, in the order a list shows them: by name, as English sorts them,
    /// so the order is the same on every iPhone.
    static let shipped: [AppLanguage] = {
        let codes = Bundle.main.localizations.filter { $0 != "Base" }
        let english = Locale(identifier: "en")
        return codes.map { AppLanguage(code: $0, name: name(of: $0)) }
            .sorted { $0.name.compare($1.name, locale: english) == .orderedAscending }
    }()

    /// "Español", "Português (Brasil)", "中文（简体）": the language's own name for itself, capitalised as it does.
    static func name(of code: String) -> String {
        let locale = Locale(identifier: code)
        let raw = locale.localizedString(forIdentifier: code) ?? code
        return raw.prefix(1).uppercased(with: locale) + raw.dropFirst()
    }

    static func language(for code: String?) -> AppLanguage? {
        shipped.first { $0.code == code }
    }

    /// The shipped language an identifier like "es-ES" or "zh-Hans-CN" means: the exact code first, then the one with
    /// the same language (and script, when the identifier names one). nil when the app has nothing for it.
    static func match(_ identifier: String) -> AppLanguage? {
        if let exact = language(for: identifier) { return exact }
        let wanted = Locale(identifier: identifier).language
        let sameLanguage = shipped.filter { Locale(identifier: $0.code).language.languageCode == wanted.languageCode }
        if let script = wanted.script, let sameScript = sameLanguage.first(where: { Locale(identifier: $0.code).language.script == script }) {
            return sameScript
        }
        return sameLanguage.first
    }

    /// Which shipped language iOS picks when nothing is chosen: the first of the iPhone's own languages the app ships,
    /// else English.
    static func systemChoice(deviceLanguages: [String] = deviceLanguages) -> AppLanguage {
        let codes = shipped.map(\.code)
        let code = Bundle.preferredLocalizations(from: codes, forPreferences: deviceLanguages).first
        return language(for: code) ?? english
    }

    /// The iPhone's own language list, from the global domain. The app's own `AppleLanguages`, written by iOS Settings
    /// or by TIL, overrides `Locale.preferredLanguages` but not this. A `-AppleLanguages` launch argument (UI tests)
    /// stands in for the iPhone's.
    static var deviceLanguages: [String] {
        let defaults = UserDefaults.standard
        for domain in [defaults.volatileDomain(forName: UserDefaults.argumentDomain),
                       defaults.persistentDomain(forName: UserDefaults.globalDomain) ?? [:]] {
            if let languages = domain["AppleLanguages"] as? [String], !languages.isEmpty { return languages }
        }
        return Locale.preferredLanguages
    }
}

extension Locale {
    /// The current locale with its language swapped, so dates and numbers read in the app's language but keep the
    /// iPhone's region, calendar and clock.
    static func inAppLanguage(_ code: String) -> Locale {
        var components = Locale.Components(locale: .current)
        let language = Locale.Language.Components(identifier: code)
        components.languageComponents.languageCode = language.languageCode
        components.languageComponents.script = language.script
        return Locale(components: components)
    }
}

/// The language the app's text is in while it runs. iOS reads `AppleLanguages` once, at launch, so a choice made since
/// (a language, or System after one) reaches `String(app:)` through this; SwiftUI `Text` follows `\.locale`, set at
/// the root.
enum LanguageOverride {
    private final class State: @unchecked Sendable {
        let lock = NSLock()
        var code: String?
    }
    private static let state = State()

    /// For tests: a language in force only inside `withValue`, so suites running alongside keep reading English.
    @TaskLocal static var scoped: String?

    /// The language in force, or nil when strings read as launched.
    static var code: String? { scoped ?? state.lock.withLock { state.code } }
    static var locale: Locale? { code.map(Locale.inAppLanguage) }

    /// `nil`, or a code the bundle has no folder for, removes the override.
    static func apply(_ code: String?) {
        let shipped = code.flatMap { Bundle.main.path(forResource: $0, ofType: "lproj") } != nil
        state.lock.withLock { state.code = shipped ? code : nil }
    }
}

extension String {
    /// The app's own text, in the language chosen in Settings, else the one the app launched in. Used everywhere in
    /// place of `String(localized:)`, which answers in the launch language whatever was chosen since. The compiler
    /// still collects these literals into the string catalog.
    init(app keyAndValue: String.LocalizationValue, table: String? = nil, comment: StaticString? = nil) {
        self.init(app: LocalizedStringResource(keyAndValue, table: table, comment: comment))
    }

    init(app resource: LocalizedStringResource) {
        var resource = resource
        if let locale = LanguageOverride.locale { resource.locale = locale }
        self.init(localized: resource)
    }
}
