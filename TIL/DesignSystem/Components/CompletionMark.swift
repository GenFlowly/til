import SwiftUI

/// The Day complete mark: the three prompt colours closed into one ring around a white disc,
/// with a check that draws itself. Animations are skipped when Reduce Motion is on.
struct CompletionMark: View {
    var animated: Bool = true
    @State private var ringIn = false
    @State private var discIn = false
    @State private var checkIn = false

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(AngularGradient(colors: [TILColor.accentLearnt, TILColor.accentDone, TILColor.accentNext, TILColor.accentLearnt],
                                              center: .center, startAngle: .degrees(-90), endAngle: .degrees(270)),
                              lineWidth: 14)
                .rotationEffect(.degrees(ringIn ? 0 : -120))
                .scaleEffect(ringIn ? 1 : 0.86)
                .opacity(ringIn ? 1 : 0)
            Circle()
                .fill(TILColor.bgSurface)
                .frame(width: 140, height: 140)
                .shadow(color: TILColor.textPrimary.opacity(0.08), radius: 14, y: 10)
                .scaleEffect(discIn ? 1 : 0.6)
                .opacity(discIn ? 1 : 0)
            CheckShape()
                .trim(from: 0, to: checkIn ? 1 : 0)
                .stroke(TILColor.textPrimary, style: StrokeStyle(lineWidth: 7.2, lineCap: .round, lineJoin: .round))
                .frame(width: 84, height: 84)
        }
        .frame(width: 184, height: 184)
        .accessibilityHidden(true)
        .onAppear {
            guard animated else {
                ringIn = true; discIn = true; checkIn = true
                return
            }
            withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 1)) { ringIn = true }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.62).delay(0.35)) { discIn = true }
            withAnimation(.easeOut(duration: 0.45).delay(0.8)) { checkIn = true }
        }
    }
}

/// Check stroke on a 64 x 64 grid, scaled to the frame.
struct CheckShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 64
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 17 * s, y: rect.minY + 33.5 * s))
        path.addLine(to: CGPoint(x: rect.minX + 27.5 * s, y: rect.minY + 44 * s))
        path.addLine(to: CGPoint(x: rect.minX + 47 * s, y: rect.minY + 23 * s))
        return path
    }
}

#Preview { CompletionMark().padding().background(TILColor.bgCanvas) }
