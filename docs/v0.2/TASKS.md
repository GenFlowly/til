# TIL v0.2 — tasks

Source of truth for the design: Figma file **TIL**, Screens page (rows: light, dark, day view light, day view dark) and the
"Entry Flow" and "Day view, Calendar, Settings" sections on the Components page. Explorations that led here live on the
design canvas artifact. Status: `[ ]` to do, `[x]` done, `[-]` deferred.

## What changes

v0 asked three free-form prompts (learnt, accomplished, improvement) as bullet lists on one editor page. v0.2 follows the
daily template:

1. **Accomplished** — outcome, what helped.
2. **Fell short** — what I intended, the cause (planning / distraction / energy / skill / dependency), what prevented it.
3. **Tomorrow's promise** — if [trigger] then I will [action]; done when [measurable result].

Plus yesterday's promise check (Yes / Partly / No), a 5-minute timebox, a daily question notification, per-field
swipe-to-delete with undo, a calendar with a pinned month-patterns strip, and a Settings sheet with appearance.

## Tasks

### T1 Model `[x]`
- `EntrySection` (accomplished, fellShort, tomorrow), `EntryField` (outcome, helped, learnt (legacy), intended, cause,
  prevented, trigger, action, doneWhen), `Cause`, `PromiseCheck`, `TomorrowPromise`.
- `DayEntry` holds one text value per field plus the promise check. A section is filled when any of its fields has text;
  a day is complete when all three sections are filled.
- Accept: model unit tests for filled sections, completeness, normalisation, promise sentence.

### T2 Storage v2 and migration `[x]`
- Schema v2: `fields (day_key, field, value, created_at, updated_at)`, `days.promise_check`.
- Migrate v1 bullets without losing a word: accomplished → outcome, improvement → action ("I will"), learnt → a
  read-only "Learnt" field under Fell short. Bullets join with "; ". Days complete in v1 stay complete, so streaks
  survive. The v1 `bullets` table is left in place.
- Outbox snapshot v2 (`schema`, `fields`, `promiseCheck`).
- Accept: migration test on a real v1 database file; v2 round trip; outbox payload.

### T3 Journal rules `[x]`
- Today is fully writable. Past days that already have an entry can be corrected (edit or delete fields) but never
  gain new fields, and an empty past day can't be filled in, so a missed day stays missed. Undo may restore.
- Yesterday's promise; month stats (days complete, promises kept, top blocker).
- Accept: journal integration tests for each rule.

### T4 Design system `[x]`
- Day ring segments clockwise from 12 o'clock: Accomplished, Fell short, Tomorrow.
- New pieces: section header, field row, cause chip, choice button, answered row, promise card, timer ring, progress
  dots, step bar, blank, toast, pattern strip, header buttons. `accentDestructive` colour (light #B42318, dark #D93B32).
- Remove v0 pieces (prompt tile, section marker, bullet text, week card, stat view).
- Accept: WCAG AA colour tests cover the new colour.

### T5 Entry flow `[x]`
- Opens on launch (and from the daily notification) when today has nothing written, cursor already in the first field.
- Step 1 Accomplished, with yesterday's promise check on top when there is one; step 2 Fell short with cause chips;
  step 3 Tomorrow as If / then I will / Done when blanks; Saved screen ("Noted.") with a calm acknowledgement.
- Step bar above the keyboard ("1 of 3", Next / Done); Return moves to the next field.
- Autosaves on every step change and when swiped away, so nothing is lost.
- Timebox countdown from Settings (off, 3, 5 or 10 minutes); it never blocks.
- Accept: view model tests; UI tests for the full flow, promise check, autosave on dismiss.

### T6 Day view (Today tab and any past day) `[x]`
- Grouped list, one row per field. Tap a row to edit it in place. Swipe left reveals Delete; a full swipe deletes.
  Long press offers Copy and Delete. A toast offers Undo for five seconds.
- Today: empty sections show an Add row that opens the flow at that step; yesterday's promise check card.
- Past days: empty sections say "Nothing noted"; a day with nothing written says so.
- No Edit button and no Edit swipe action: tapping is editing.
- Accept: view model tests for edit, delete, undo; UI tests for swipe, full swipe, long press, undo, inline edit.

### T7 Calendar `[x]`
- Header: "Calendar", streak line, Today button, settings gear. No day-summary card.
- Pinned pattern strip for the current month; months scroll beneath it, newest first, back to the first entry.
- Tap a day to open it. Accessibility text sizes get a list instead of the grid.
- Accept: view model tests for months and stats; UI tests for strip values, months, opening a day.

### T8 Settings `[x]`
- Sheet from the calendar gear. Appearance System / Light / Dark, applied app-wide and remembered.
- Daily question: on/off and time; asks permission, then schedules a repeating local notification
  ("What did you ship today?"). Tapping it opens the entry flow.
- Timebox length. Export every entry as a Markdown file through the share sheet.
- Accept: settings tests with a fake scheduler; UI test for appearance and timebox.

### T9 Demo data and launch options `[x]`
- Seeds in the new format with promise checks and causes, so streaks (12 current, 21 longest) and month stats are
  meaningful. `-til-defaults <suite>` isolates settings per test run; `-til-no-autostart` keeps the flow closed.

### T10 Remove v0 UI `[x]`
- Old Today screen, bullet editor, prompt switcher, Day complete screen, week card.

### T11 Tests `[x]`
- Unit and integration (Swift Testing) and end-to-end UI tests (XCTest) per `TEST_PLAN.md`, plus Apple's
  accessibility audit on every screen in light, dark and the largest text size.

### T12 Docs and version `[x]`
- README for the new template and architecture; `MARKETING_VERSION` 0.2.

### T13 Release `[x]`
- Commit, push to `development`, follow the iOS TestFlight workflow to a successful upload.
- Done: commit 8f3c8e6, workflow run 49064589676, version 0.2 build 2 uploaded to App Store Connect.

## Deferred

### D1 Lock-screen widget `[-]`
The template asks for a lock-screen widget showing tomorrow's if-then. A widget runs in its own extension, which can only
read the promise through an App Group shared with the app. App Groups have to be created in the Apple Developer portal
(the App Store Connect API used by CI can't create them), and the extension needs its own bundle ID and provisioning
profile, which the TestFlight lane doesn't sign today. Shipping it now would break the TestFlight pipeline.

To unblock: create the App Group `group.com.genflowly.til` and the bundle ID `com.genflowly.til.widget` in the portal,
enable the App Group on both IDs, then add the widget target and a second profile to `fastlane/Fastfile`. The design is
ready (Figma component "Lock Screen Widget", marked deferred).
