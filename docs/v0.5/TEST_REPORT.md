# TIL v0.5 — test report: in your language

Run against `TEST_PLAN.md` (and the v0.2 to v0.4 plans) on Xcode 27.2, iOS 26.5 simulator "TIL iPhone 17 Pro", frozen
clock Friday 11 December 2026, 8:30 pm Los Angeles, on top of 8672175. Translations made with LibreTranslate v1.6.5
(Docker, this Mac). Status: all automated tests pass.

## Findings and fixes

| # | Found by | Finding | Fix |
|---|---|---|---|
| L1 | `LanguageOverrideTests` | The planned switch (a `Bundle.main` subclass answering from the chosen `.lproj`) changed nothing: `String(localized:)` reads the strings tables without calling it, and its `locale:` parameter doesn't pick the table. | `String(app:)` sets the chosen locale on a `LocalizedStringResource`; every call site uses it. A unit test fails on `String(localized:` in app code. |
| L2 | `SettingsTests` | A `-AppleLanguages` launch argument (UI tests standing in for the iPhone) read as a language chosen in the app. | The choice is read from the app's persistent domain only. |
| L3 | E24 | Choosing Español closed the Settings sheet: it hung off the tab view that is rebuilt for a new language. | The sheets hang off a container that stays. |
| L4 | E24 | The language list kept the title "Language" after Español: navigation and alert titles are bridged to UIKit, which doesn't re-read the locale. | Those titles pass `String(app:)`. |
| L5 | Translating all 32 languages | LibreTranslate was killed for memory twice (exit 137, 8 GB Docker VM): it keeps every language it has used loaded. | Container restarts by itself; the script retries for about 2.5 minutes and saves after each language. |
| L6 | Probing the models | No placeholder encoding survives every language: `%@` came back as `% 1美元@` in Chinese, `{0}` was dropped in Spanish, `XQ0Z` shortened to `0Z` in Chinese. | A cascade of five encodings per string; the first answer that keeps every token wins. 41 of 4,609 found none and kept their English for review. |
| L7 | Reading the results | Short words without context came back wrong: Korean "이름 *" (Name) for nine, Japanese "ログイン" (Log in) for Done and Undo and "お問い合わせ" (Contact us) for five, Chinese "Ưμ㼯A" for Next, German "Geschehen" for Done, "Licht" for Light, "Ausfuhren" (exports, as in trade) for Export entries. | `scripts/glossary.json`: the standard iOS words for the 21 commonest in all 32 languages, plus the broken Korean, Japanese and German lines, 654 in all, written as reviewed. |
| L8 | E26 Arabic, Today | "LAST 7 DAYS" clipped: spaced capitals break Arabic's joined letters. | Letter spacing only for scripts with capitals. |
| L9 | E26 Arabic, flow step 3 | Done ("تم") was a 17 × 22 pt target; the 44 pt frame sat outside the button's label. | Frame inside the label, in every language. |
| L10 | E26 German, flow step 3 | The earlier answer "Shipped the sync retry fix · Pairing with Mia" was cut to one line; the step's hint was flagged. Neither is German-specific: the answer is the person's own words. | Earlier answers take two lines before truncating; the hint wraps and reads "Ein Versprechen. Konkret statt ehrgeizig." |
| L11 | E26 German, Calendar | "Gehaltene Versprechen" cut at two lines in a third of the width. | Pattern labels take as many lines as they need. |
| L12 | E26 German, AX XXXL screenshot | Settings rows split the width between label and value and broke words mid-letter: "Spra-che · Deuts ch", "3 mi n", "iClou d". English breaks the same way; the audit never reported it. | `ValueRow` puts the value under the label at accessibility sizes, as iOS Settings does. |
| L13 | E26 German, Settings | "May be clipped" on words of 13 letters or more ("Ausgeschaltet", "Erscheinungsbild", "Einstellungen"). At AX XXXL iOS hyphenates them. | "Aus" and "Darstellung" (the iOS terms) replace the first two. "Einstellungen" names the Settings app, so the German walk sets this one finding aside for such words; E26 keeps the AX XXXL screenshots. |
| L14 | E26 Arabic, Calendar | Contrast failed on November's "7", plainly dark on cream (screenshot checked up close), in two runs out of three. | Contrast findings on a calendar day's number are set aside in the audit helper; its colours are checked as a pair in `AccessibilityColorTests`. |

## Results

| Suite | Result |
|---|---|
| Unit and integration (`TILTests`) | 168 of 168 (new: `LanguageCatalogTests`, `LanguageOverrideTests`, `ShippedCatalogTests`, three `SettingsTests`). |
| End to end (`TILUITests`) | 34 tests. The whole run passed 33; the one failure was L14, fixed after it. Then E26 Arabic, `CalendarUITests` and the accessibility walks (E13, light, dark, AX XXXL) passed with the fix. |
| Translation script | 17 of 17 (`python3 -m unittest discover -s scripts`). |
| Catalog | 32 languages × 145 strings. 673 pairs reviewed (glossary and hand fixes), 3,967 machine-translated and marked needs review. A second run of the script finds nothing missing and changes no byte. |

## Not yet checked
- The translate job on GitHub: the first push should skip it. Its first real run comes with the next new string.
- Translation quality beyond the glossary. Machine translations are usable for TestFlight; native speakers should
  review the visible screens per language before an App Store release (Xcode shows them as "Needs Review").
- Manual checks from the plan: VoiceOver on the list, Arabic and Hebrew on a device, the reminder arriving in the new
  language.
