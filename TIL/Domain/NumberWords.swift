import Foundation

/// Small numbers as words ("five minutes", "Two questions left"), in the language the app's text is shown in, so the
/// words always match the sentence around them.
enum NumberWords {
    /// The language of the app's own strings, which can differ from the region's (English text, German region): the
    /// one chosen in Settings while the app runs, else the one it launched in.
    static var language: Locale { LanguageOverride.locale ?? Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en") }

    static func spelled(_ number: Int, locale: Locale = language) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .spellOut
        formatter.locale = locale
        return formatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }

    /// The same, starting with a capital letter, for the start of a sentence.
    static func capitalized(_ number: Int, locale: Locale = language) -> String {
        let words = spelled(number, locale: locale)
        return words.prefix(1).uppercased(with: locale) + words.dropFirst()
    }

    // Phrases that show a count in words. Each passes the count first, which picks the plural form in the string
    // catalog, and the words second, which is all the phrase shows.

    /// "Three questions"
    static func questions(_ count: Int) -> String {
        String(app: "\(count) \(capitalized(count)) questions",
               comment: "Shows only %2$@, the number in words at the start of a sentence; %1$lld picks the plural")
    }

    /// "Two questions left", "One question left"
    static func questionsLeft(_ count: Int) -> String {
        String(app: "\(count) \(capitalized(count)) questions left",
               comment: "Shows only %2$@, the number in words at the start of a sentence; %1$lld picks the plural")
    }

    /// "five minutes", or "Five minutes" at the start of a sentence.
    static func minutes(_ count: Int, capitalized startsSentence: Bool = false) -> String {
        let words = startsSentence ? capitalized(count) : spelled(count)
        return String(app: "\(count) \(words) minutes",
                      comment: "Shows only %2$@, the number in words; %1$lld picks the plural")
    }
}
