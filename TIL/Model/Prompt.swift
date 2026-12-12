import SwiftUI

/// The three things recorded every day. Raw values are persisted; never rename them.
enum Prompt: String, CaseIterable, Identifiable, Sendable, Codable {
    case learnt
    case accomplished
    case improvement

    var id: String { rawValue }

    var title: String {
        switch self {
        case .learnt: "Today I learnt"
        case .accomplished: "What I accomplished"
        case .improvement: "One improvement for tomorrow"
        }
    }

    var shortTitle: String {
        switch self {
        case .learnt: "Learnt"
        case .accomplished: "Accomplished"
        case .improvement: "Tomorrow"
        }
    }

    var symbol: String {
        switch self {
        case .learnt: "book"
        case .accomplished: "flag"
        case .improvement: "leaf"
        }
    }

    var accent: Color {
        switch self {
        case .learnt: TILColor.accentLearnt
        case .accomplished: TILColor.accentDone
        case .improvement: TILColor.accentNext
        }
    }

    var tint: Color {
        switch self {
        case .learnt: TILColor.tintLearnt
        case .accomplished: TILColor.tintDone
        case .improvement: TILColor.tintNext
        }
    }

    var next: Prompt? {
        let all = Prompt.allCases
        let index = all.firstIndex(of: self)!
        return index + 1 < all.count ? all[index + 1] : nil
    }

    var previous: Prompt? {
        let all = Prompt.allCases
        let index = all.firstIndex(of: self)!
        return index > 0 ? all[index - 1] : nil
    }
}
