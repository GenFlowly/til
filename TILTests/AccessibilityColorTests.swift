import Testing
import UIKit
@testable import TIL

/// Loads the colours shipped in the asset catalog, in light and dark, and checks WCAG AA contrast:
/// 4.5:1 for text, 3:1 for icons, rings and other graphics.
@Suite("Colour contrast (WCAG AA)")
struct AccessibilityColorTests {
    enum Need: Double { case text = 4.5, graphic = 3.0 }

    static let pairs: [(String, String, Need)] = [
        ("textPrimary", "bgCanvas", .text), ("textPrimary", "bgSurface", .text),
        ("textSecondary", "bgCanvas", .text), ("textSecondary", "bgSurface", .text),
        ("textPrimary", "tintLearnt", .text), ("textPrimary", "tintDone", .text), ("textPrimary", "tintNext", .text),
        ("streakText", "streakBg", .text), ("textPrimary", "streakBg", .text),
        ("textPrimary", "accessoryBg", .text), ("textSecondary", "accessoryBg", .graphic),
        ("accentLearnt", "bgCanvas", .graphic), ("accentLearnt", "bgSurface", .graphic), ("accentLearnt", "tintLearnt", .graphic),
        ("accentDone", "bgCanvas", .graphic), ("accentDone", "bgSurface", .graphic), ("accentDone", "tintDone", .graphic),
        ("accentNext", "bgCanvas", .graphic), ("accentNext", "bgSurface", .graphic), ("accentNext", "tintNext", .graphic),
        // v0.2: swipe-to-delete button, undo toast, and the check glyph on answered rows.
        ("accentDestructive", "bgSurface", .graphic), ("accentDestructive", "bgCanvas", .graphic),
        ("bgCanvas", "textPrimary", .text),
        ("bgCanvas", "accentDone", .graphic), ("bgCanvas", "accentLearnt", .graphic), ("bgCanvas", "accentNext", .graphic),
        // v0.3: Delete all entries in Settings.
        ("textDestructive", "bgSurface", .text), ("textDestructive", "bgCanvas", .text),
    ]

    /// iOS draws the swipe action's glyph and label in white on the tint.
    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func whiteOnDestructiveIsReadable(_ style: UIUserInterfaceStyle) throws {
        let traits = UITraitCollection(userInterfaceStyle: style)
        let red = try #require(UIColor(named: "accentDestructive", in: .main, compatibleWith: traits)).resolvedColor(with: traits)
        #expect(Self.ratio(.white, red) >= 4.5)
    }

    static func luminance(_ color: UIColor) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        func channel(_ c: CGFloat) -> Double { let c = Double(c); return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    static func ratio(_ a: UIColor, _ b: UIColor) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func everyPairingMeetsAA(_ style: UIUserInterfaceStyle) throws {
        let traits = UITraitCollection(userInterfaceStyle: style)
        var failures: [String] = []
        for (fg, bg, need) in Self.pairs {
            let foreground = try #require(UIColor(named: fg, in: .main, compatibleWith: traits))
            let background = try #require(UIColor(named: bg, in: .main, compatibleWith: traits))
            let r = Self.ratio(foreground.resolvedColor(with: traits), background.resolvedColor(with: traits))
            if r < need.rawValue { failures.append("\(fg) on \(bg): \(String(format: "%.2f", r)):1 < \(need.rawValue)") }
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    @Test func lightAndDarkReallyDiffer() throws {
        for name in ["bgCanvas", "bgSurface", "textPrimary", "accentLearnt"] {
            let color = try #require(UIColor(named: name, in: .main, compatibleWith: nil))
            let light = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
            let dark = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
            #expect(Self.ratio(light, dark) > 1.5, "\(name) should change between appearances")
        }
    }
}
