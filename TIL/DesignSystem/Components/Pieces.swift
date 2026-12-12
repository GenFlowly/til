import SwiftUI

/// Glyph tile for a prompt: tint fill, accent glyph.
struct PromptTile: View {
    enum Size { case regular, small }
    let prompt: Prompt
    var size: Size = .regular

    private var side: CGFloat { size == .regular ? 34 : 26 }
    private var glyph: CGFloat { size == .regular ? 17 : 13 }
    private var radius: CGFloat { size == .regular ? TILRadius.md : TILRadius.xs }

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(prompt.tint)
            .frame(width: side, height: side)
            .overlay(Image(systemName: prompt.symbol).font(.system(size: glyph, weight: .regular)).foregroundStyle(prompt.accent))
            .accessibilityHidden(true)
    }
}

/// Before each prompt label in the editor: an accent ring, then a tinted check once the prompt has a bullet.
struct SectionMarker: View {
    let prompt: Prompt
    let done: Bool

    var body: some View {
        ZStack {
            if done {
                Circle().fill(prompt.tint)
                Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(prompt.accent)
            } else {
                Circle().strokeBorder(prompt.accent, lineWidth: 1.5)
            }
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }
}

/// A read-only bullet: accent dot aligned to the first line of text.
struct BulletText: View {
    enum Style { case body, callout }
    let prompt: Prompt
    let text: String
    var style: Style = .callout
    @Environment(\.dynamicTypeSize) private var dynamicType
    @ScaledMetric(relativeTo: .subheadline) private var calloutDot: CGFloat = 5
    @ScaledMetric(relativeTo: .body) private var bodyDot: CGFloat = 6

    var body: some View {
        let font: UIFont.TextStyle = style == .body ? .body : .subheadline
        let dot: CGFloat = style == .body ? bodyDot : calloutDot
        HStack(alignment: .top, spacing: TILSpace.s12) {
            Circle().fill(prompt.accent).frame(width: dot, height: dot)
                .padding(.top, (textLineHeight(for: font, dynamicType) - dot) / 2)
            Text(text)
                .font(style == .body ? TILFont.body : TILFont.callout)
                .foregroundStyle(TILColor.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct StreakPill: View {
    let days: Int

    var body: some View {
        Text("\(days)-day streak")
            .font(TILFont.subheadEmphasized)
            .foregroundStyle(TILColor.streakText)
            .padding(.horizontal, TILSpace.s12)
            .frame(minHeight: 32)
            .background(TILColor.streakBg, in: Capsule())
            .accessibilityIdentifier("today.streak")
    }
}

struct Hairline: View {
    var body: some View {
        Rectangle().fill(TILColor.borderHairline).frame(height: 1).accessibilityHidden(true)
    }
}

/// One number in the calendar stats card.
struct StatView: View {
    let value: Int
    let label: String
    @ScaledMetric(relativeTo: .title2) private var size: CGFloat = 24

    var body: some View {
        VStack(alignment: .leading, spacing: TILSpace.s2) {
            Text("\(value)").font(.system(size: size, weight: .bold, design: .rounded)).foregroundStyle(TILColor.textPrimary)
            Text(label).font(TILFont.caption).foregroundStyle(TILColor.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(EdgeInsets(top: 12, leading: 14, bottom: 10, trailing: 14))
        .accessibilityElement(children: .combine)
    }
}
