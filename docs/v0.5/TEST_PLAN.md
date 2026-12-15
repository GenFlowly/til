# TIL v0.5 — test plan: in your language

The v0.2 to v0.4 plans still run in full; this plan covers the language setting, the on-the-spot switch, the reminder,
and the translations CI makes. Same layers and setup: Swift Testing for models on the real SQLite store (in memory),
XCTest UI tests on a fresh database per test with the clock frozen at Friday 11 December 2026, 8:30 pm Los Angeles,
plus `unittest` for the translation script (no install, so it runs in the `check` job as is).

## Strategy

Three things can go wrong, and each is caught at a different layer:

| Risk | Where it is caught |
|---|---|
| A translation breaks a string: a lost `%lld`, an empty value, a plural form missing | `test_translate_catalog.py` on fixture catalogs; `ShippedCatalogTests` reads the shipped catalog and checks every language against English |
| The choice doesn't take: wrong language after choosing, after relaunch, or in the reminder | `LanguageOverrideTests` and `SettingsTests` for the model; E24 and E25 for the screens; the reminder's content is read from `NotificationScheduler.content()` |
| The screens don't fit another language, or mirror wrongly | E26 screenshots and Apple's audit in German, Arabic and Spanish; manual pass on a device |

What is not tested automatically: translation quality. Every machine translation carries state `needs_review`; the
plan only proves the strings are intact and reach the screen.

States under test:

| State | How it is set up | What shows |
|---|---|---|
| System, iPhone in English | fresh defaults, `-AppleLanguages (en)` | "Language · English"; picker: System checked, "English, from your iPhone" |
| Spanish chosen in the app | tap Español in the picker | "Idioma · Español" at once; Today "Hoy"; reminder in Spanish |
| Relaunch after choosing | terminate, launch without `-AppleLanguages` | the app comes up in Spanish by itself |
| iPhone in Spanish, nothing chosen | `-AppleLanguages (es)` | Spanish everywhere; picker: System checked, "Español, de tu iPhone" |
| Back to System | tap System | English again, at once |

## 1. Unit and integration

### Language catalog and setting (`LanguageCatalogTests`, `SettingsTests`)
- The catalog lists every `.lproj` the bundle ships except Base, each named in itself ("Deutsch", "日本語"), sorted by
  that name, and the test fails if the bundle and the catalog disagree. "es-ES" and "es-MX" match "es"; an iPhone in
  Croatian (not shipped) gets English under System.
- `system` resolves to the first device language the app ships, else English; the detail line names it.
- A fresh settings store has `language == nil`; choosing "es" writes `AppleLanguages == ["es"]` to the app's own
  domain and puts it in force; choosing System removes it; "es-ES" written by iOS Settings reads as "es"; a stored code
  the app doesn't ship reads as System and is left alone. A `-AppleLanguages` launch argument is never read as a
  choice. The settings record which language they put in force through an injected function, since the real one is
  process-wide.

### Switching (`LanguageOverrideTests`)
- After choosing "es", `String(localized: "Settings")` is "Ajustes", a plural ("\(1) days restored from iCloud") picks
  the Spanish `one` form, and a key with no Spanish translation falls back to English rather than the key.
- `NumberWords.spelled(3)` is "tres" under "es" and "three" again after System.
- `LanguageOverride.apply` takes only a language the bundle ships; System (nil) removes it and English returns in the
  same process. Each test scopes its language to its own task, so suites running alongside keep reading English.
- Dates follow the chosen locale through `CalendarLayout` ("viernes, 11 de diciembre").

### The reminder (`SettingsTests`)
- `NotificationScheduler.content()` is in the language in use; after choosing "es" it is Spanish.
- A launch with the question on reschedules once (`FakeScheduler` counts); off, nothing is scheduled and permission is
  not asked; a language change reschedules when on.

### The shipped catalog (`ShippedCatalogTests`, new)
- For every shipped language and every translatable key that has a translation: no value is empty; a plain string has
  exactly the English placeholders in kind and count (`%lld` stays `%lld`, order may change); plural and substitution
  forms add no placeholder the English lacks (a form may spell the count, "un día").
- Every language with translations in the catalog ships as an `.lproj`, and every shipped language has some.
- A key with no translation yet is not a failure: a developer's new string would otherwise fail the tests on their Mac
  before CI could translate it. The app shows its English until then; the `check` job counts them.

### The translation script (`scripts/test_translate_catalog.py`, 17 tests, `unittest`, run in the `check` job)
- On a fixture catalog with a stub LibreTranslate (a local HTTP server): only missing, empty or `new` translations are
  sent; existing, reviewed and stale ones never are; results carry `needs_review`.
- Placeholders survive a model that swaps them; two unnumbered ones are numbered first so the swap keeps their meaning.
- A model that loses a token moves the string on to the next encoding; when every encoding fails, the English is
  written for review, a warning names the key, and the run still succeeds. Answers with an added bracketed note, with
  only the placeholder left, or with runaway output are refused.
- Plural forms and substitution forms are translated form by form; the `%#@minutes@` token, `argNum` and
  `formatSpecifier` are copied, not sent. Brand names and line breaks come back as they were.
- `--only es,de` touches no other language; a language the server has no model for is skipped with a warning.
- The glossary is written as `translated` over machine translations and never over one a person corrected; its words
  are never sent to the model; a pending glossary entry makes `needed` true; once applied, nothing is left to do. The
  shipped glossary names only catalog languages and has no empty value.
- `--dry-run` writes nothing, sends nothing, and gives the workflow `needed` and `missing`; a second real run finds
  nothing, sends nothing and changes no byte. The file keeps Xcode's own layout.

## 2. End to end (UI, `LanguageUITests`, new)

`TILUITestCase.launch` gains `language:` (default `en`, `nil` passes no `-AppleLanguages`, so a relaunch uses what the
app wrote).

| ID | Scenario | Seed | Checks |
|---|---|---|---|
| E24 | Choosing a language | partial, no autostart | Settings shows "Language · English" under Appearance; tap → "Language" with back and Done, System checked with "English, from your iPhone", then Deutsch, English, Español… in their own names; tap Español → the check moves, the title reads "Idioma", back reads "Ajustes"; back → "Idioma · Español", "Ajustes", "Aspecto"; Done → Today reads "Hoy"; screenshot |
| E25 | It survives a relaunch | after E24, `language: nil` | The app launches in Spanish by itself ("Hoy"); Settings › Idioma › System → English at once; relaunch with `language: nil` → English |
| E26 | Fit and direction | partial, `language: de` / `ar` | Today, flow step 3, Calendar, Settings and the language list each pass Apple's audit (clipped text, contrast, hit areas) in German and in Arabic; Arabic mirrors (Today, the first tab, sits right of Calendar); German Settings in AX XXXL, screenshots for the eye (values under labels, long words hyphenated); screenshots of each. In German only, "may be clipped" on a word of 13 letters or more is set aside: iOS hyphenates it |
| E27 | iPhone language, nothing chosen | partial, `language: es` | Today reads "Hoy"; Settings reads "Idioma · Español"; the picker has System checked with "Español, de tu iPhone"; English stays listed as "English" |

### Changed end-to-end tests
- E12: the Settings sheet now has a Language row between Appearance and Daily question; the screenshot changes, the
  assertions don't.
- E13 (accessibility walk): Settings is audited with the Language row, and the picker is audited in light, dark and
  AX XXXL (14 rows in a scrolling list).

## 3. Manual checks (device or simulator)
- iOS Settings › Apps › TIL › Language shows the language chosen in the app, and choosing one there is what the app
  shows after iOS relaunches it.
- The daily reminder arrives in the chosen language after a switch, without turning it off and on.
- Arabic and Hebrew by eye on a device: the swipe-to-delete reveals from the left, the three-part day ring reads in
  mirror, the lock-screen preview in step 3 is right-aligned.
- VoiceOver on the picker: each language is pronounced in itself.
- A run of the translate job: the first push after this one finds nothing missing and skips LibreTranslate; a push
  with a new string starts it, restores the models from the cache, commits the translation, and TestFlight builds from
  that commit. The TestFlight build opens in Spanish on a Spanish iPhone.

## 4. Pass criteria and reporting
All of `TILTests` and `TILUITests` pass on a fresh "TIL iPhone 17 Pro" simulator (iOS 26), the unit layer also in CI
after the translate job; the script tests pass in the `check` job. Findings with fixes go in `TEST_REPORT.md`
next to this file.
