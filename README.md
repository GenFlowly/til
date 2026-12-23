# TIL (Today I learnt)

iOS app for a three-minute daily review, one short answer per question:

1. **Went well**: the outcome, and what helped.
2. **Fell short**: what you intended, the cause (planning, distraction, energy, skill, dependency), and what prevented it. Process, not self.
3. **Tomorrow's promise**: if [trigger] then I will [action], done when [measurable result].

The app opens on Today while yesterday's promise waits for Yes / Partly / No, and straight into the first question on a day with nothing written once it's answered (or when there's no promise to check); it keeps a quiet three-minute countdown. A day is complete when all three sections have an answer. Today shows only the next action: yesterday's check, one Write row that opens the entry flow where the day's writing stopped, the written answers in one card, and the last seven days as dots (a missed day is a ring, not a reset; a partly written one fills a third per section). The calendar shows each day as a three-part ring, streaks, and the month's patterns (days complete, promises kept, top blocker). Saved answers are edited by tapping them and deleted with a swipe, with undo. Settings: appearance (System / Light / Dark), language (the iPhone's, or any of 33 chosen in the app, which takes effect at once), a daily question notification, the timebox length (Off, 3, 5 or 10 minutes; 3 until changed), Markdown export, where entries are kept (iCloud status), and Delete all entries. Entries sync through the person's own iCloud, end-to-end encrypted, so a new or lost phone loses nothing.

Task list, test plan and test report for each version: `docs/v0.2/`, `docs/v0.3/` (iCloud sync), `docs/v0.4/` (a simpler Today), `docs/v0.5/` (in your language).

Translations: English is written in the code; every other language is machine-translated by `scripts/translate_catalog.py` (LibreTranslate) in CI before each TestFlight build, only for strings that have none yet, and marked "needs review" in `TIL/Localizable.xcstrings`. A translation corrected by hand is never overwritten. Short words the model gets wrong are fixed once, in `scripts/glossary.json`.

Design source of truth: the Figma file **TIL** (tokens, components, screens). Colour asset names match the Figma iOS code syntax (`TILColor.bgCanvas` and so on).

## Build and test

Requires Xcode 27 and an iOS 17+ simulator. No third-party dependencies.

```sh
xcodebuild -project TIL.xcodeproj -scheme TIL -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

- `TILTests` (Swift Testing): models, date maths, streaks, SQLite store and the v1 → v2 → v3 → v4 migrations on real database files, no trace of deleted text on disk, pending-day sync, iCloud sync (merging a day answer by answer, conflicts, deletions from other devices, account changes) against a stand-in engine queue, Journal rules, view models, settings, export, launch options, and WCAG AA contrast of every shipped colour in light and dark.
- `TILUITests` (XCTest): end-to-end flows on a fresh database and settings suite with a frozen clock (entry flow, promise check, Today's next action and week, swipe to delete with undo, calendar, settings, iCloud status, delete all, a new iPhone's first download), plus Apple's accessibility audit on every screen in light, dark and the largest accessibility text size. Real iCloud needs a signed-in device and is checked by hand.

## Architecture

```
SwiftUI screens ─► view models (@Observable, @MainActor) ─► Journal ─► EntryStore (protocol)
                                                              │          └─ SQLiteEntryStore (actor)
                                                              ├─► MemoryService (protocol; NoMemory)
                                                              └─► JournalListener ─► CloudSync (@Observable, screens)
                                                                                        └─ SyncCoordinator (actor) ─► CKSyncEngine ─► iCloud
```

- **Days** are `DayKey` values: the local calendar date when the note was written. Date arithmetic runs on a fixed UTC calendar, so daylight-saving changes never skip or repeat a day.
- **Storage**: SQLite (`fields`, `days`, `pending_days`, plus `cleared_fields`, `cloud_records` and `sync_values` for sync) in Application Support, migrated with `PRAGMA user_version`. Every save marks its day pending in the same transaction; sync reads each pending day as it is now (JSON snapshot, schema 2), so no earlier version of anyone's text is kept. Schema 2 replaced v0's per-prompt bullets: accomplished became the outcome, the improvement became "I will", and "Today I learnt" notes became a read-only Learnt answer under Fell short, so v0 days and streaks carry over. Schema 3 replaced the outbox of per-save copies with `pending_days` and removed the v0 `bullets` table. Schema 4 keeps the time each answer last changed, and a cleared answer's time (never its text), for sync.
- **Deleting means deleted**: `secure_delete` zeroes removed rows, and each save empties the write-ahead log, so edited or deleted text leaves no copy in the database files. The upgrade to schema 3 vacuums the file for the same reason. Export writes "TIL entries.md" only when Export is tapped and removes it when the share sheet closes; launch sweeps up any leftover.
- **Editing rules**: today is fully writable. A past day with an entry can be corrected (edit or delete answers) but never gains new ones, and an empty past day can't be filled in, so a missed day stays missed. Undo may restore what was just deleted.
- **iCloud sync**: `CKSyncEngine` on the private database of `iCloud.com.genflowly.til`, one `Day` record per day in the `Journal` zone. The whole day travels as one end-to-end encrypted field (`payload`), so only the person's devices can read it and the schema never changes with the template. Each answer carries the time it last changed, and a cleared answer its clearing time, so two phones that changed the same day merge answer by answer; a conflict on save is merged the same way and sent again. Days arriving from iCloud are written as they are (past-day rules are for the person, not for sync). "Delete all entries" deletes the zone, which empties every device; a zone lost to an iCloud encryption reset is filled again from this device. Signing out keeps every entry on the phone. On a new iPhone the daily question waits until the first download finishes. Changes from other devices arrive by silent push while the app runs (the engine subscribes and handles them), and are also fetched at launch and whenever the app comes to the front, in case a push was missed. There is no in-app switch: iCloud is turned on or off for TIL in the Settings app.
- **Later**: the genflowly memory API implements `MemoryService`. `OutboxSyncer` and `SyncService` remain as the seam for a non-Apple server.

## Launch arguments (tests and demos)

| Argument | Effect |
|---|---|
| `-til-db <name>` | database file in Application Support, or `:memory:` |
| `-til-reset` | delete that database first |
| `-til-now <ISO 8601>` | freeze the clock |
| `-til-timezone <id>` | calendar time zone |
| `-til-seed streak\|partial` | load demo history |
| `-til-appearance light\|dark` | force an appearance, overriding Settings |
| `-til-defaults <suite>` | keep settings in this UserDefaults suite (emptied by `-til-reset`) |
| `-til-no-autostart` | don't open the entry flow on launch |
| `-til-cloud off\|saved\|saving\|full\|downloading\|offline\|restore` | show a fixed iCloud state instead of using iCloud (unit-test runs use `off`; `restore` finishes a fake download after 5 s) |

## Publishing to TestFlight

`.github/workflows/ios-testflight.yml` runs on every push to `development` that changes the app, and on demand (`gh workflow run ios-testflight.yml --ref development`). It runs the unit and integration tests, then `fastlane ios beta` signs a Release build and uploads it to TestFlight for internal testers. The recipe is `fastlane/Fastfile`.

One-time setup:

1. Repository secrets (Settings › Secrets and variables › Actions). This repository is public, so organisation secrets limited to private repositories don't reach it.
   | Secret | Value |
   |---|---|
   | `APP_STORE_CONNECT_API_KEY_ID` | App Store Connect API key ID (App Manager or Admin role) |
   | `APP_STORE_CONNECT_API_ISSUER_ID` | Issuer ID of that key |
   | `APP_STORE_CONNECT_API_KEY_P8` | the `.p8` file, base64 encoded |
   | `IOS_DISTRIBUTION_CERT_P12` | Apple Distribution certificate `.p12`, base64 encoded |
   | `IOS_DISTRIBUTION_CERT_PASSWORD` | its password |
   | `IOS_DISTRIBUTION_CERT_ID` | optional: certificate ID, when the team has several distribution certificates |
2. App Store Connect: create the app once (Apps › + › New App, iOS, bundle ID `com.genflowly.til`). The pipeline registers the bundle ID if it is missing, but Apple's API can't create the app record.
3. TestFlight: add an internal testing group with automatic distribution so each upload reaches testers.

Optional repository variables: `IOS_RUNNER` (default `xcode-27`, the runner genai-proxy-service uses; `macos-latest` works for a public repository), `IOS_XCODE_PATH` (default `/Applications/Xcode_27.2.app`), `IOS_TEST_DEVICE` (default `iPhone 18 Pro`).

4. iCloud: the container `iCloud.com.genflowly.til` is registered and selected for the app ID with iCloud (CloudKit). TestFlight builds use CloudKit's Production environment, so the schema (`CloudKit/schema.ckdb`: one `Day` record type with an encrypted `payload`) must be in Production before sync works there. Import it into Development with `xcrun cktool import-schema --team-id FQ229A9NBM --container-id iCloud.com.genflowly.til --environment development --file CloudKit/schema.ckdb` (after `xcrun cktool save-token`), or run a Debug build signed into iCloud once, then deploy it in CloudKit Console › Schema › Deploy Schema Changes.

Versions: each upload takes the next build number after the latest one in TestFlight. Raise `MARKETING_VERSION` in the TIL target to start a new version.
