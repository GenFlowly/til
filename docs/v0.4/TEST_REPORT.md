# TIL v0.4 — test report: a simpler Today

Run against `TEST_PLAN.md` (and the v0.2 and v0.3 plans) on Xcode 27.2, iOS 26.5 simulator, frozen clock Friday
11 December 2026, 8:30 pm Los Angeles, on top of 0a691c1. Status: all automated tests pass on the "TIL iPhone 17 Pro" simulator.

## Findings and fixes

| # | Found by | Finding | Fix |
|---|---|---|---|
| T1 | E20 accessibility audit | The cause chip alone on a wide Today row failed contrast: the audit read the pale capsule as the foreground on white. | On Today the chip is outlined, without the tint fill (code, Figma Answer Line, canvas). |
| T2 | E20 screenshot | One-line answers on Today were 58 pt tall: the Delete button and its caption behind each row set the row's height. | The actions behind a row take the row's height; the caption shows only on rows of 52 pt or more, so the calendar's day view keeps it. |
| T3 | Accessibility audit, Today complete, light and dark | "TOMORROW'S PROMISE" inside the answers card was flagged as text that may clip at larger sizes; it starts 12 pt further right than on the day view. | Today's card names the section "Tomorrow", as the approved mock did. Passed. |
| T4 | Designing the week dots | A missed day at 45% secondary would be about 1.9:1, below 3:1 for graphics. | Full-strength secondary ring (code, Figma, canvas). |
| T5 | E13 light and dark, flow step 2 | On the default "iPhone 17 Pro" simulator the on-screen keyboard is hidden (hardware keyboard mode), both empty flow fields grow to two lines, and the audit flags "WHAT PREVENTED IT". Not caused by v0.4: 0a691c1 fails the same way on that simulator. | Not fixed in the app. Run the UI suite on a simulator that shows the software keyboard ("TIL iPhone 17 Pro"), where it passes. The audit helper now attaches a screenshot when it fails. |

## Results

| Suite | Result |
|---|---|
| Unit and integration (`TILTests`) | All pass (152 test functions, 13 new). |
| End to end (`TILUITests`) | 29 of 29 on "TIL iPhone 17 Pro" (5 new in `TodayUITests`). On the default "iPhone 17 Pro" simulator, 27 of 29: the two failures are T5. |
| Whole run (`xcodebuild test`) | 181 of 181, `final-run2.xcresult`. |
| T7, default countdown 3 minutes | Unit 153 of 153 with T7 alone. With the localization work (T8) on top, the whole run passed: 169 unit and 29 UI tests on "TIL iPhone 17 Pro". |
| T8, every string ready for translation | Whole run passed: 169 unit (3 new in `LocalizationTests`) and 29 UI tests on "TIL iPhone 17 Pro". English text unchanged: every existing copy assertion passes as written. |
