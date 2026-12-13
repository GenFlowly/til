# TIL v0.3 — test report: iCloud sync

Run against `TEST_PLAN.md` (and the v0.2 plan) on Xcode 27.2, iOS 26.5 simulator (a fresh iPhone 17 Pro), frozen clock
Friday 11 December 2026, 8:30 pm Los Angeles. Status: automated tests complete; real iCloud not yet tested (see below).

## Findings and fixes

| # | Found by | Finding | Fix |
|---|---|---|---|
| S1 | Building Settings against the design | "Delete all entries" in the dark-mode red (`accentDestructive`, #D93B32) reads at about 3.4:1 on a dark card, below 4.5:1 for text. | `textDestructive`: #B42318 light, #FF7A70 dark (6.1:1). In code, in the contrast tests, and as `text/destructive` in Figma. |
| S2 | E18 restore test | The app takes about 2.4 s to settle after launch, longer than the 2 s fake download, so the downloading card was gone before the test looked. | Test-only: the fake download (`-til-cloud restore`) lasts 5 s. Passed twice. |
| S3 | Unit tests | The v1 migration test expected schema 3 and its three tables. | Expects the current version and the sync tables. |
| S5 | TestFlight, reported by the owner | Changing the appearance in Settings didn't change the screen. The first change worked; any change after it (Light after Dark, Dark after Light, System after either) left the open sheet and the app as they were. `preferredColorScheme` doesn't reliably reach an open sheet. E12 only checked that the choice was remembered across a relaunch. | The chosen appearance is set on the app's windows (`overrideUserInterfaceStyle`), which every screen and sheet follows. New E12b taps Light, Dark, Light and System with Settings open and reads the screen's pixels after each, then the screen behind; it failed before the fix and passes after, on a light and a dark simulator. |
| S4 | Accessibility audit, largest text size, entry flow step 3 | On a fresh simulator the keyboard shows its prediction row, which lifts the "3 of 3 · Done" bar over the step's heading and timer; the audit measured their contrast through the bar. Not caused by sync: it fails the same way on 0ddae55. | The audit helper treats everything from the step bar down as covered by the keyboard, as it already did for the keyboard itself. The three audits passed twice each. |

## Results on the final code

| Suite | Result |
|---|---|
| Unit and integration (`TILTests`) | 152 of 152 (38 new for sync). |
| End to end (`TILUITests`) | 23 of 23. The full run passed 22; the largest-text audit failed on S4, was fixed in the helper, and the three audits then passed two runs each. |

## Not tested here
- Real iCloud. The simulator has no iCloud account. The schema (`CloudKit/schema.ckdb`) is in Development and Production,
  confirmed by exporting both, so a TestFlight build can sync; the manual checks in `TEST_PLAN.md` §3 need two devices
  on one account.
- Push notifications (S7): silent pushes can't be delivered to a simulator without an iCloud account, so arrival while
  the app is open is a device check (`TEST_PLAN.md` §3).
