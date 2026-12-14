import SwiftUI

/// Today on a new iPhone while the entries come down from iCloud. The daily question waits, so it never asks about a
/// day already written on the old phone. As in Figma "New iPhone · downloading" and "New iPhone · offline".
struct RestoreScreen: View {
    @Environment(CloudSync.self) private var cloud
    @Environment(Journal.self) private var journal
    @Environment(\.openEntryFlow) private var openEntryFlow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Today")
                    .font(TILFont.largeTitle)
                    .foregroundStyle(TILColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("today.title")
                Text(DayFormat.long(journal.today, calendar: journal.calendar))
                    .font(TILFont.subhead)
                    .foregroundStyle(TILColor.textSecondary)
                RestoreCard(restore: cloud.restore) {
                    cloud.stopWaiting()
                    openEntryFlow(.accomplished)
                }
                .padding(.top, 28)
                if case .downloading = cloud.restore {
                    Text("Today’s question opens once they’re here.")
                        .font(TILFont.footnote)
                        .foregroundStyle(TILColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, TILSpace.s14)
                }
            }
            .padding(.horizontal, TILSpace.s20)
            .padding(.top, TILSpace.s6)
            .padding(.bottom, TILSpace.s24)
        }
        .background(TILColor.bgCanvas.ignoresSafeArea())
    }
}

/// The card in the middle of `RestoreScreen`: downloading with a running count, or offline with a way to write today.
struct RestoreCard: View {
    let restore: CloudSync.Restore
    let writeToday: () -> Void

    private var isOffline: Bool { restore == .offline }

    var body: some View {
        VStack(spacing: TILSpace.s10) {
            Image(systemName: isOffline ? "icloud.slash" : "icloud.and.arrow.down")
                .font(.system(size: 28))
                .foregroundStyle(TILColor.textPrimary)
                .frame(width: 64, height: 64)
                .background(TILColor.ringTrack, in: Circle())
                .accessibilityHidden(true)
            Text(isOffline ? "Can’t reach iCloud right now" : "Getting your entries from iCloud")
                .font(TILFont.headline)
                .foregroundStyle(TILColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("restore.title")
            Text(Self.detail(for: restore))
                .font(TILFont.subhead)
                .foregroundStyle(TILColor.textSecondary)
                .accessibilityIdentifier("restore.detail")
            if isOffline {
                WideButton(title: String(localized: "Write today’s entry"), identifier: "restore.write", action: writeToday)
                    .padding(.top, TILSpace.s4)
            } else {
                IndeterminateBar()
                    .padding(.top, TILSpace.s8)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 28)
        .padding([.horizontal, .bottom], TILSpace.s24)
        .frame(maxWidth: .infinity)
        .background(TILColor.bgSurface, in: RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("restore.card")
    }

    static func detail(for restore: CloudSync.Restore) -> String {
        switch restore {
        case .offline: String(localized: "Your entries will appear here when you’re back online. Nothing is lost.")
        case .downloading(let days) where days > 0: String(localized: "\(days) days so far", comment: "Days downloaded from iCloud")
        default: String(localized: "Checking iCloud…")
        }
    }
}

/// A sliding segment for work of unknown length; it holds still when Reduce Motion is on.
private struct IndeterminateBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var moving = false

    var body: some View {
        GeometryReader { geometry in
            let segment = geometry.size.width * 0.38
            Capsule()
                .fill(TILColor.accentNext)
                .frame(width: segment)
                .offset(x: reduceMotion ? (geometry.size.width - segment) / 2 : (moving ? geometry.size.width - segment : 0))
        }
        .frame(height: 4)
        .background(TILColor.ringTrack, in: Capsule())
        .clipShape(Capsule())
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { moving = true }
        }
    }
}
