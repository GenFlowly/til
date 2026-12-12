# TIL (Today I learnt)

iOS app for three short daily notes: what you learnt, what you accomplished, and one improvement for tomorrow. Each prompt is a list of bullets. A day is complete when all three have at least one bullet; the calendar shows progress and streaks.

Design source of truth: the Figma file **TIL** (tokens, components, screens). Colour asset names match the Figma iOS code syntax (`TILColor.bgCanvas` and so on).

## Build and test

Requires Xcode 27 and an iOS 17+ simulator. No third-party dependencies.

```sh
xcodebuild -project TIL.xcodeproj -scheme TIL -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

- `TILTests` (Swift Testing): models, date maths, streaks, SQLite store, outbox sync, Journal integration on a real database file, view models, launch options, and WCAG AA contrast of every shipped colour in light and dark.
- `TILUITests` (XCTest): end-to-end flows on a fresh database with a frozen clock, plus Apple's accessibility audit on every screen in light, dark and the largest accessibility text size.

## Architecture

```
SwiftUI screens ─► view models (@Observable, @MainActor) ─► Journal ─► EntryStore (protocol)
                                                              │          └─ SQLiteEntryStore (actor, v0)
                                                              └─► MemoryService (protocol; NoMemory in v0)
EntryStore outbox ─► OutboxSyncer ─► SyncService (protocol; LocalOnlySync in v0)
```

- **Days** are `DayKey` values: the local calendar date when the note was written. Date arithmetic runs on a fixed UTC calendar, so daylight-saving changes never skip or repeat a day.
- **Storage**: SQLite (`bullets`, `days`, `outbox`), migrated with `PRAGMA user_version`. Every save writes a JSON day snapshot to the outbox in the same transaction.
- **Later**: a DynamoDB-backed `SyncService` drains the outbox through `OutboxSyncer`; the genflowly memory API implements `MemoryService`. Neither change touches the UI.

## Launch arguments (tests and demos)

| Argument | Effect |
|---|---|
| `-til-db <name>` | database file in Application Support, or `:memory:` |
| `-til-reset` | delete that database first |
| `-til-now <ISO 8601>` | freeze the clock |
| `-til-timezone <id>` | calendar time zone |
| `-til-seed streak\|partial` | load demo history |
| `-til-appearance light\|dark` | force an appearance |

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
