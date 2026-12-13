# TIL v0.2 — test plan

Two layers, both run with `xcodebuild test` on an iOS 26 simulator (CI runs the unit layer before every TestFlight
upload; the UI layer runs locally and before each release):

| Layer | Framework | Where | What it proves |
|---|---|---|---|
| Unit and integration | Swift Testing | `TILTests` | Model rules, SQLite store and migration on real files, journal rules, view models, settings, export, colour contrast |
| End to end | XCTest UI | `TILUITests` | The real app on a fresh database with a frozen clock (Friday 11 December 2026, 8:30 pm, Los Angeles) |

Every UI test gets its own database (`-til-db`) and its own settings suite (`-til-defaults`), so tests never share state.

## 1. Unit and integration

### Model (`DayEntryTests`)
- A section is filled by any of its fields; legacy "learnt" fills Fell short.
- Complete only when all three sections are filled; empty when no field has text.
- `normalized` trims whitespace, drops blank values and unknown causes.
- Tomorrow's promise sentence for trigger + action, action only, trigger only, and with "done when".

### Store (`SQLiteEntryStoreTests`)
- v2 round trip for every field and the promise check, including awkward text (quotes, emoji, SQL, CJK).
- Saving replaces the whole day; blank values are never stored.
- First completion is reported once, even after the day is edited back to complete.
- Complete days need all three sections.
- Date ranges, earliest day, concurrent saves.
- Every save queues a v2 outbox snapshot; `markSynced` clears it.
- **Migration**: a v1 database file written with the v0 schema migrates to v2 on open. Accomplished → outcome,
  improvement → action, learnt → learnt, bullets joined with "; " in their original order. v1-complete days stay
  complete; streaks are unchanged; the migration runs once.

### Journal (`JournalTests`)
- Saves bump `revision` and feed memory.
- Future days are refused.
- Today is writable; a note started before midnight still saves after it.
- Past day with an entry: editing and deleting fields succeed; adding a field is refused; an empty past day is refused;
  `restoring` (undo) is allowed.
- Yesterday's promise; month stats (days complete, promises kept, top blocker); store errors surface.
- Demo data gives a 12-day current streak and a 21-day longest streak.

### View models
- `EntryFlowViewModelTests`: starting step (first empty section), promise check shown only when yesterday made a
  promise and it isn't answered yet, Return/Next moves between fields and steps, autosave on step change and on
  dismiss, cause chips toggle, Saved summary text (complete vs partial), timer text for each timebox.
- `DayViewModelTests`: rows per section (promise row combines if/then), edit commits, clearing a value deletes it,
  delete then undo restores, copy text, add rows only on today, past-day empty state.
- `CalendarViewModelTests`: months newest first back to the first entry, cells (today, future, filled sections),
  streak line, pattern strip values.
- `SettingsTests`: defaults, persistence across instances, appearance mapping, daily question schedules on grant,
  turns itself back off on denial, cancels when switched off, timebox options.
- `ExportTests`: Markdown contains every day newest first with section headings and the promise.
- `LaunchOptionsTests`: every launch argument.
- `AccessibilityColorTests`: WCAG AA for every text and graphic pairing in light and dark, including
  `accentDestructive`.

## 2. End to end (UI)

| ID | Scenario | Seed | Checks |
|---|---|---|---|
| E1 | First launch opens the entry flow | none | Flow visible, cursor in Outcome, step "1 of 3", timer 5:00, no promise card |
| E2 | Full flow | none | Outcome + Return → What helped; Next → step 2; cause chip; step 3 blanks; Done → "Noted.", "Day 1 kept"; Close → Today shows every field, ring 3 of 3, 1-day streak |
| E3 | Yesterday's promise | streak | Promise card with yesterday's if-then; "Partly" collapses it to "Yesterday's promise · Partly" |
| E4 | Swipe away keeps writing | none | Type outcome, swipe the sheet down → Today shows it; relaunch → still there; flow doesn't reopen |
| E5 | Add row opens the right step | partial | Today's Tomorrow section Add row → flow at step 3 |
| E6 | Swipe to delete with undo | streak | Calendar → Dec 10 → swipe "What helped" → Delete → row gone, toast → Undo → row back |
| E7 | Full swipe deletes | streak | Full swipe on a row deletes it |
| E8 | Long press menu | streak | Long press → Copy and Delete; Delete removes the row |
| E9 | Tap to edit in place | partial | Tap Today's outcome, change text, Return → saved, survives relaunch |
| E10 | Past day rules | streak | Past day has no Add rows; a missed day says "Nothing written" |
| E11 | Calendar | partial | Streak line "12-day streak · longest 21", strip values, December then November, opening a day, Today button |
| E12 | Settings | none | Gear opens Settings; Dark sticks after relaunch; timebox 3 min shows 3:00 in the flow |
| E13 | Accessibility audit | partial | Apple's audit on Today, flow steps, Saved, day view, Calendar, Settings — light, dark, AX XXXL |

## 3. Manual checks before release
- Notification permission prompt, notification at the chosen time, tapping it opens the flow (simulator).
- VoiceOver: swipe actions read as "Delete", rows read label and value.
- Export opens the share sheet with a `.md` file.

## 4. Reporting
Findings from running this plan, with fixes, go in `TEST_REPORT.md` next to this file.
