# TIL v0.2 — test report

Run against `TEST_PLAN.md` on Xcode 27.2, iOS 26.5 simulator (iPhone 17 Pro), frozen clock Friday 11 December 2026,
8:30 pm Los Angeles. Status: complete.

## Bugs found and fixed

| # | Found by | Bug | Fix |
|---|---|---|---|
| B1 | Manual run (simulator) | Step 2: the cause chips sat below both text fields, so the keyboard hid them while typing. | Chips moved above the fields under a "Cause" label (code and Figma). |
| B2 | Accessibility audit (E13) | The entry flow's root used a `Group`, which handed its accessibility identifier and Escape action to every child; "1 of 3" and the timer became too-small actionable targets. | A real container element carries the Escape action; no identifier on the root. |
| B3 | Accessibility audit (E13) | "Did it happen?" and the Yes / Partly / No buttons reported partial Dynamic Type support: `ViewThatFits` swapped them for copies at larger sizes. | One set of views whose layout switches with the text size. |
| B4 | UI test (E13, AX XXXL) | The promise buttons had the same identifiers on Today (behind the sheet) and in the flow. | Identifiers prefixed `flow.` and `day.`. |
| B5 | Implementation review | Small caps labels in accent colours measured 3.95–4.43:1 in light mode, below WCAG AA for text. | Labels use text colours; accents stay on dots, rings, bars and underlines (code and Figma). |
| B6 | Accessibility audit (E13, AX XXXL) | The one-line answered rows in the flow ("Shipped the fix · Pairing") truncated at accessibility text sizes. | They wrap at accessibility sizes and stay one line otherwise. |
| B7 | Accessibility audit (E13) | The timebox countdown updates every second, so it is treated as live, and at 18 pt tall it was a too-small target. | 44 pt minimum height, marked as frequently updating; the question's top padding absorbs the height. |
| B8 | Screenshot review (E6) | The system List swipe kept the swiped row white with a square edge; the approved design (and your request) is for the swiped row to change background like Reminders. SwiftUI's swipe actions expose no swipe state to style it. | Custom swipe row: ring/track fill and rounded trailing corners while swiped, round Delete button, capsule that follows a full swipe and deletes on release with a haptic. Built on a horizontal scroll view so vertical scrolling is unaffected; long press and the VoiceOver Delete action stay. |
| B9 | Accessibility audit (E13) | The Saved heading "Noted." was reported as not human-readable. | Spoken label "Noted. Your entry is saved." |
| B10 | Accessibility audit (E13) | Calendar: the Today button and pattern numbers failed contrast. Their drop shadows sat on the whole view in the text colour, so the text carried a halo. | Shadows moved to the capsule and card shapes, in neutral black. |
| B11 | Accessibility audit (E13, AX XXXL) | Calendar: older month titles reported partial Dynamic Type support. The lazy stack dropped them from the accessibility tree as text grew. | Months live in a plain stack; there are only a few. |
| B12 | Accessibility audit (E13, AX XXXL) | Calendar: the streak line ("13-day streak · longest 21") clipped at accessibility sizes. | It wraps instead. |
| B13 | Accessibility audit (E13, light) | Settings: the system Form drew section headers and footers in its own grey, which nearly failed contrast on the warm canvas, and its Export row only partly followed Dynamic Type. | Settings rebuilt as cards on the canvas, as in Figma: caps labels and footnotes in the app's text colours, every row a 48 pt minimum. |
| B14 | Accessibility audit (E13, dark) | Calendar: the weekday letters above each month were hidden from VoiceOver. | Each letter is read as its full weekday name. |
| B15 | Screenshot review (E12) | Settings: the countdown menu announced only its current value ("5 min") with no name. | Read as "Countdown while writing, 5 min". |
| B16 | Manual check (notification) | **Crash.** Tapping the daily-question notification aborted the app. The async notification handler finished on a background thread, and UIKit requires the tap's completion on the main thread. | Completion-handler versions of both notification handlers; the tap is routed and completed on the main queue. Tapping now opens the entry flow from the background and with the app open. |
| B17 | Screenshot review (manual check) | "Did it happen?": the Yes / Partly / No buttons broke mid-word ("Ye s", "Par tly") at the default text size, in the flow and on Today. The row's spacer took the spare width and squeezed the buttons. | Side by side the buttons keep their natural width; at XXL and larger, whole buttons wrap to the next line. |

Test-code fixes found along the way (the app was right): the full-flow test looked up `flow.doneWhen` instead of the
stored identifier `flow.done_when`; the audit read contrast for text scrolled outside the window, which can't be
measured from pixels, so such readings are now skipped like those under the keyboard; the settings test read the
countdown's length from its label, and now reads it from its value (B15); and every audit now waits for the screen
to stop scrolling first. In one release-candidate run at the largest text size, the step 2 audit reported contrast
for yesterday's answer at its position before the step scrolled to the focused field, over the cause chips. The
screenshot shows the scroll already finished, so the audit had paired old element frames with new pixels. The
calendar test typed the whole promise and three Returns in one burst; in one run the last Return arrived before focus
had moved and was lost, so it now types one field at a time like the flow tests.

One audit finding is set aside in test code rather than fixed. In dark mode only, the Calendar audit reported
"Potentially inaccessible text" with no element attached, both before and after B14. The screenshot shows the last
row of November fading under the floating tab bar's scroll-edge effect; those day numbers belong to cells that carry
full labels ("November 29, 2026, Complete"). The audit helper now skips findings of this kind only when they have no
element and the screen has a tab bar. Every finding tied to an element is still reported on every screen. Worth
re-checking by hand with VoiceOver on a device.

## Results on the final code

| Suite | Result |
|---|---|
| Unit and integration (`TILTests`) | 109 of 109 passed. |
| End to end (`TILUITests`) | 17 of 17. The last full run passed 16; the 17th failed on the typing race above, which was fixed and then passed three runs in a row. The three accessibility audits passed two extra runs each. |

## Manual checks (TEST_PLAN §3)

Driven on the simulator with a throwaway UI test and `xcrun simctl push` from the Mac, kept out of the suite because
it needs the Mac to send the push.

| Check | Result |
|---|---|
| Notification permission prompt | Shown on first switching on "Ask me every day"; Allow reveals the time row. |
| Tapping the notification opens the flow | Passes from the background and with the app open, after the B16 fix. Before it, the app crashed. |
| Notification at the chosen time | Not checked against a clock. Unit tests cover that switching on schedules the chosen time, switching off cancels, and a refusal schedules nothing; the system's repeating trigger itself is untested. |
| Export | The share sheet opens with "TIL entries.md". |
| VoiceOver reads "Delete" on rows | Not checked with VoiceOver. The rows expose a named Delete action and long press offers Copy and Delete, which UI tests cover. Worth a pass on a device. |

