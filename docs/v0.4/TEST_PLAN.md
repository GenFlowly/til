# TIL v0.4 — test plan: a simpler Today

The v0.2 and v0.3 plans still run in full; this plan covers the new Today and the existing tests it changes. Same
layers and setup: Swift Testing for models on the real SQLite store (in memory), XCTest UI tests on a fresh database
per test with the clock frozen at Friday 11 December 2026, 8:30 pm Los Angeles.

## Strategy

The risk is not storage (nothing about saving changes) but what Today chooses to show, so most checks sit on the view
model, where every state can be set up exactly and checked fast:

| Risk | Where it is caught |
|---|---|
| Wrong next action (title, detail, or the step the flow opens at) | `TodayViewModelTests` for every combination; one UI test per state taps it |
| Week dots count the wrong days (off by one, today, misses, midnight) | `TodayViewModelTests` with chosen complete days; UI checks the VoiceOver value |
| Answers lose edit, delete or undo in the new card | Existing E6–E9 keep running; E22 deletes on Today itself |
| A removed control is still reachable twice (Add rows, streak pill) | UI asserts their absence on Today and their presence in the Calendar day view |
| Contrast, hit targets, Dynamic Type of the new pieces | `AccessibilityColorTests` pairings; Apple's audit on Today before writing, partly written and complete, in light, dark and AX XXXL |

States under test, with the seed that produces each:

| State | Seed | Today shows |
|---|---|---|
| Before writing, promise unanswered | `streak`, no autostart | Week 6 of 7, check card, "Then write today" |
| Before writing, promise answered | `streak` + tap Partly | "Yesterday's promise: Partly", "Write today" |
| Partly written | `partial` | Week 6 of 7, "Finish today · One question left", Accomplished and Fell short, "Tap a line…" |
| Complete | flow finished | Week 7 of 7, three sections, no Write row, "Noted. Tap a line…" |

## 1. Unit and integration

### Today (`TodayViewModelTests`, new)
- Week: seven days ending today, oldest first; a complete day, a missed day and an open today get the right state;
  today turns complete once its third section is written; the summary reads "6 of 7 complete"; a new journal is
  "0 of 7 complete"; after midnight the week moves on with the clock.
- Next action: nothing written with an unanswered promise → "Then write today"; answered or no promise → "Write today";
  detail follows the timebox (3 → "about three minutes", 5, 10, off → "Three questions"); one or two sections written →
  "Finish today" with "Two questions left" / "One question left" and the flow opening at the first unwritten section
  (not always the next one); complete → none; a past day → none.
- Answered check: none until answered, then the answer; none on a day without a promise.
- Written sections: only sections with answers, in template order; deleting a section's last answer drops it and
  brings the next action back; undo restores both.
- Footnote: none on an empty day, "Tap a line to change it." when partly written, "Noted. Tap a line to change it."
  when complete.
- Answer text on Today: "Done when" reads as a sentence ("Done when the ticket has a PR by 3pm."), without a doubled
  full stop; other answers read as written.

### Changed
- `DayViewModelTests.todayOffersAddRowsAndThePromiseCheck`: no streak number; the week and answered check instead.
  Add rows and "Add more" stay tested for a day opened from Calendar.
- `DayEntryTests`: `TomorrowPromise.doneWhenSentence(for:)` used by Today and the promise card.
- `SettingsTests` (T7, default countdown 3 minutes): a new settings store has a 3 minute timebox, and an unknown
  stored value falls back to 3. Showing the default never saves it, so a person who never chose gets 3, and a stored
  choice (Off, 3, 5 or 10) is kept. Persistence across launches uses 10, since 3 is now the default.

## 2. End to end (UI, `TodayUITests`, new)

| ID | Scenario | Seed | Checks |
|---|---|---|---|
| E19 | Before writing | streak, no autostart | Week "6 of 7 complete"; promise card with Yes / Partly / No; Write row "Then write today", "Three questions, about three minutes"; no Add rows, section headers or streak pill; Partly → "Yesterday's promise: Partly" and "Write today"; the Write row opens the flow at "1 of 3" without asking the promise again |
| E20 | Partly written | partial | "Finish today", "One question left"; Accomplished and Fell short shown, Tomorrow not; answers keep their values; "Tap a line to change it."; the Write row opens the flow at "3 of 3"; accessibility audit |
| E21 | Complete | partial, then finish the flow | No Write row; Tomorrow shown with the promise and "Done when"; week "7 of 7 complete"; "Noted. Tap a line to change it." |
| E22 | Deleting on Today | partial | Full swipe deletes "What prevented it"; swipe Delete on the cause and "Intended" empties Fell short, which disappears, and the Write row says "Two questions left"; Undo brings the last one back |
| E23 | Timebox reaches the Write row | streak, no autostart | "Three questions, about three minutes" by default; Settings › Timebox Off, Done → Today's Write row says "Three questions"; 10 min → "Three questions, about ten minutes" |

### Changed end-to-end tests
- E1 (T7): the flow's countdown starts at 3:00 (was 5:00).
- E12 (T7): Settings shows 3 min by default; choosing 10 min shows 10:00 in the flow and is still chosen after a
  relaunch. It chose 3 min before, which is now the default and so could not show the choice reaching the flow.
- E2: Today after the flow shows the week "1 of 7 complete" and no Write row (was the 1-day streak pill and no Add row).
- E5: "Finish today" opens the flow at step 3 (was the Tomorrow Add row); afterwards the week is "7 of 7 complete".
- E11: Today's week "6 of 7 complete" (was "12-day streak"); today opened from Calendar still has Add rows.
- Calendar and Settings tests that reached the flow from Today's Add row use the Write row.
- E13 (accessibility): Today before writing is audited in a launch of its own (closing the flow to reach it changes the
  simulator's keyboard state for the walk's flow audits), then the walk runs as before and audits Today complete.
  Light, dark, AX XXXL.

## 3. Manual checks (device or simulator)
- VoiceOver on Today: the week reads "Last 7 days, 6 of 7 complete"; the Write row reads its title and detail as one
  button; answers read their field ("Outcome, Shipped the fix"), not only the text.
- Midnight with Today open: the week shifts and the Write row returns for the new day.
- Dark mode and the largest text size by eye: the check card's buttons stack, the week dots scale, nothing clips.

## 4. Pass criteria and reporting
All of `TILTests` and `TILUITests` pass on a fresh iPhone 17 Pro simulator (iOS 26), unit layer also in CI. Findings
with fixes go in `TEST_REPORT.md` next to this file.
