import SwiftUI

// Pieces of the Today tab, matching the Figma components in Components › Today.

/// The last seven days in Today's header: a dot per day, oldest first. A miss is a ring, not a reset.
struct WeekStrip: View {
    let days: [DayViewModel.WeekDay]
    let summary: String
    var alignment: HorizontalAlignment = .trailing
    @ScaledMetric(relativeTo: .caption) private var dot: CGFloat = 10

    var body: some View {
        VStack(alignment: alignment, spacing: 7) {
            FieldLabel(text: String(localized: "Last 7 days"))
            HStack(spacing: 6) {
                ForEach(days) { day in
                    WeekDot(state: day.state).frame(width: dot, height: dot)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last 7 days")
        .accessibilityValue(summary)
        .accessibilityIdentifier("today.week")
    }
}

/// Complete: filled. Missed: a ring in the secondary text colour (3:1 on the canvas). Today: dashed until complete.
struct WeekDot: View {
    let state: DayViewModel.WeekDay.State

    var body: some View {
        switch state {
        case .complete:
            Circle().fill(TILColor.accentNext)
        case .missed:
            Circle().strokeBorder(TILColor.textSecondary, lineWidth: 1.5)
        case .open:
            Circle().strokeBorder(TILColor.accentNext, style: StrokeStyle(lineWidth: 1.5, dash: [2.4, 2]))
        }
    }
}

/// Today's one next action: opens the entry flow where today's writing stopped.
struct WriteRow: View {
    let title: String
    let detail: String
    let action: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var badge: CGFloat = 30

    var body: some View {
        Button(action: action) {
            HStack(spacing: TILSpace.s12) {
                Image(systemName: "pencil")
                    .font(.system(size: badge * 0.5, weight: .semibold))
                    .foregroundStyle(TILColor.accentDone)
                    .frame(width: badge, height: badge)
                    .background(TILColor.tintDone, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: TILSpace.s2) {
                    Text(title).font(TILFont.subheadEmphasized).foregroundStyle(TILColor.textPrimary)
                    Text(detail).font(TILFont.footnote).foregroundStyle(TILColor.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(TILFont.footnoteEmphasized)
                    .foregroundStyle(TILColor.textSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, TILSpace.s16)
            .padding(.vertical, TILSpace.s14)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .overlay(
                RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous)
                    .strokeBorder(TILColor.textSecondary.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            )
            .contentShape(RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(detail)
        .accessibilityIdentifier("today.write")
    }
}

/// Yesterday's promise with Yes / Partly / No inside the same card. The buttons share the width, and stack at
/// large text sizes so "Partly" never breaks.
struct PromiseCheckCard: View {
    let promise: TomorrowPromise
    let answer: (PromiseCheck) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        let buttons = dynamicType >= .xxLarge
            ? AnyLayout(VStackLayout(spacing: TILSpace.s8))
            : AnyLayout(HStackLayout(spacing: TILSpace.s8))
        VStack(alignment: .leading, spacing: TILSpace.s12) {
            VStack(alignment: .leading, spacing: TILSpace.s6) {
                FieldLabel(text: String(localized: "Yesterday you said"))
                Text(promise.sentence)
                    .font(TILFont.headline)
                    .foregroundStyle(TILColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let done = promise.doneWhenSentence {
                    Text(done)
                        .font(TILFont.footnote)
                        .foregroundStyle(TILColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("day.promise")
            Hairline()
            VStack(alignment: .leading, spacing: TILSpace.s8) {
                Text("Did it happen?").font(TILFont.subhead).foregroundStyle(TILColor.textSecondary)
                buttons {
                    ForEach(PromiseCheck.allCases) { check in
                        ChoiceButton(title: check.buttonTitle, identifier: "day.promise.\(check.rawValue)",
                                     fill: TILColor.bgCanvas, fillsWidth: true) { answer(check) }
                    }
                }
            }
        }
        .padding(TILSpace.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
