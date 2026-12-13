import SwiftUI
import UIKit

/// Colour tokens. Names and values match the Figma "Color" collection (iOS code syntax TILColor.*),
/// with Light and Dark variants in the asset catalog. Every text and icon pairing meets WCAG AA.
enum TILColor {
    static let bgCanvas = Color(.bgCanvas)
    static let bgSurface = Color(.bgSurface)
    static let textPrimary = Color(.textPrimary)
    static let textSecondary = Color(.textSecondary)
    static let borderHairline = Color(.borderHairline)
    static let ringTrack = Color(.ringTrack)
    static let accentLearnt = Color(.accentLearnt)
    static let accentDone = Color(.accentDone)
    static let accentNext = Color(.accentNext)
    static let accentDestructive = Color(.accentDestructive)
    /// Red for words (Delete all entries). The accent is too dark to read on a dark card.
    static let textDestructive = Color(.textDestructive)
    static let tintLearnt = Color(.tintLearnt)
    static let tintDone = Color(.tintDone)
    static let tintNext = Color(.tintNext)
    static let streakBg = Color(.streakBg)
    static let streakText = Color(.streakText)
    static let accessoryBg = Color(.accessoryBg)
    static let accessoryBorder = Color(.accessoryBorder)
}

/// Type styles from Figma. Headings use SF Pro Rounded, everything else SF Pro; all follow Dynamic Type.
enum TILFont {
    static let largeTitle = Font.system(.largeTitle, design: .rounded, weight: .bold)
    static let title = Font.system(.title, design: .rounded, weight: .bold)
    /// Entry-flow questions and calendar month names (Figma "Heading/Stat").
    static let question = Font.system(.title2, design: .rounded, weight: .bold)
    static let headline = Font.system(.headline)
    static let body = Font.system(.body)
    static let callout = Font.system(.subheadline)
    static let subhead = Font.system(.subheadline)
    static let subheadEmphasized = Font.system(.subheadline, weight: .semibold)
    static let footnoteEmphasized = Font.system(.footnote, weight: .semibold)
    static let footnote = Font.system(.footnote, weight: .medium)
    static let caption = Font.system(.caption, weight: .medium)
    /// Small caps labels ("OUTCOME", "FELL SHORT").
    static let label = Font.system(.caption, weight: .bold)
}

enum TILSpace {
    static let s2: CGFloat = 2, s4: CGFloat = 4, s6: CGFloat = 6, s8: CGFloat = 8, s10: CGFloat = 10, s12: CGFloat = 12
    static let s14: CGFloat = 14, s16: CGFloat = 16, s18: CGFloat = 18, s20: CGFloat = 20, s24: CGFloat = 24
}

enum TILRadius {
    static let xs: CGFloat = 6, sm: CGFloat = 8, md: CGFloat = 9, lg: CGFloat = 18
}

extension View {
    /// bg/surface card with radius/lg corners.
    func card() -> some View {
        background(TILColor.bgSurface, in: RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
    }
}

/// Line height of a text style at the current Dynamic Type size, for aligning dots to the first line.
@MainActor
func textLineHeight(for style: UIFont.TextStyle, _ size: DynamicTypeSize) -> CGFloat {
    let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
    return UIFont.preferredFont(forTextStyle: style, compatibleWith: traits).lineHeight
}
