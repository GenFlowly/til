import Foundation

/// Hears about changes made on this device so they can leave it: iCloud sync in the app, nothing in tests.
@MainActor
protocol JournalListener {
    func dayChanged(_ day: DayKey) async
    func everythingDeleted() async
}

struct NoListener: JournalListener {
    func dayChanged(_ day: DayKey) async {}
    func everythingDeleted() async {}
}
