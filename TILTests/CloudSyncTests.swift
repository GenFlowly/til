import Foundation
import Testing
@testable import TIL

@MainActor
final class RecordingListener: JournalListener {
    private(set) var changed: [DayKey] = []
    private(set) var deletions = 0
    func dayChanged(_ day: DayKey) async { changed.append(day) }
    func everythingDeleted() async { deletions += 1 }
}

@MainActor
@Suite("Journal and iCloud")
struct JournalSyncTests {
    @Test func everySaveIsPassedOnAndDeleteAllEmptiesTheJournal() async throws {
        let listener = RecordingListener()
        let journal = Journal(store: try SQLiteEntryStore(path: ":memory:"), clock: .fixed(Fixtures.now),
                              calendar: Fixtures.calendar, listener: listener)
        try await journal.save(Fixtures.complete(Fixtures.today))
        try await journal.save(Fixtures.entry(Fixtures.today, [.outcome: "edited"]))
        #expect(listener.changed == [Fixtures.today, Fixtures.today])
        let before = journal.revision
        try await journal.deleteEverything()
        #expect(listener.deletions == 1)
        #expect(journal.revision > before, "screens reload")
        #expect(try await journal.allEntries().isEmpty)
    }

    @Test func aRefusedSaveIsNotPassedOn() async throws {
        let listener = RecordingListener()
        let journal = Journal(store: try SQLiteEntryStore(path: ":memory:"), clock: .fixed(Fixtures.now),
                              calendar: Fixtures.calendar, listener: listener)
        await #expect(throws: JournalError.self) { try await journal.save(Fixtures.complete(Fixtures.day("2026-12-01"))) }
        #expect(listener.changed.isEmpty)
    }
}

@MainActor
@Suite("Sync status and the first download")
struct CloudSyncStateTests {
    private func live() throws -> CloudSync {
        CloudSync(store: try SQLiteEntryStore(path: ":memory:"), clock: .fixed(Fixtures.now))
    }

    @Test func statusFollowsWhatSyncReports() async throws {
        let cloud = try live()
        #expect(cloud.status == .off)
        await cloud.handle(.account(available: true))
        #expect(cloud.status == .saving)
        await cloud.handle(.saved(Fixtures.now))
        #expect(cloud.status == .saved(Fixtures.now))
        await cloud.handle(.quotaExceeded)
        #expect(cloud.status == .full)
        await cloud.handle(.sending)
        #expect(cloud.status == .full, "a full iCloud stays full while sends are tried")
        await cloud.handle(.account(available: false))
        #expect(cloud.status == .off)
    }

    @Test func aDownloadCountsDaysThenSaysHowManyCameBack() async throws {
        let cloud = try live()
        cloud.beginDownloadForTesting()
        #expect(cloud.isWaitingForDownload)
        await cloud.handle(.applied(days: 30))
        await cloud.handle(.applied(days: 11))
        #expect(cloud.restore == .downloading(days: 41))
        await cloud.handle(.fetchFinished(failed: false))
        #expect(cloud.restore == .restored(days: 41))
        #expect(!cloud.isWaitingForDownload)
        cloud.restoreAcknowledged()
        #expect(cloud.restore == .idle)
    }

    @Test func aFailedDownloadOffersToWriteTodayAndRecoversLater() async throws {
        let cloud = try live()
        cloud.beginDownloadForTesting()
        await cloud.handle(.fetchFinished(failed: true))
        #expect(cloud.restore == .offline)
        await cloud.handle(.applied(days: 3))
        #expect(cloud.restore == .downloading(days: 3), "back online")
        await cloud.handle(.fetchFinished(failed: false))
        #expect(cloud.restore == .restored(days: 3))
    }

    @Test func anEmptyICloudEndsTheWaitWithoutANote() async throws {
        let cloud = try live()
        cloud.beginDownloadForTesting()
        await cloud.handle(.fetchFinished(failed: false))
        #expect(cloud.restore == .idle)
    }

    @Test func writingTodayOfflineStopsTheWait() async throws {
        let cloud = try live()
        cloud.beginDownloadForTesting()
        await cloud.handle(.fetchFinished(failed: true))
        cloud.stopWaiting()
        #expect(cloud.restore == .idle)
        #expect(!cloud.isWaitingForDownload)
    }
}

@Suite("Sync status words")
struct CloudStatusTextTests {
    @Test func everyStatusReadsAsDesigned() {
        let now = Fixtures.now
        #expect(CloudStatusText.value(.saved(now.addingTimeInterval(-5)), now: now) == "Saved · just now")
        #expect(CloudStatusText.value(.saved(now.addingTimeInterval(-600)), now: now).hasPrefix("Saved · 10 min"))
        #expect(CloudStatusText.value(.saved(nil), now: now) == "Saved")
        #expect(CloudStatusText.value(.saving, now: now) == "Saving…")
        #expect(CloudStatusText.value(.off, now: now) == "Off")
        #expect(CloudStatusText.value(.full, now: now) == "iCloud is full")
        #expect(CloudStatusText.footnote(.off)?.contains("only on this iPhone") == true)
        #expect(CloudStatusText.footnote(.full) != nil)
        #expect(CloudStatusText.footnote(.saved(nil)) == nil, "no note while everything is in iCloud")
        #expect(CloudStatusText.footnote(.saving) == nil)
        #expect(CloudStatusText.deleteMessage(.off).contains("from this iPhone."))
        #expect(CloudStatusText.deleteMessage(.saved(nil)).contains("from this iPhone and from iCloud"))
    }

    @Test func restoreCardDetail() {
        #expect(RestoreCard.detail(for: .downloading(days: 0)) == "Checking iCloud…")
        #expect(RestoreCard.detail(for: .downloading(days: 1)) == "1 day so far")
        #expect(RestoreCard.detail(for: .downloading(days: 41)) == "41 days so far")
        #expect(RestoreCard.detail(for: .offline).hasPrefix("Your entries will appear here"))
    }
}
