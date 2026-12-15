# TIL v0.5 — in your language

v0.4's T8 made every string translatable, but the app still ships English only and nobody can choose. v0.5 ships every
App Store language, lets people pick one inside TIL, and makes the daily reminder follow. Design approved on the
artifact canvas (https://claude.ai/artifact/EeESYdFSxFs7bprLpZMfXS, "Language · where it is chosen", option A) on
2026-12-13; option B, a row that hands off to iOS Settings, was dropped. Status: `[ ]` to do, `[x]` done, `[-]` deferred.

Why this shape:
- One place to choose, inside the app, as asked. TIL writes the same `AppleLanguages` setting that iOS Settings › Apps
  › TIL › Language writes, so the two never disagree and a relaunch comes up in the chosen language on its own.
- The choice shows on the spot. `String(localized:)` fixes its language at launch, so the app's own text goes through
  `String(app:)`, which asks for the chosen language explicitly until the next launch.
- Translations are made by a machine in CI, not by hand: 145 strings × 32 languages is not a job for a person, and the
  catalog marks each one "needs review" so a reviewer can find them later.

### T1 Design `[x]`
- Canvas: "Language · A1 Settings, a Language row", "A2 Picker inside TIL", "A3 Settings, now in Spanish", marked
  chosen; the B artboards deleted.
- Figma (Screens): a LANGUAGE group under Appearance on every Settings frame (plain, iCloud off, delete all; light and
  dark), the Timebox row now "3 min". New frames "Settings · language" and "Settings · Spanish", light and dark, right
  of Settings.
- Figma (Components): Settings Row gains Kind=Check (label with a check on the one in use) and Kind=Detail (label with
  a secondary line, 60 pt).

### T2 The language setting `[x]`
- `AppSettings.language: String?`: a language code from the catalog, or nil for System. Stored only as `AppleLanguages`
  in the app's defaults (`[code]`, or no key for System), the key iOS Settings › Apps › TIL › Language writes, so both
  places agree and the next launch comes up in that language. Read from the persistent domain, so a `-AppleLanguages`
  launch argument (UI tests) stands in for the iPhone and is never mistaken for a choice; "es-ES" written by iOS
  Settings reads as "es".
- `LanguageCatalog`: the languages the app ships (`Bundle.main.localizations` minus `Base`), each with its name in
  itself (`Locale(identifier: code).localizedString(forIdentifier: code)`, capitalised as that language does), sorted
  by that name. `system` resolves which of them the iPhone would pick (`Bundle.preferredLocalizations(from:forPreferences:)`
  over the device's own language list from the global domain, not the app's override) for the "English, from your
  iPhone" line.
- An unknown stored code (a language dropped from the app) reads as System.

### T3 Switching on the spot `[x]`
- Planned as a `Bundle.main` subclass answering from the chosen `.lproj`; that didn't work: `String(localized:)` reads
  the strings tables without calling the overridden method, and its `locale:` parameter doesn't pick the table either.
  What does is `LocalizedStringResource` with a locale. So every call site uses `String(app:)`, a thin initializer that
  sets the chosen locale on the resource; the compiler still extracts its literals into the catalog.
- `LanguageOverride` holds the chosen language for the running app (nil at launch, when iOS already launched in the
  `AppleLanguages` one). Tests scope a language to their own task (`LanguageOverride.$scoped`), so suites running
  alongside keep reading English.
- `RootView` rebuilds the tabs when the language changes (`.id(settings.language)`) inside a `ZStack` that carries the
  sheets, so an open sheet survives: attached to the `TabView`, the Settings sheet closed with the old one (found by
  E24). `AppRoot` sets `.environment(\.locale)`, so SwiftUI `Text`, dates ("viernes, 11 de diciembre") and
  `NumberWords` follow. Navigation and alert titles are bridged to UIKit, which doesn't re-read the locale, so they pass
  `String(app:)` too (found by E24: the picker kept "Language" after Español).
- What's written in entries never changes. The export's headings follow the language; the entries don't.

### T4 Settings `[x]`
- A LANGUAGE group under Appearance: one card, one row, "Language" with the name of the language in use ("English" under
  System) and a chevron. `settings.language`.
- Tapping pushes `LanguagePicker` in the sheet's navigation stack: inline title "Language", back to Settings, Done
  stays. The sheet is presented from the root (`AppRouter.settingsPresented`) and its navigation path lives outside the
  part rebuilt for a new language, so the picker stays pushed through a switch. First card: "System" with "English, from your iPhone" under it. Second card: every shipped language in its own
  name, in that order, a check on the one in use. Tapping a row moves the check and re-renders the picker and the sheet
  behind it in that language at once; it does not pop. `language.system`, `language.<code>`; each row's accessibility
  language is its own, so VoiceOver pronounces "Español" in Spanish.
- No note under the group; the picker explains itself.

### T5 The reminder follows `[x]`
- The daily question is rescheduled on every launch (`RootView.task`) and whenever the language changes, so its title and
  body are in the language in use, not the one it was scheduled in. Only when it is on; a reschedule never asks for
  permission again.
- `NotificationScheduler.content()` builds the title and body, so a test can read them without the notification centre.

### T6 Every App Store language, translated in CI `[x]`
- Languages: the App Store's list, collapsed to what an app bundle distinguishes: ar, ca, cs, da, de, el, es, fi, fr,
  he, hi, hu, id, it, ja, ko, ms, nb, nl, pl, pt-BR, pt-PT, ro, ru, sk, sv, th, tr, uk, vi, zh-Hans, zh-Hant (32), with
  English as the source. en-GB/AU/CA, fr-CA and es-MX fall back to en, fr and es. Croatian is on the App Store list but
  LibreTranslate has no model for it, so it waits for a source (`[-]`).
- `scripts/translate_catalog.py`: reads `TIL/Localizable.xcstrings`; for every key and language with no translation
  (or a `new` or empty one), sends the English through LibreTranslate `/translate` in batches and writes the result
  with state `needs_review`. Stale keys, `shouldTranslate: false` keys and every existing translation, reviewed or not,
  are left alone. Plural forms and substitution forms (`%#@minutes@`) are translated one form at a time; a language
  with more forms than English gets the forms English has, and iOS uses `other` for the rest.
- Placeholders (`%@`, `%lld`, `%1$@`), `**`, line breaks and the brand names iCloud, iPhone and TIL are swapped for
  tokens and put back after; two unnumbered placeholders are numbered first, so a translation may reorder them. Tried
  against the real models (v1.6.5), no single token survives every language: `XQ0Z` with real numbers for counts is
  best in Japanese, Spanish and Portuguese, `[0]` in Chinese and German. So each string goes through a cascade
  (numbers, brackets, letters, hashes, raw) and the first answer that keeps every token exactly once, isn't still
  English, adds no bracketed note ("(中文(简体) )", seen in Chinese), keeps some words and isn't runaway output wins.
- When nothing passes, the English is written, marked `needs_review`, and reported as a workflow warning naming the
  key. Planned as a failed run; changed because one model's quirk would otherwise block every TestFlight build, and the
  app shows English for that string either way. The next run doesn't retry it; a reviewer fixes it by hand.
- LibreTranslate keeps each language's model in memory once used; translating all 32 in one go got the container
  killed for memory on an 8 GB Docker VM (a GitHub runner has 7 to 16 GB). So the container runs with
  `--restart unless-stopped`, the script retries a dropped request for about 2.5 minutes, and it saves the catalog after
  each language, so a kill costs one retry, not the run.
- `scripts/glossary.json`: reviewed translations written first, as `translated`, so the model never sees them. Short
  words without context are what it gets wrong most: Korean answered "이름 *" (Name) for Done, Cancel, Delete, Undo and
  five more, Japanese "ログイン" (Log in) for Done and "お問い合わせ" (Contact us) for five, Chinese "Ưμ㼯A" for Next,
  German "Geschehen" (happened) for Done. It holds the standard iOS words for the 21 commonest (Settings, Done, Cancel,
  Delete, Undo, Next, Close, Copy, Today, Tomorrow, Calendar, Language, Appearance, System, Light, Dark, Off, Yes, No,
  Saved) in all 32 languages, plus the Korean, Japanese and German lines found broken: 654 translations. A translation
  a person corrected in the catalog is never overwritten, so a glossary word already applied is changed in the catalog
  too.
- `scripts/test_translate_catalog.py` (17 tests, `unittest`, no install) runs against a stub server in the `check` job.
- `.github/workflows/ios-testflight.yml`: a `check` job on `ubuntu-latest` runs the script with `--dry-run` (no
  LibreTranslate, a few seconds) and outputs `needed` = whether any key in any language lacks a translation. Only then
  does `translate` run: it restores the Argos models from `actions/cache` (`~/.local/share/argos-translate`, keyed on
  the language list), starts `libretranslate/libretranslate` with `docker run` and `LT_LOAD_ONLY` set to the 32
  languages (a step, not a service container, so the cache is mounted in and the models download once, not per run),
  runs the script, and commits the change to `development` as "chore: translations for N strings" with the workflow's
  token (a push with `GITHUB_TOKEN` starts no second run). `testflight` follows both and checks out the commit
  `translate` produced, or the pushed one when nothing needed translating. A push that changes no copy never starts
  the container. LibreTranslate always runs in that container on the runner; no strings leave it.
- Xcode: the 32 languages in the project's known regions; `SWIFT_EMIT_LOC_STRINGS` stays on so new strings reach the
  catalog on each build. `ShippedCatalogTests` reads the catalog and fails the unit layer on a translation that lost,
  added or changed a placeholder, or is empty. A key with no translation yet is not a failure (planned as one, but
  every new string would fail the tests on a developer's Mac before CI could translate it); the app shows its English
  until the translate job fills it in.
- First run done locally against the same image, so the committed catalog already holds all 32 languages and CI's first
  run finds nothing to translate.

### T7 Fit and direction `[x]`
- Long (German) and right-to-left (Arabic) walked through Today, the entry flow, Calendar, Settings and the language
  list with Apple's audit (E26), and German Settings looked at in AX XXXL. Found and fixed:
  - Arabic: "LAST 7 DAYS" clipped on Today. `FieldLabel` spaces its capitals, which breaks Arabic's joined letters;
    letter spacing now applies only to scripts with capitals.
  - Arabic: the flow's Done ("تم") was a 17 × 22 pt target. Its 44 pt frame sat outside the button's label and grew
    only the layout; it is inside now, in every language.
  - German: the step 3 hint and the pattern strip's "Gehaltene Versprechen" were cut to their line limits. The hint
    wraps; pattern labels take as many lines as the language needs.
  - Everyone: a collapsed earlier answer in the flow was cut to one line ("Shipped the sync retry fix · Pairing with
    Mia"); it takes two before truncating. A change from the approved "one-line rows", for the person's own words.
  - Everyone, at accessibility sizes: Settings rows with a value (Language, Countdown, iCloud) split the width in
    half and broke words mid-letter ("iClou d", "3 mi n"). `ValueRow` puts the value under the label there, as iOS
    Settings does. The audit doesn't report this; the AX XXXL screenshot showed it.
- German compounds of 13 letters or more ("Einstellungen", the name of the Settings app) are reported as "may be
  clipped" by the audit; at AX XXXL iOS hyphenates them ("ERSCHEI-NUNGSBILD"). The German walk sets that one finding
  aside for such words only; E26 keeps the AX XXXL screenshots.
- The audit read a calendar day's "7" as low contrast in Arabic, though it is dark on cream. The helper sets aside
  contrast on day numbers inside calendar cells; their colours are checked as pairs in `AccessibilityColorTests`.

### T8 App Store listing in each language `[-]`
- The listing text in App Store Connect is a separate job from the app's strings; the canvas "App Store" page holds
  the English. Deferred to a release after the translations have been reviewed.

### T9 A first question for everyone `[x]`
- "What did you ship today?" read as a question for engineers, and the machine translations took "ship" literally
  (German "verschifft", Hebrew a boat). Step 1 now asks "What went well today?", the first of the "three good things"
  a well-studied daily reflection asks, and it pairs with step 2's "Where did it fall short?". The Today row is
  "Add what went well"; the section, in Today, the day view and the export, is "Went well". The reminder's title is
  the same question.
- The three keys replace the old ones in the catalog with a translator comment each and hand-written translations
  in all 32 languages, marked `needs_review` for a native reviewer; the translate job finds nothing missing.
- E26 found "ما سار جيدًا" clipped in Today's section header: `SectionHeaderView` still spaced every script's
  letters, which T7 had stopped for `FieldLabel`. The header now draws its name with `FieldLabel`.
- Figma: the step 1 screens and every section header read "What went well today?" and "WENT WELL"; the Section
  Header and Add Field Row components' variant is "Went well".

### T10 Yesterday's promise before the sheet `[x]`
- The entry flow opened by itself on any day with nothing written, so with yesterday's promise unanswered the sheet
  covered Today's check card and asked it again inside the flow. It now opens by itself only once the promise is
  answered, or when there is none to check (a first day, or no promise yesterday); until then the app opens on Today.
  Answering on Today doesn't push the sheet open; the Write row does, and so does the next launch or return to the app.
- E3 now checks both sides: streak seed → Today with the card and no flow; Partly, relaunch → the flow opens by
  itself with "Yesterday’s promise · Partly" and no second check. E13 starts its walk on Today (audited there) and
  opens the flow from the Write row, so it no longer needs a launch of its own for Today. E18: after "33 days
  restored", Today asks about the restored promise and the flow stays closed.
