import Foundation

/// Small numbers as words ("five minutes", "Two questions left"), in the calendar's language.
enum NumberWords {
    static func spelled(_ number: Int, locale: Locale) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .spellOut
        formatter.locale = locale
        return formatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }

    /// The same, starting with a capital letter, for the start of a sentence.
    static func capitalized(_ number: Int, locale: Locale) -> String {
        let words = spelled(number, locale: locale)
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}
