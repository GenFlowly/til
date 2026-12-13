# TIL (Today I learnt)

iOS app for a five-minute daily review, one short answer per question:

1. **Accomplished**: the outcome, and what helped.
2. **Fell short**: what you intended, the cause (planning, distraction, energy, skill, dependency), and what prevented it. Process, not self.
3. **Tomorrow's promise**: if [trigger] then I will [action], done when [measurable result].

The app opens straight into the first question on a day with nothing written, checks yesterday's promise (Yes / Partly / No), and keeps a quiet countdown. A day is complete when all three sections have an answer; the calendar shows each day as a three-part ring, streaks, and the month's patterns (days complete, promises kept, top blocker). Saved answers are edited by tapping them and deleted with a swipe, with undo. Settings: appearance (System / Light / Dark), a daily question notification, the timebox length, and Markdown export.

Task list, test plan and test report for this version: `docs/v0.2/`.

Design source of truth: the Figma file **TIL** (tokens, components, screens). Colour asset names match the Figma iOS code syntax (`TILColor.bgCanvas` and so on).

## Build and test

Requires Xcode 27 and an iOS 17+ simulator. No third-party dependencies.

```sh
xcodebuild -project TIL.xcodeproj -scheme TIL -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

- `TILTests` (Swift Testing): models, date maths, streaks, SQLite store and the v1 → v2 → v3 migrations on real database files, no trace of deleted text on disk, pending-day sync, Journal rules, view models, settings, export, launch options, and WCAG AA contrast of every shipped colour in light and dark.
- `TILUITests` (XCTest): end-to-end flows on a fresh database and settings suite with a frozen clock (entry flow, promise check, swipe to delete with undo, calendar, settings), plus Apple's accessibility audit on every screen in light, dark and the largest accessibility text size.

## Architecture

```
SwiftUI screens ─► view models (@Observable, @MainActor) ─► Journal ─► EntryStore (protocol)
                                                              │          └─ SQLiteEntryStore (actor, v0)
                                                              └─► MemoryService (protocol; NoMemory in v0)
EntryStore pending days ─► OutboxSyncer ─► SyncService (protocol; LocalOnlySync in v0)
```

- **Days** are `DayKey` values: the local calendar date when the note was written. Date arithmetic runs on a fixed UTC calendar, so daylight-saving changes never skip or repeat a day.
- **Storage**: SQLite (`fields`, `days`, `pending_days`) in Application Support, migrated with `PRAGMA user_version`. Every save marks its day pending in the same transaction; sync reads each pending day as it is now (JSON snapshot, schema 2), so no earlier version of anyone's text is kept. Schema 2 replaced v0's per-prompt bullets: accomplished became the outcome, the improvement became "I will", and "Today I learnt" notes became a read-only Learnt answer under Fell short, so v0 days and streaks carry over. Schema 3 replaced the outbox of per-save copies with `pending_days` and removed the v0 `bullets` table.
- **Deleting means deleted**: `secure_delete` zeroes removed rows, and each save empties the write-ahead log, so edited or deleted text leaves no copy in the database files. The upgrade to schema 3 vacuums the file for the same reason. Export writes "TIL entries.md" only when Export is tapped and removes it when the share sheet closes; launch sweeps up any leftover.
- **Editing rules**: today is fully writable. A past day with an entry can be corrected (edit or delete answers) but never gains new ones, and an empty past day can't be filled in, so a missed day stays missed. Undo may restore what was just deleted.
- **Later**: an iCloud (CloudKit) `SyncService` drains the pending days through `OutboxSyncer`; the genflowly memory API implements `MemoryService`. Neither change touches the UI.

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

Versions: each upload takes the next build number after the latest one in TestFlight. Raise `MARKETING_VERSION` in the TIL target to start a new version.
