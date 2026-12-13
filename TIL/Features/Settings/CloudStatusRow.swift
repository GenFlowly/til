import SwiftUI

/// The iCloud line in Settings › Data. A status, not a control: iCloud is switched per app in the Settings app,
/// and a second switch here would be redundant.
struct CloudStatusRow: View {
    let status: CloudSync.Status
    let now: Date

    var body: some View {
        HStack(spacing: TILSpace.s8) {
            Text("iCloud").foregroundStyle(TILColor.textPrimary)
            Spacer(minLength: TILSpace.s8)
            Image(systemName: CloudStatusText.symbol(status))
                .foregroundStyle(status == .off || status == .full ? TILColor.textSecondary : TILColor.accentNext)
                .accessibilityHidden(true)
            Text(CloudStatusText.value(status, now: now))
                .font(TILFont.callout)
                .foregroundStyle(TILColor.textSecondary)
        }
        .padding(.horizontal, TILSpace.s16)
        .frame(minHeight: 48)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settings.icloud")
    }
}

/// The words for each sync status, kept apart from the view so they can be tested.
enum CloudStatusText {
    static func value(_ status: CloudSync.Status, now: Date) -> String {
        switch status {
        case .off: return "Off"
        case .saving: return "Saving…"
        case .full: return "iCloud is full"
        case .saved(nil): return "Saved"
        case .saved(let date?):
            if now.timeIntervalSince(date) < 60 { return "Saved · just now" }
            let relative = RelativeDateTimeFormatter()
            relative.unitsStyle = .short
            return "Saved · \(relative.localizedString(for: date, relativeTo: now))"
        }
    }

    static func footnote(_ status: CloudSync.Status) -> String {
        switch status {
        case .off: "iCloud is off for TIL, so entries are only on this iPhone. Turn it on in the Settings app › your name › iCloud."
        case .full: "New entries stay on this iPhone until there’s space in iCloud."
        case .saving, .saved: "Entries are end-to-end encrypted in your iCloud and come back on any iPhone signed in to it."
        }
    }

    static func symbol(_ status: CloudSync.Status) -> String {
        switch status {
        case .off: "icloud.slash"
        case .full: "exclamationmark.icloud"
        case .saving: "arrow.clockwise.icloud"
        case .saved: "checkmark.icloud"
        }
    }

    /// What "Delete all entries" will reach, said before it happens.
    static func deleteMessage(_ status: CloudSync.Status) -> String {
        switch status {
        case .off: "Every day is removed from this iPhone. This can’t be undone. Export first if you want a copy."
        case .saving, .saved, .full: "Every day is removed from this iPhone and from iCloud, so your other devices lose them too. This can’t be undone. Export first if you want a copy."
        }
    }
}
