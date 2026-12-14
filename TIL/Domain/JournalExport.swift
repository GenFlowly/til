import Foundation

/// Every entry as one Markdown document, newest day first.
enum JournalExport {
    static func markdown(_ entries: [DayEntry], calendar: Calendar) -> String {
        var lines = ["# \(String(localized: "TIL entries", comment: "Title of the export, and its file name"))", ""]
        if entries.isEmpty { lines.append(String(localized: "Nothing written yet.")) }
        for entry in entries.sorted(by: { $0.day > $1.day }) {
            lines.append("## \(DayFormat.full(entry.day, calendar: calendar))")
            lines.append("")
            if let check = entry.promiseCheck {
                lines.append(String(localized: "Yesterday\u{2019}s promise: \(check.summary)"))
                lines.append("")
            }
            for section in EntrySection.allCases where entry.filledSections.contains(section) {
                lines.append("### \(section.title)")
                if section == .tomorrow {
                    if let promise = entry.promise { lines.append("- \(promise.sentence)") }
                    if let done = entry.promise?.doneWhenSentence ?? (entry.has(.doneWhen) ? String(localized: "Done when \(entry.value(.doneWhen)).") : nil) {
                        lines.append("- \(done)")
                    }
                } else {
                    for field in EntryField.allCases where field.section == section && entry.has(field) {
                        let value = field == .cause ? (entry.cause?.title ?? entry.value(field)) : DayEntry.trimmed(entry.value(field))
                        lines.append("- " + String(localized: "\(field.label): \(value)", comment: "A field and its answer in the export, such as \"Outcome: Shipped the fix\""))
                    }
                }
                lines.append("")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Exports live in their own folder so they can all be found and removed.
    static var folder: URL { FileManager.default.temporaryDirectory.appendingPathComponent("Export", isDirectory: true) }

    /// Writes "TIL entries.md" for the share sheet. The file is a plain copy of every entry, so it exists only while
    /// the sheet is open: the caller removes it when the sheet closes, and launch sweeps up anything left behind.
    static func writeFile(_ markdown: String) throws -> URL {
        let directory = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(String(localized: "TIL entries") + ".md")
        try Data(markdown.utf8).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    /// Removes every export, including the one v0.2 left directly in the temporary folder.
    static func removeFiles() {
        let manager = FileManager.default
        try? manager.removeItem(at: folder)
        try? manager.removeItem(at: manager.temporaryDirectory.appendingPathComponent("TIL entries.md"))
    }
}
