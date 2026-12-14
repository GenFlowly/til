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
        case .off: return String(localized: "Off", comment: "Timebox or iCloud switched off")
        case .saving: return String(localized: "Saving…")
        case .full: return String(localized: "iCloud is full")
        case .saved(nil): return String(localized: "Saved")
        case .saved(let date?):
            if now.timeIntervalSince(date) < 60 { return String(localized: "Saved · just now") }
            let relative = RelativeDateTimeFormatter()
            relative.unitsStyle = .short
            return String(localized: "Saved · \(relative.localizedString(for: date, relativeTo: now))", comment: "%@ is how long ago, such as \"10 min. ago\"")
        }
    }

    /// Only when entries aren't reaching iCloud, and what to do about it.
    static func footnote(_ status: CloudSync.Status) -> String? {
        switch status {
        case .off: String(localized: "iCloud is off for TIL, so entries are only on this iPhone. Turn it on in the Settings app › your name › iCloud.")
        case .full: String(localized: "New entries stay on this iPhone until there’s space in iCloud.")
        case .saving, .saved: nil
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
        case .off: String(localized: "Every day is removed from this iPhone. This can’t be undone. Export first if you want a copy.")
        case .saving, .saved, .full: String(localized: "Every day is removed from this iPhone and from iCloud, so your other devices lose them too. This can’t be undone. Export first if you want a copy.")
        }
    }
}
