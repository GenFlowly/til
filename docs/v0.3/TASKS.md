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

### S0 Developer portal (owner) `[ ]`
- Register the iCloud container `iCloud.com.genflowly.til`.
- On the app ID `com.genflowly.til`: iCloud with CloudKit, that container selected; Push Notifications on.
  CI's `get_provisioning_profile` makes a new profile on its next run.

### S1 Design `[ ]`
- Mock on the artifact canvas, then Figma after approval: Settings status line (no in-app switch; iOS Settings has
  one), Delete all entries and its confirmation, first launch on a new phone.

### S2 Entitlements and project `[ ]`
- iCloud (CloudKit) and push entitlements, remote-notification background mode.

### S3 CloudKit sync `[ ]`
- `CKSyncEngine` on the private database, one record per day in a custom zone, journal text in encrypted fields.
- Send: pending days through the engine; receive: merge per field, latest edit wins, so two phones editing
  different answers of the same day both keep theirs.
- Past-day rules apply to the person, not to sync: a day arriving from another phone is stored as it is.
- Streak and completion dates recomputed from merged days.

### S4 New phone `[ ]`
- The daily flow waits for the first download, so it never asks about a day already written elsewhere.

### S5 Delete all entries `[ ]`
- Removes every day on this iPhone and in iCloud, after a confirmation that says both.

### S6 Tests and release `[ ]`
- Unit tests against a fake engine; two-simulator manual check with one iCloud account.
- Deploy the CloudKit schema to Production (TestFlight uses Production), then ship.
