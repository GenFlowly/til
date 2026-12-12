import Foundation

struct Bullet: Identifiable, Hashable, Sendable, Codable {
    let id: UUID
    var text: String

    init(id: UUID = UUID(), text: String) {
        self.id = id
        self.text = text
    }
}

/// Everything recorded for one day.
struct DayEntry: Hashable, Sendable, Codable {
    let day: DayKey
    private(set) var bullets: [Prompt: [Bullet]]

    init(day: DayKey, bullets: [Prompt: [Bullet]] = [:]) {
        self.day = day
        self.bullets = bullets.filter { !$0.value.isEmpty }
    }

    func bullets(for prompt: Prompt) -> [Bullet] { bullets[prompt] ?? [] }

    mutating func setBullets(_ list: [Bullet], for prompt: Prompt) {
        bullets[prompt] = list.isEmpty ? nil : list
    }

    /// Prompts with at least one bullet that has visible text.
    var filledPrompts: Set<Prompt> {
        Set(Prompt.allCases.filter { prompt in
            bullets(for: prompt).contains { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        })
    }

    var isComplete: Bool { filledPrompts.count == Prompt.allCases.count }

    var isEmpty: Bool { filledPrompts.isEmpty }

    /// Trimmed copy without blank bullets, as stored.
    var normalized: DayEntry {
        var copy = DayEntry(day: day)
        for prompt in Prompt.allCases {
            let kept = bullets(for: prompt).compactMap { bullet -> Bullet? in
                let text = bullet.text.trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : Bullet(id: bullet.id, text: text)
            }
            copy.setBullets(kept, for: prompt)
        }
        return copy
    }
}
