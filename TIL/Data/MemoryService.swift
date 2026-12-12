import Foundation

/// Long-term memory over everything written (the genflowly memory API in a later version).
protocol MemoryService: Sendable {
    func remember(_ entry: DayEntry) async
}

struct NoMemory: MemoryService {
    func remember(_ entry: DayEntry) async {}
}
