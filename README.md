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
