import Foundation
import Observation

/// Editing state for one day. Each prompt is a list of lines (bullets); every prompt always has at least one line.
@MainActor
@Observable
final class EntryEditorViewModel {
    struct Line: Identifiable, Equatable {
        let id: UUID
        var text: String
        init(id: UUID = UUID(), text: String = "") { self.id = id; self.text = text }
        var isBlank: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    struct Focus: Equatable {
        let prompt: Prompt
        let line: UUID
    }

    let day: DayKey
    private(set) var lines: [Prompt: [Line]] = [:]
    private(set) var focus: Focus?
    private let originalTexts: [Prompt: [String]]

    init(entry: DayEntry, focusing prompt: Prompt? = nil) {
        day = entry.day
        let normalized = entry.normalized
        originalTexts = Self.texts(of: normalized)
        for p in Prompt.allCases {
            let existing = normalized.bullets(for: p).map { Line(id: $0.id, text: $0.text) }
            lines[p] = existing.isEmpty ? [Line()] : existing
        }
        if let prompt { moveFocus(to: prompt) }
    }

    // MARK: Reading

    func lines(for prompt: Prompt) -> [Line] { lines[prompt] ?? [] }

    func isFilled(_ prompt: Prompt) -> Bool { lines(for: prompt).contains { !$0.isBlank } }

    var filledPrompts: Set<Prompt> { Set(Prompt.allCases.filter(isFilled)) }

    /// The dot is hidden only for the lone empty line of an untouched prompt, which shows a placeholder instead.
    func showsDot(_ line: Line, in prompt: Prompt) -> Bool {
        !(lines(for: prompt).count == 1 && line.text.isEmpty)
    }

    /// The "Add" row shows under a filled prompt while the cursor is elsewhere.
    func showsAddRow(_ prompt: Prompt) -> Bool { isFilled(prompt) && focus?.prompt != prompt }

    var actionTitle: String { focus?.prompt.next == nil ? "Done" : "Next" }

    var isDirty: Bool { Self.texts(of: makeEntry().normalized) != originalTexts }

    func makeEntry() -> DayEntry {
        var entry = DayEntry(day: day)
        for prompt in Prompt.allCases {
            entry.setBullets(lines(for: prompt).map { Bullet(id: $0.id, text: $0.text) }, for: prompt)
        }
        return entry.normalized
    }

    // MARK: Editing

    /// Typing or pasting. Newlines split the text into separate bullets.
    func setText(_ text: String, line id: UUID, in prompt: Prompt) {
        guard var list = lines[prompt], let index = list.firstIndex(where: { $0.id == id }) else { return }
        let parts = text.components(separatedBy: .newlines)
        list[index].text = parts[0]
        guard parts.count > 1 else { lines[prompt] = list; return }
        var newLines = parts.dropFirst().filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.map { Line(text: $0) }
        if parts.last?.isEmpty == true { newLines.append(Line()) }
        list.insert(contentsOf: newLines, at: index + 1)
        lines[prompt] = list
        if let last = newLines.last { focus = Focus(prompt: prompt, line: last.id) }
    }

    /// Return key. Adds a bullet after a filled line; on an empty line, moves on to the next prompt.
    func returnPressed(line id: UUID, in prompt: Prompt) {
        guard var list = lines[prompt], let index = list.firstIndex(where: { $0.id == id }) else { return }
        if list[index].isBlank {
            if list.count > 1 { list.remove(at: index); lines[prompt] = list }
            advance()
            return
        }
        let line = Line()
        list.insert(line, at: index + 1)
        lines[prompt] = list
        focus = Focus(prompt: prompt, line: line.id)
    }

    /// Backspace on an empty line removes it and puts the cursor at the end of the line above.
    func backspaceOnEmpty(line id: UUID, in prompt: Prompt) {
        guard var list = lines[prompt], let index = list.firstIndex(where: { $0.id == id }) else { return }
        if list.count > 1 {
            list.remove(at: index)
            lines[prompt] = list
            focus = Focus(prompt: prompt, line: list[max(0, index - 1)].id)
        } else if let previous = prompt.previous, let last = lines(for: previous).last {
            focus = Focus(prompt: previous, line: last.id)
            pruneBlankLines(except: previous)
        }
    }

    /// A text view became first responder because the person tapped it.
    func didFocus(line id: UUID, in prompt: Prompt) {
        guard focus != Focus(prompt: prompt, line: id) else { return }
        focus = Focus(prompt: prompt, line: id)
        pruneBlankLines(except: prompt)
    }

    /// The Next / Done button above the keyboard.
    func advance() {
        guard let current = focus?.prompt else { return }
        if let next = current.next { moveFocus(to: next) } else { endEditing() }
    }

    /// A prompt chip above the keyboard, or a tap on a prompt elsewhere.
    func moveFocus(to prompt: Prompt) {
        var list = lines(for: prompt)
        if let last = list.last, last.isBlank {
            focus = Focus(prompt: prompt, line: last.id)
        } else {
            let line = Line()
            list.append(line)
            lines[prompt] = list
            focus = Focus(prompt: prompt, line: line.id)
        }
        pruneBlankLines(except: prompt)
    }

    func endEditing() {
        focus = nil
        pruneBlankLines(except: nil)
    }

    /// Drops empty lines the cursor has left behind, keeping one line per prompt.
    private func pruneBlankLines(except keep: Prompt?) {
        for prompt in Prompt.allCases where prompt != keep {
            let list = lines(for: prompt)
            let kept = list.filter { !$0.isBlank }
            let next = kept.isEmpty ? [list.first ?? Line()].map { Line(id: $0.id, text: "") } : kept
            if next != list { lines[prompt] = next }
        }
    }

    private static func texts(of entry: DayEntry) -> [Prompt: [String]] {
        Dictionary(uniqueKeysWithValues: Prompt.allCases.map { ($0, entry.bullets(for: $0).map(\.text)) })
    }
}
