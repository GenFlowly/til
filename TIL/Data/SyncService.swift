import Foundation

/// Pushes pending day snapshots to a server. v0 ships `LocalOnlySync`, which keeps everything pending;
/// a DynamoDB-backed implementation plugs in here later.
protocol SyncService: Sendable {
    func push(_ changes: [PendingChange]) async throws
}

struct LocalOnlySync: SyncService {
    struct Disabled: Error {}
    func push(_ changes: [PendingChange]) async throws { throw Disabled() }
}

/// Drains the store's outbox through a `SyncService`, oldest first, in batches.
struct OutboxSyncer: Sendable {
    let store: any EntryStore
    let service: any SyncService
    var batchSize = 50

    /// Returns how many changes were pushed. Stops at the first failed batch and leaves it pending.
    @discardableResult
    func run() async throws -> Int {
        var pushed = 0
        while true {
            let batch = try await store.pendingChanges(limit: batchSize)
            guard let last = batch.last else { return pushed }
            try await service.push(batch)
            try await store.markSynced(through: last.sequence)
            pushed += batch.count
        }
    }
}
