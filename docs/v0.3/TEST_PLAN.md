# TIL v0.3 — test plan: iCloud sync

The v0.2 plan (`docs/v0.2/TEST_PLAN.md`) still runs in full; this adds sync. Unit tests use the real SQLite store
and a stand-in for the sync engine's pending list. UI tests fix the sync state with `-til-cloud`.

## 1. Unit and integration

### Merging (`DayStateMergeTests`)
- Each answer keeps its latest version, so two phones' edits to different answers both survive.
- A later clear removes an answer and remembers when; a later set brings it back.
- Same-instant changes settle identically on both devices (merge is symmetric); a set beats a clear.
- Completion keeps the earliest time; merging again changes nothing.

### Records (`DayRecordTests`)
- A day round-trips through one encrypted payload; nothing readable outside `encryptedValues`.
- The server's bookkeeping is reused for its own day only; days in other zones are ignored; a record without a payload is rejected.

### Store (`SyncStoreTests`)
- Answers keep the time they last changed; a cleared answer keeps its time and no text; the promise check has its own time.
- `apply` writes the merged day exactly and queues nothing; a complete day without a completion time gets one; an empty day is removed.
- Delete all leaves no entry, nothing pending, no bookkeeping and no text in the files; the engine's state is kept.
- Days with only cleared answers are still synced; days can be queued again.
- v3 → v4 migration stamps existing answers and promise checks.

### Coordinator (`SyncCoordinatorTests`)
- Start queues the zone and every waiting day. A sent day stops waiting; one edited mid-send stays waiting.
- A downloaded day merges answer by answer and goes back up when this phone had something newer; a new phone takes days as they are.
- A save conflict folds the other version in and sends again.
- A zone deleted elsewhere empties this phone; this phone's own Delete all isn't followed a second time.
- An encryption reset sends everything again; signing out keeps entries; signing in sends them all.

### Screens' model (`CloudSyncStateTests`, `CloudStatusTextTests`, `JournalSyncTests`)
- Status follows sync (saving, saved, full stays full, off). A download counts days, then says how many came back; a failed
  download offers to write today and recovers; an empty iCloud ends the wait silently.
- Status words, the note shown only when iCloud is off or full, delete-confirmation text, restore card detail.
- Every save reaches the listener; a refused save doesn't; Delete all empties the journal.

## 2. End to end (UI, `CloudSyncUITests`)
- E12b Appearance takes effect at once: with Settings open, Light, Dark, Light and System each change the sheet (checked
  from the screen's pixels), System returns to the iPhone's appearance, and the screen behind follows. Run on a light and
  a dark simulator.
- E14 Settings shows "Saved · just now", with no explanatory note and no iCloud switch in the app; accessibility audit.
- E15 iCloud off: "Off" and where to turn it on.
- E16 Delete all entries: confirmation names iCloud; Cancel keeps everything; Delete empties Settings, Calendar and Today.
- E17 New iPhone: the download card with its count, and no daily question; offline: the card offers "Write today's entry",
  which opens the flow; accessibility audits of both.
- E18 Restored: the card first, then "N days restored from iCloud", then the daily question (today still empty).

## 3. Manual checks (need iCloud, so on devices)
- Schema deployed to Production before the TestFlight build is installed.
- Two devices, one iCloud account: write on A; open B, the day appears. With both open, a change on A shows up on B
  without switching apps (silent push), usually within a minute. Edit different answers of the same day on both
  while one is offline; both edits survive. Delete one answer on A; it disappears on B.
- New device: install, open; the download card shows, then "N days restored", then the daily question only if today is empty.
- Delete all entries on A; B empties on its next open, and writing on A afterwards syncs normally.
- iCloud off for TIL in the Settings app: Settings says Off; entries stay; turning it back on uploads them.

## 4. Reporting
Findings with fixes go in `TEST_REPORT.md` next to this file.
