import SwiftUI

// Shared pieces matching the Figma components of the same names. Accent colours mark graphics (dots, rings, bars,
// carets); text stays in textPrimary or textSecondary so every label meets WCAG AA in both appearances.

/// Above each section of a day: accent dot and small caps title.
struct SectionHeaderView: View {
    let section: EntrySection
    /// The name to show; the section's full title unless a screen needs a shorter one.
    var title: String?
    @ScaledMetric(relativeTo: .caption) private var dot: CGFloat = 8

    var body: some View {
        let name = title ?? section.title
        HStack(spacing: TILSpace.s8) {
            Circle().fill(section.accent).frame(width: dot, height: dot)
            Text(name.uppercased())
                .font(TILFont.label)
                .tracking(0.6)
                .foregroundStyle(TILColor.textSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Small caps label above an answer ("OUTCOME").
struct FieldLabel: View {
    let text: String
    var emphasized = false

    var body: some View {
        Text(text.uppercased())
            .font(TILFont.label)
            // Spaced capitals are a style of scripts with capitals. Arabic, Hebrew, Hindi, Thai, Chinese, Japanese and
            // Korean have none; spacing breaks Arabic's joined letters and clipped "LAST 7 DAYS" on Today in Arabic.
            .tracking(hasCapitals ? 0.6 : 0)
            .foregroundStyle(emphasized ? TILColor.textPrimary : TILColor.textSecondary)
    }

    private var hasCapitals: Bool { text.uppercased() != text.lowercased() }
}

/// A cause for falling short. Selected: tinted fill and accent border. `outlined` drops the fill, for a chip alone on a
/// wide row (Today), where a pale capsule on white would read as the foreground and fail contrast.
struct CauseChip: View {
    let cause: Cause
    let selected: Bool
    var outlined = false
    var action: (() -> Void)?

    var body: some View {
        let label = Text(cause.title)
            .font(selected ? TILFont.footnoteEmphasized : TILFont.footnote)
            .foregroundStyle(selected ? TILColor.textPrimary : TILColor.textSecondary)
            .padding(.horizontal, TILSpace.s12)
            .padding(.vertical, TILSpace.s6)
            .background(selected && !outlined ? TILColor.tintLearnt : .clear, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? TILColor.accentLearnt : TILColor.borderHairline, lineWidth: 1))
        if let action {
            Button(action: action) { label.frame(minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel(cause.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("cause.\(cause.rawValue)")
        } else {
            label
        }
    }
}

/// Yes / Partly / No for yesterday's promise. On Today the three share the card's width, on the canvas colour.
struct ChoiceButton: View {
    let title: String
    let identifier: String
    var fill = TILColor.bgSurface
    var fillsWidth = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(TILFont.subheadEmphasized)
                .foregroundStyle(TILColor.textPrimary)
                .padding(.horizontal, TILSpace.s14)
                .frame(minWidth: 44, maxWidth: fillsWidth ? .infinity : nil, minHeight: fillsWidth ? 44 : 36)
                .background(fill, in: RoundedRectangle(cornerRadius: TILRadius.md, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: TILRadius.md, style: .continuous).strokeBorder(TILColor.borderHairline))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

/// A finished step collapsed to one line: accent check and the answer, which may carry a bold part
/// ("Yesterday's promise: **Kept**").
struct AnsweredRow: View {
    let color: Color
    let text: Text
    var identifier: String?
    @ScaledMetric(relativeTo: .subheadline) private var mark: CGFloat = 16
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        HStack(alignment: dynamicType.isAccessibilitySize ? .top : .center, spacing: TILSpace.s8) {
            ZStack {
                Circle().fill(color)
                Image(systemName: "checkmark").font(.system(size: mark * 0.55, weight: .bold)).foregroundStyle(TILColor.bgCanvas)
            }
            .frame(width: mark, height: mark)
            .accessibilityHidden(true)
            // Two lines keep the context compact and fit a typical answer whole (one cut off "Shipped the sync retry
            // fix · Pairing with Mia"); at accessibility sizes the whole answer wraps instead of truncating.
            text
                .font(TILFont.subhead)
                .foregroundStyle(TILColor.textSecondary)
                .lineLimit(dynamicType.isAccessibilitySize ? nil : 2)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: dynamicType.isAccessibilitySize)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier ?? "")
    }
}

/// The if-then promise: eyebrow, sentence, and how to tell it's done. Accent bar on the leading edge.
struct PromiseCard: View {
    let eyebrow: String
    let promise: TomorrowPromise
    var identifier = "promise.card"

    var body: some View {
        VStack(alignment: .leading, spacing: TILSpace.s6) {
            FieldLabel(text: eyebrow)
            Text(promise.sentence)
                .font(TILFont.headline)
                .foregroundStyle(TILColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let done = promise.doneWhenSentence {
                Text(done).font(TILFont.footnote).foregroundStyle(TILColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, TILSpace.s12)
        .padding(.horizontal, TILSpace.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .leading) { Rectangle().fill(TILColor.accentNext).frame(width: 4) }
        .card()
        .clipShape(RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

/// Quiet countdown: a ring that fills as the timebox is used, and the time left.
struct TimerRing: View {
    /// 0 at the start, 1 when the time is up.
    let progress: Double
    let text: String
    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 16

    var body: some View {
        HStack(spacing: TILSpace.s6) {
            ZStack {
                Circle().stroke(TILColor.ringTrack, lineWidth: 2)
                Circle().trim(from: 0, to: max(0.001, min(1, progress)))
                    .stroke(TILColor.accentDone, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: size, height: size)
            Text(text).font(TILFont.footnoteEmphasized).foregroundStyle(TILColor.textSecondary).monospacedDigit()
        }
        // A countdown updates every second, so assistive tech treats it as live: give it a full-size target.
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityLabel("Time left")
        .accessibilityValue(text)
        .accessibilityIdentifier("flow.timer")
    }
}

/// Three dots for the three steps, coloured up to the current one.
struct ProgressDots: View {
    let current: EntrySection
    @ScaledMetric(relativeTo: .caption) private var dot: CGFloat = 7

    var body: some View {
        HStack(spacing: 5) {
            ForEach(EntrySection.allCases) { section in
                if section.step <= current.step {
                    Circle().fill(section.accent).frame(width: dot, height: dot)
                } else {
                    Circle().strokeBorder(TILColor.textSecondary.opacity(0.45), lineWidth: 1.5).frame(width: dot, height: dot)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A label with its value, side by side; at accessibility sizes the value goes under the label, as in iOS Settings.
/// Side by side, the two split the width and broke short words mid-letter ("iClou d", "3 mi n").
struct ValueRow<Label: View, Value: View>: View {
    @ViewBuilder let label: Label
    @ViewBuilder let value: Value
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        if dynamicType.isAccessibilitySize {
            VStack(alignment: .leading, spacing: TILSpace.s4) {
                label
                value
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, TILSpace.s10)
        } else {
            HStack {
                label
                Spacer(minLength: TILSpace.s8)
                value
            }
        }
    }
}

/// Sits on top of the keyboard in the entry flow: where you are, and Next or Done.
struct StepBar: View {
    let label: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        HStack {
            Text(label).font(TILFont.subhead).foregroundStyle(TILColor.textSecondary).accessibilityIdentifier("flow.step")
            Spacer()
            // The 44 pt frame is inside the label, so the tap area grows with it. Outside, it grew only the layout:
            // a short word ("تم", Done in Arabic) left a 17 × 22 pt button.
            Button(action: action) {
                Text(actionTitle)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .font(TILFont.headline)
            .foregroundStyle(TILColor.textPrimary)
            .accessibilityIdentifier("flow.next")
        }
        .padding(.horizontal, TILSpace.s16)
        .frame(minHeight: 44)
        .background(TILColor.accessoryBg)
        .overlay(alignment: .top) { Rectangle().fill(TILColor.accessoryBorder).frame(height: 1) }
    }
}

/// Short-lived confirmation with an action, above the tab bar.
struct ToastView: View {
    let message: String
    /// A leading symbol, for confirmations such as a restore from iCloud.
    var systemImage: String?
    /// nil for a plain confirmation with nothing to undo.
    var actionTitle: String?
    var action: () -> Void = {}

    var body: some View {
        HStack(spacing: TILSpace.s10) {
            if let systemImage {
                Image(systemName: systemImage).foregroundStyle(TILColor.bgCanvas).accessibilityHidden(true)
            }
            Text(message).font(TILFont.subhead).foregroundStyle(TILColor.bgCanvas).lineLimit(2)
                .accessibilityIdentifier("toast.message")
            Spacer(minLength: 0)
            if let actionTitle {
                Button(actionTitle, action: action)
                    .font(TILFont.subheadEmphasized)
                    .foregroundStyle(TILColor.bgCanvas)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityIdentifier("toast.action")
            }
        }
        .padding(.leading, TILSpace.s16)
        .padding(.trailing, actionTitle == nil ? TILSpace.s16 : TILSpace.s8)
        .frame(minHeight: 44)
        .background(TILColor.textPrimary, in: RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

/// Full-width secondary button (Close on the Saved screen).
struct WideButton: View {
    let title: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(TILFont.headline)
                .foregroundStyle(TILColor.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(TILColor.bgSurface, in: RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous).strokeBorder(TILColor.borderHairline))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

struct Hairline: View {
    var body: some View {
        Rectangle().fill(TILColor.borderHairline).frame(height: 1).accessibilityHidden(true)
    }
}
