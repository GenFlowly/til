import SwiftUI
import UIKit

struct DayCompleteView: View {
    let day: DayKey
    let onDone: () -> Void
    @Environment(Journal.self) private var journal
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showText = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Done", action: onDone)
                    .font(TILFont.headline)
                    .foregroundStyle(TILColor.textPrimary)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityIdentifier("complete.done")
            }
            .padding(.horizontal, TILSpace.s20)
            Spacer()
            CompletionMark(animated: !reduceMotion)
            VStack(spacing: TILSpace.s4) {
                Text("Day complete")
                    .font(TILFont.largeTitle)
                    .foregroundStyle(TILColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("complete.title")
                Text(DayFormat.long(day, calendar: journal.calendar))
                    .font(TILFont.subhead)
                    .foregroundStyle(TILColor.textSecondary)
            }
            .multilineTextAlignment(.center)
            .padding(.top, 34)
            .opacity(showText ? 1 : 0)
            .offset(y: showText ? 0 : 10)
            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(TILColor.bgCanvas.ignoresSafeArea())
        .onAppear {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            if reduceMotion { showText = true } else { withAnimation(.easeOut(duration: 0.5).delay(1.1)) { showText = true } }
        }
    }
}
