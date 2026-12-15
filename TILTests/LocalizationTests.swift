import Foundation
import Testing
@testable import TIL

/// Plural forms live in the string catalog, so a count of one is the case that proves they are wired up.
@Suite("Localization")
struct LocalizationTests {
    @Test func countsInWordsAgreeWithTheirNoun() {
        #expect(NumberWords.minutes(1) == "one minute")
        #expect(NumberWords.minutes(5) == "five minutes")
        #expect(NumberWords.minutes(1, capitalized: true) == "One minute")
        #expect(NumberWords.questions(1) == "One question")
        #expect(NumberWords.questionsLeft(3) == "Three questions left")
    }

    @Test func countsInDigitsAgreeWithTheirNoun() {
        #expect(String(localized: "\(1) days restored from iCloud") == "1 day restored from iCloud")
        #expect(String(localized: "\(41) days restored from iCloud") == "41 days restored from iCloud")
        #expect(String(localized: "Blocker · \(1) days") == "Blocker · 1 day")
    }

    @Test func numbersAreSpelledInTheAppsLanguageNotTheRegions() {
        #expect(NumberWords.language.language.languageCode == .english)
        #expect(NumberWords.spelled(3) == "three")
    }
}

/// The string catalog as shipped. Machine translations arrive in CI, so these check that whatever a translation says,
/// it can't break the app: every placeholder the English has, of the same kind, and never an empty string. A key with
/// no translation yet isn't a failure; the app shows its English until the translate job fills it in.
@Suite("Shipped string catalog")
struct ShippedCatalogTests {
    private struct Entry {
        let key: String
        let json: [String: Any]
    }

    private static let catalogURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("TIL/Localizable.xcstrings")

    private static func entries() throws -> [Entry] {
        let data = try Data(contentsOf: catalogURL)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try #require(root["strings"] as? [String: [String: Any]])
        return strings.compactMap { key, json in
            let skipped = key.isEmpty || json["shouldTranslate"] as? Bool == false || json["extractionState"] as? String == "stale"
            return skipped ? nil : Entry(key: key, json: json)
        }.sorted { $0.key < $1.key }
    }

    /// Every string value under a localization: the plain one, plural forms, substitution forms.
    private static func values(_ node: Any?) -> [String] {
        guard let node = node as? [String: Any] else { return [] }
        var found: [String] = []
        if let unit = node["stringUnit"] as? [String: Any], let value = unit["value"] as? String { found.append(value) }
        for name in ["variations", "substitutions"] {
            for case let child as [String: Any] in (node[name] as? [String: Any])?.values.map({ $0 }) ?? [] {
                if name == "variations" {
                    for form in child.values { found += values(form) }
                } else {
                    found += values(child)
                }
            }
        }
        return found
    }

    /// The kinds of placeholder a text holds, in no order: "If %1$@, I will %2$@." → ["@", "@"].
    private static func placeholders(_ text: String) -> [String] {
        let pattern = /%(?:\d+\$)?(#@[A-Za-z0-9_]+@|lld|ld|lu|llu|d|i|u|@|f|\.\d+f|%)/
        return text.matches(of: pattern).map { String($0.output.1) }.sorted()
    }

    private static func english(_ entry: Entry) -> Any {
        (entry.json["localizations"] as? [String: Any])?["en"] ?? ["stringUnit": ["value": entry.key]]
    }

    @Test func everyTranslationKeepsTheEnglishPlaceholdersAndSaysSomething() throws {
        let languages = Set(LanguageCatalog.shipped.map(\.code)).subtracting(["en"])
        var problems: [String] = []
        for entry in try Self.entries() {
            let localizations = entry.json["localizations"] as? [String: Any] ?? [:]
            let englishTexts = Self.values(Self.english(entry))
            for language in languages.sorted() {
                guard let localization = localizations[language] else { continue }
                let texts = Self.values(localization)
                if texts.isEmpty || texts.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                    problems.append("\(language) “\(entry.key)”: empty")
                    continue
                }
                let intact = if englishTexts.count == 1 && texts.count == 1 {
                    // A plain string: exactly the English placeholders, in any order.
                    Self.placeholders(texts[0]) == Self.placeholders(englishTexts[0])
                } else {
                    // Plural forms may say the count in words ("un día"), so a form may drop one, never add one.
                    Set(texts.flatMap(Self.placeholders)).isSubset(of: Set(englishTexts.flatMap(Self.placeholders)))
                }
                if !intact { problems.append("\(language) “\(entry.key)”: \(texts) for \(englishTexts)") }
            }
        }
        #expect(problems.isEmpty, "\(problems.count) broken translations:\n\(problems.prefix(30).joined(separator: "\n"))")
    }

    /// `String(localized:)` answers in the launch language, so text built with it stays in the old one after a switch
    /// in Settings. The app's text goes through `String(app:)`; only its own definition may call the other.
    @Test func appTextFollowsTheChosenLanguage() throws {
        let sources = Self.catalogURL.deletingLastPathComponent()
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var offenders: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" && url.lastPathComponent != "AppLanguage.swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            for (number, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated()
            where line.contains("String(localized:") {
                offenders.append("\(url.lastPathComponent):\(number + 1)")
            }
        }
        #expect(offenders.isEmpty, "use String(app:) instead: \(offenders.joined(separator: ", "))")
    }

    @Test func everyLanguageInTheCatalogShipsAndTheOtherWayRound() throws {
        var inCatalog = Set<String>()
        for entry in try Self.entries() {
            inCatalog.formUnion((entry.json["localizations"] as? [String: Any])?.keys.map { $0 } ?? [])
        }
        let shipped = Set(LanguageCatalog.shipped.map(\.code))
        #expect(inCatalog.subtracting(shipped).isEmpty, "translated but not in the app: \(inCatalog.subtracting(shipped).sorted())")
        #expect(shipped.subtracting(inCatalog.union(["en"])).isEmpty, "in the app with nothing translated")
    }
}
