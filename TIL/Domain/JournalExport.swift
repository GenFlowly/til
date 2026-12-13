import Foundation

/// Every entry as one Markdown document, newest day first.
enum JournalExport {
    static func markdown(_ entries: [DayEntry], calendar: Calendar) -> String {
        var lines = ["# TIL entries", ""]
        if entries.isEmpty { lines.append("Nothing written yet.") }
        for entry in entries.sorted(by: { $0.day > $1.day }) {
            lines.append("## \(DayFormat.full(entry.day, calendar: calendar))")
            lines.append("")
            if let check = entry.promiseCheck {
                lines.append("Yesterday\u{2019}s promise: \(check.summary)")
                lines.append("")
            }
            for section in EntrySection.allCases where entry.filledSections.contains(section) {
                lines.append("### \(section.title)")
                if section == .tomorrow {
                    if let promise = entry.promise { lines.append("- \(promise.sentence)") }
                    if let done = entry.promise?.doneWhenSentence ?? (entry.has(.doneWhen) ? "Done when \(entry.value(.doneWhen))." : nil) {
                        lines.append("- \(done)")
                    }
                } else {
                    for field in EntryField.allCases where field.section == section && entry.has(field) {
                        let value = field == .cause ? (entry.cause?.title ?? entry.value(field)) : DayEntry.trimmed(entry.value(field))
                        lines.append("- \(field.label): \(value)")
                    }
                }
                lines.append("")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Writes the export to a temporary "TIL entries.md" for the share sheet.
    static func writeFile(_ markdown: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("TIL entries.md")
        try Data(markdown.utf8).write(to: url, options: .atomic)
        return url
    }
}
