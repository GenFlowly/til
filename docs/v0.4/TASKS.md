# TIL v0.4 — a simpler Today

Today showed four prompts at once (yesterday's check plus three empty "Add" cards), repeated each answer's section
under a field label, and counted a streak that resets after one miss. v0.4 shows only the next action, one card of
answers, and the last seven days. Design approved on the artifact canvas
(https://claude.ai/artifact/EeESYdFSxFs7bprLpZMfXS, "Today · one thing at a time") on 2026-12-13; options B and C were
rejected and removed. Status: `[ ]` to do, `[x]` done, `[-]` deferred.

Why this shape, from habit research:
- One next action: fewer visible choices make starting easier (Hick's law; Fogg, Behaviour = Motivation × Ability × Prompt).
- Yesterday's if-then stays first: implementation intentions roughly double follow-through (Gollwitzer & Sheeran, 2006).
- Seven day-dots instead of a resetting streak: self-monitoring works (Michie's taxonomy, BCT 2.3), while a broken counter
  invites drop-off; one missed day does not derail a habit (Lally et al., 2010).
- An acknowledgement on the same screen right after writing: rewards work when they are immediate (Wood & Neal, 2007).

### T1 Design `[x]`
- Canvas: "Today · A One thing at a time" and "Today · A After writing", marked chosen; B and C deleted.
- Figma (Screens): Today · before writing, Today · partly written, Today · complete, each light and dark. The old
  Today · not started and Today · complete frames are gone; Entry, Calendar and Settings moved one slot right.
- Figma (Components › Today): Week Dot (Complete, Missed, Today), Week Strip, Promise Check Card, Write Row, Answer Line
  (Text, Promise, Done when, Chip), and Icon/Pencil.

### T2 Today header `[x]`
- "Today", the date, and the last seven days as dots, oldest first: complete (accent), missed (secondary ring, 3:1),
  today dashed until complete. VoiceOver: "Last 7 days, N of 7 complete". Replaces the streak pill on Today; the
  Calendar keeps its streak line. `StreakPill` is removed.

### T3 Before writing `[x]`
- Yesterday's promise and Yes / Partly / No in one card, buttons full width (stacked at large text sizes).
- Once answered: one line, "Yesterday's promise: Kept" with the answer in bold.
- One Write row opens the entry flow at the first section with nothing written: "Then write today" under an unanswered
  check, "Write today" otherwise, with "Three questions, about N minutes" from the timebox ("Three questions" when it is
  off); "Finish today" with "One question left" or "Two questions left" once something is written. Hidden when the day
  is complete. No per-section Add rows and no empty section cards on Today.

### T4 After writing `[x]`
- One card with only the written sections, each under its section header ("Tomorrow" here rather than "Tomorrow's
  promise", as in the approved mock); answers without field labels (VoiceOver still reads the field), the promise in
  bold, "Done when …" in secondary text, the cause as its chip.
- Tap to edit in place, swipe or long press to delete with undo, unchanged. Removing a section's last answer removes the
  section and brings the Write row back. The cause chip is outlined here (no tint), and the Delete button behind a row
  takes the row's height, with its caption only on rows tall enough for it (TEST_REPORT T1–T3).
- Footnote: "Tap a line to change it."; "Noted. Tap a line to change it." once the day is complete.

### T5 Unchanged on purpose `[x]`
- The entry flow, its promise check and its "Day N" pill; a day opened from Calendar (today included) keeps the grouped
  day view with field labels and Add rows, which is also where an unasked answer (such as "What helped") on a complete
  day can still be added.

### T6 Tests and docs `[x]`
- `TEST_PLAN.md` next to this file; findings in `TEST_REPORT.md`. README describes the new Today.
- `MARKETING_VERSION` stays 0.3 until the owner starts the next TestFlight version.

### T7 Default countdown 3 minutes `[x]`
- Why: the App Store listing now promises a three-minute review, so the entry flow counts down from 3:00 unless
  Settings says otherwise.
- `AppSettings.defaultTimebox` is 3 (was 5). Settings still offers Off, 3, 5 and 10 minutes.
- Existing choices kept: the length is saved only when someone picks one. A person who never changed it gets 3 minutes;
  a person who picked a length, 5 included, keeps it.
- Tests: `SettingsTests`, E1 (3:00), E12 (10 min now, since 3 is the default), E19 and E23 ("about three minutes").
  README and `TEST_PLAN.md` say three minutes.

### T8 Every string ready for translation `[x]`
- Why: no copy was localizable. SwiftUI literals would have reached a catalog, but most copy is built as `String` in
  models and view models, plurals were picked by hand, and spelled-out numbers used the region's language next to
  English words ("Drei questions left").
- `TIL/Localizable.xcstrings`, English only, holds all 145 strings. Copy outside SwiftUI literals goes through
  `String(localized:)`; component parameters stay `String` because some carry what the person wrote.
- Counts use the catalog's plural forms ("1 day so far", "Blocker · 1 day"). Number words come from `NumberWords`,
  which spells in the app's language and lets the count pick the noun's form ("One question left").
- Whole sentences are single format strings, so word order can change: the promise sentence, "Saved · 10 min. ago",
  "Yesterday's promise: **Kept**", the export lines. "December 2025" comes from a date format.
- Tests: `LocalizationTests` for singular and plural forms; the existing copy assertions pass unchanged.
