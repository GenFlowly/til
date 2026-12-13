import SwiftUI

/// One day's progress: a segment per section, coloured when that section has an answer.
/// Clockwise from 12 o'clock: Accomplished, Fell short, Tomorrow.
struct DayRing: View {
    enum Size {
        case xl, large, medium, cell, small

        var diameter: CGFloat {
            switch self { case .xl: 112; case .large: 88; case .medium: 40; case .cell: 38; case .small: 30 }
        }
        var lineWidth: CGFloat {
            switch self { case .xl: 11; case .large: 7.3; case .medium: 5; case .cell: 4.2; case .small: 3.75 }
        }
        /// Visible gap between segments, before round caps.
        var gapDegrees: Double {
            switch self { case .xl, .large: 18; default: 34 }
        }
    }

    let filled: Set<EntrySection>
    var size: Size = .large

    var body: some View {
        ZStack {
            ForEach(Array(EntrySection.allCases.enumerated()), id: \.element) { index, section in
                Circle()
                    .inset(by: size.lineWidth / 2)
                    .trim(from: 0, to: (120 - size.gapDegrees) / 360)
                    .stroke(filled.contains(section) ? section.accent : TILColor.ringTrack,
                            style: StrokeStyle(lineWidth: size.lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90 + Double(index) * 120))
            }
        }
        .frame(width: size.diameter, height: size.diameter)
        .accessibilityHidden(true)
    }
}

#Preview {
    HStack { DayRing(filled: [.accomplished, .fellShort]); DayRing(filled: Set(EntrySection.allCases), size: .small) }
        .padding().background(TILColor.bgCanvas)
}
