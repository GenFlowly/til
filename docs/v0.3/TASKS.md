# TIL v0.3 — iCloud sync and data hygiene

Entries should survive a new or lost phone, and text a person deletes should really be gone. v0.2.1 ships the data
hygiene fixes on their own; iCloud sync follows once its design is approved on the artifact canvas
(https://claude.ai/artifact/EeESYdFSxFs7bprLpZMfXS) and the developer portal is set up.
Status: `[ ]` to do, `[x]` done, `[-]` deferred.

## v0.2.1 — no visible change

### H1 Outbox keeps no copies `[x]`
- v0.2 saved a full copy of the day on every save and never removed it, so edited and swiped-away text lived on.
- Schema 3: `pending_days` (day, revision, changed_at) instead of the outbox; sync builds each day from its current
  state. Marking synced clears a day only if it wasn't saved again meanwhile.
- The upgrade keeps every unsynced day pending, drops the outbox and the v0 `bullets` copy, then vacuums.
- `secure_delete` on, and the write-ahead log emptied after each save, so no older version stays in the files.
- Tests: current-day payloads, a save during sync, an emptied day, no trace on disk after edit and delete, v2 → v3
  upgrade erases the copies. The on-disk tests fail with the fix switched off.

### H2 Export leaves no copy `[x]`
- v0.2 wrote "TIL entries.md" to the temporary folder whenever Settings opened, and left it there.
- Now written only when Export is tapped, with complete file protection, and removed when the share sheet closes
  (UIKit's sheet, for its completion callback). Launch sweeps any leftover, including v0.2's file.

## v0.3 — iCloud sync

### S0 Developer portal (owner) `[x]`
- Register the iCloud container `iCloud.com.genflowly.til`. Done by the owner.
- On the app ID `com.genflowly.til`: iCloud with CloudKit, that container selected. Done by the owner.
  CI's `get_provisioning_profile` makes a new profile on its next run.
- Push Notifications on the app ID: turned on and saved by the owner, so S7 followed.

### S1 Design `[x]`
- Mock on the artifact canvas, then Figma after approval: Settings status line (no in-app switch; iOS Settings has
  one), Delete all entries and its confirmation, first launch on a new phone.
- Approved on the canvas; in Figma as Settings (light, dark), Settings · iCloud off, Settings · delete all, New iPhone ·
  downloading, New iPhone · offline, Calendar · entries restored, all light and dark, with Settings Row Status and
  Destructive variants, System/Alert, Restore Card, three cloud icons and `text/destructive`.

### S2 Entitlements and project `[x]`
- `Config/TIL.entitlements`: iCloud container and CloudKit. TestFlight export uses the Production iCloud environment.
- `CloudKit/schema.ckdb`: the `Day` record type with one encrypted `payload` field.
- Push entitlement and background mode moved to S7.

### S3 CloudKit sync `[x]`
- `CKSyncEngine` on the private database, one record per day in the `Journal` zone, the day as one encrypted payload.
- Schema 4: each answer keeps the time it last changed; a cleared answer keeps its clearing time and no text; the
  promise check has its own time; `cloud_records` and `sync_values` hold the server's bookkeeping.
- Send: pending days through the engine; a save clears a day only if it wasn't saved again meanwhile. Receive: merge
  per answer, latest change wins (ties settle the same way on every device), so two phones editing different
  answers of the same day both keep theirs. A save conflict is merged and sent again.
- Past-day rules apply to the person, not to sync: a day arriving from another phone is stored as it is.
- Completion dates: the earliest device's; a day completed only by the merge is completed at its latest change.
- Zone deleted elsewhere: this device empties too (but not for its own "Delete all", even across a relaunch).
  Encryption reset: everything is sent again. Sign out: entries stay, bookkeeping is forgotten. Sign in: every day goes up.
- Changes from other devices are fetched at launch and whenever the app comes to the front.

### S4 New phone `[x]`
- The daily flow waits for the first download, so it never asks about a day already written elsewhere.
- Today shows the download with a running count; after 10 s without progress, or on an error, it says iCloud can't be
  reached and offers to write today anyway. When it finishes, "N days restored from iCloud", then the daily question.

### S5 Delete all entries `[x]`
- Removes every day on this iPhone and in iCloud, after a confirmation that says both (or only this iPhone when
  iCloud is off). The red is `textDestructive`, lighter in dark mode so it reads on a dark card.

### S6 Tests and release `[ ]`
- Unit tests against a stand-in engine queue and the real store `[x]`; UI tests with a fixed sync state (`-til-cloud`) `[x]`.
- CloudKit schema: imported into Development with `cktool`, deployed to Production by the owner, and checked by
  exporting Production (the `Day` type with its encrypted `payload`) `[x]`.
- Owner: two devices on one iCloud account, per TEST_PLAN manual checks `[ ]`.

### S7 Push notifications `[x]`
- `aps-environment` entitlement and the remote-notification background mode; live sync registers for remote
  notifications at launch. The engine creates its database subscription and handles the silent pushes, so a change
  from another device arrives while the app is open. Launch and foreground fetches stay as a fallback.
