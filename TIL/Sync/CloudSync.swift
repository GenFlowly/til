import CloudKit
import Foundation
import Observation
import UIKit

/// iCloud sync as the screens see it: the status line in Settings, and the first download on a new iPhone.
@MainActor
@Observable
final class CloudSync {
    static let containerIdentifier = "iCloud.com.genflowly.til"
    /// How long a first download may show no progress before the card says iCloud can't be reached.
    static let offlineAfter: Duration = .seconds(10)

    enum Status: Equatable {
        /// No iCloud account, or iCloud turned off for TIL: entries stay on this iPhone.
        case off
        case saving
        /// Everything here is in iCloud, as of the date when known.
        case saved(Date?)
        case full
    }

    enum Restore: Equatable {
        /// Nothing to wait for.
        case idle
        /// A new iPhone getting its entries; the daily question waits.
        case downloading(days: Int)
        /// The download can't reach iCloud yet. Today's entry can be written anyway.
        case offline
        /// Just finished; shown once.
        case restored(days: Int)
    }

    private(set) var status: Status
    private(set) var restore: Restore
    private let coordinator: SyncCoordinator?
    private let store: (any SyncStore)?
    private let clock: AppClock
    private var journal: Journal?
    private var offlineTimer: Task<Void, Never>?

    /// The real thing. `start` connects it to iCloud.
    init(store: any SyncStore, clock: AppClock) {
        self.status = .off
        self.restore = .idle
        self.store = store
        self.clock = clock
        let relay = SignalRelay()
        self.coordinator = SyncCoordinator(store: store, clock: clock) { signal in await relay.forward(signal) }
        relay.target = self
    }

    /// A sync that never talks to iCloud and shows a fixed state, for tests and screenshots. With
    /// `finishesRestoreAfter`, a download ends after that long with the journal's days "restored".
    init(fixed status: Status, restore: Restore = .idle, clock: AppClock = .system, finishesRestoreAfter: Duration? = nil) {
        self.status = status
        self.restore = restore
        self.coordinator = nil
        self.store = nil
        self.clock = clock
        self.simulatedRestore = finishesRestoreAfter
    }

    private var simulatedRestore: Duration?

    func start(journal: Journal) async {
        self.journal = journal
        if let simulatedRestore {
            try? await Task.sleep(for: simulatedRestore)
            let days = (try? await journal.allEntries().count) ?? 0
            restore = days > 0 ? .restored(days: days) : .idle
            return
        }
        guard let coordinator, let store else { return }
        let container = CKContainer(identifier: Self.containerIdentifier)
        let available = (try? await container.accountStatus()) == .available
        status = available ? .saved(nil) : .off
        let firstFetchDone = (try? await store.syncValue(SyncKey.firstFetchDone)) != nil
        let isEmpty = (try? await journal.earliestDay()) == nil
        // A new iPhone (or a reinstall): wait for iCloud before asking about a day that may already be written.
        if available, !firstFetchDone, isEmpty { beginDownload() }
        await coordinator.start(database: container.privateCloudDatabase)
        // The engine subscribes to the database and handles the silent pushes itself; registering lets them arrive,
        // so a change made on another device shows up while TIL is open.
        UIApplication.shared.registerForRemoteNotifications()
        if available, !firstFetchDone {
            do { try await coordinator.fetchNow() } catch { downloadFailed() }
        }
    }

    /// Asks iCloud for changes from other devices, at launch and whenever the app comes back to the front, in case a
    /// push was missed.
    func refresh() async {
        try? await coordinator?.fetchNow()
    }

    // MARK: Screens

    /// "Write today's entry" on the offline card: stop waiting. Entries still arrive whenever iCloud is reachable.
    func stopWaiting() {
        offlineTimer?.cancel()
        restore = .idle
    }

    /// The "restored" note was shown.
    func restoreAcknowledged() {
        if case .restored = restore { restore = .idle }
    }

    var isWaitingForDownload: Bool {
        switch restore {
        case .downloading, .offline: true
        case .idle, .restored: false
        }
    }

    // MARK: Sync events

    func handle(_ signal: SyncSignal) async {
        switch signal {
        case .account(let available):
            status = available ? .saving : .off
        case .sending:
            if status != .off, status != .full { status = .saving }
        case .saved(let date):
            status = .saved(date)
        case .applied(let days):
            journal?.touch()
            switch restore {
            case .downloading(let count): restore = .downloading(days: count + days)
            case .offline: restore = .downloading(days: days)
            case .idle, .restored: break
            }
        case .fetchFinished(let failed):
            if failed {
                downloadFailed()
            } else {
                await downloadFinished()
            }
        case .quotaExceeded:
            status = .full
        case .deletedElsewhere:
            journal?.touch()
        }
    }

    func beginDownloadForTesting() { beginDownload() }

    private func beginDownload() {
        restore = .downloading(days: 0)
        offlineTimer = Task { [weak self] in
            try? await Task.sleep(for: Self.offlineAfter)
            guard !Task.isCancelled, let self, self.restore == .downloading(days: 0) else { return }
            self.restore = .offline
        }
    }

    private func downloadFailed() {
        if case .downloading = restore {
            offlineTimer?.cancel()
            restore = .offline
        }
    }

    private func downloadFinished() async {
        try? await store?.setSyncValue(Data([1]), for: SyncKey.firstFetchDone)
        offlineTimer?.cancel()
        switch restore {
        case .downloading(let days): restore = days > 0 ? .restored(days: days) : .idle
        case .offline: restore = .idle
        case .idle, .restored: break
        }
        if status == .saving, await coordinator?.isIdle ?? true { status = .saved(clock.now()) }
    }
}

extension CloudSync: JournalListener {
    func dayChanged(_ day: DayKey) async {
        await coordinator?.dayChanged(day)
    }

    func everythingDeleted() async {
        await coordinator?.everythingDeleted()
    }
}

/// Hands sync signals to the screen model without the coordinator keeping it alive.
@MainActor
private final class SignalRelay {
    weak var target: CloudSync?

    func forward(_ signal: SyncSignal) async {
        await target?.handle(signal)
    }
}
