import SwiftUI

/// A row that swipes left to reveal Delete, and deletes straight away when swiped most of the way.
/// While swiped it lifts into its own pill: ring/track fill and rounded trailing corners, so it is clear which answer
/// the action belongs to (as in Reminders). Built on a horizontal scroll view, so UIKit sorts horizontal swipes from
/// vertical scrolling. Long press offers Copy and Delete; VoiceOver gets Delete as an action.
struct SwipeToDeleteRow<Label: View>: View {
    let id: String
    /// The row currently swiped open; opening one closes the others.
    @Binding var openRow: String?
    let accessibilityLabel: String
    let accessibilityValue: String
    let copyText: String
    let onTap: () -> Void
    let onDelete: () -> Void
    @ViewBuilder let label: () -> Label

    /// How far a short swipe parks the row, showing the round Delete button.
    static var revealWidth: CGFloat { 92 }
    @State private var offset: CGFloat = 0
    @State private var width: CGFloat = 0
    /// The row's own height. The actions behind it take this height, so a one-line answer isn't padded out to the
    /// height of the Delete button and its caption.
    @State private var rowHeight: CGFloat = 0
    @State private var deleting = false

    private var swiped: Bool { offset > 1 }
    /// Past this, letting go deletes.
    private var fullThreshold: CGFloat { max(SwipeSnap.fullFraction * width, Self.revealWidth * 1.5) }
    private var pastFull: Bool { width > 0 && offset > fullThreshold }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    row(proxy)
                        .containerRelativeFrame(.horizontal)
                        .id("row")
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
                    actions(proxy)
                        .containerRelativeFrame(.horizontal) { length, _ in length * SwipeSnap.trackFraction }
                        .frame(height: rowHeight)
                }
                .background(GeometryReader { geometry in
                    Color.clear
                        .onAppear { width = geometry.size.width / (1 + SwipeSnap.trackFraction) }
                        .onChange(of: geometry.frame(in: .named(id)).minX) { _, minX in reportOffset(-minX) }
                })
            }
            .coordinateSpace(.named(id))
            .scrollTargetBehavior(SwipeSnap(reveal: Self.revealWidth))
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .sensoryFeedback(.impact(weight: .medium), trigger: pastFull) { _, now in now }
            .onChange(of: openRow) { _, open in
                if open != id, swiped { close(proxy) }
            }
            .onChange(of: offset) { _, value in
                if value > 1, openRow != id { openRow = id }
                // Settled at the far end after a full swipe: delete.
                if !deleting, width > 0, value >= width * SwipeSnap.trackFraction - 2 {
                    deleting = true
                    onDelete()
                }
            }
        }
    }

    private func reportOffset(_ value: CGFloat) {
        let clamped = max(0, value)
        if abs(clamped - offset) > 0.5 { offset = clamped }
    }

    private func close(_ proxy: ScrollViewProxy) {
        withAnimation(.snappy) { proxy.scrollTo("row", anchor: .leading) }
    }

    private func row(_ proxy: ScrollViewProxy) -> some View {
        Button {
            if swiped { close(proxy) } else { onTap() }
        } label: {
            label()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, TILSpace.s16)
                .padding(.vertical, TILSpace.s10)
                // At rest the card behind shows through, so a row never needs its card to clip it.
                .background(swiped ? TILColor.ringTrack : Color.clear,
                            in: UnevenRoundedRectangle(bottomTrailingRadius: swiped ? 24 : 0, topTrailingRadius: swiped ? 24 : 0, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = copyText }
            Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(accessibilityValue)
        .accessibilityHint("Double-tap to edit")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Delete", onDelete)
        .accessibilityIdentifier("day.row.\(id)")
    }

    /// Behind the row: a round Delete button after a short swipe, stretching into a capsule that follows the finger.
    /// Both fit the row's height; the "Delete" caption under the button shows only where a row has room for it.
    private func actions(_ proxy: ScrollViewProxy) -> some View {
        let stretched = offset > Self.revealWidth + 8
        // A labelled answer (about 57 pt) keeps the caption; a one-line answer on Today gets the button alone.
        let showsCaption = rowHeight >= 52
        let circle = showsCaption ? min(40, rowHeight - 20) : min(40, max(28, rowHeight - 4))
        let capsule = min(50, max(32, rowHeight - 4))
        return ZStack(alignment: .leading) {
            TILColor.bgSurface
            Button(action: onDelete) {
                if stretched {
                    HStack(spacing: TILSpace.s8) {
                        Image(systemName: "trash").font(.system(size: 17, weight: .semibold))
                        Text("Delete").font(TILFont.subheadEmphasized)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, TILSpace.s16)
                    .frame(width: max(capsule, offset - 28), height: capsule, alignment: .leading)
                    .background(TILColor.accentDestructive, in: Capsule())
                } else {
                    VStack(spacing: 2) {
                        Image(systemName: "trash")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: circle, height: circle)
                            .background(TILColor.accentDestructive, in: Circle())
                        if showsCaption {
                            Text("Delete").font(TILFont.caption).foregroundStyle(TILColor.textSecondary)
                        }
                    }
                    .frame(width: Self.revealWidth)
                }
            }
            .buttonStyle(.plain)
            .padding(.leading, stretched ? 14 : 0)
            .accessibilityLabel("Delete")
            .accessibilityHidden(!swiped)
        }
    }
}

/// Where a swipe comes to rest: closed, parked on Delete, or (past `fullFraction` of the row) all the way, which deletes.
struct SwipeSnap: ScrollTargetBehavior {
    /// Width of the track behind the row, as a fraction of the row.
    static let trackFraction: CGFloat = 0.8
    static let fullFraction: CGFloat = 0.55
    let reveal: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let width = context.containerSize.width
        let end = width * Self.trackFraction
        let proposed = target.rect.minX
        if proposed > max(width * Self.fullFraction, reveal * 1.5) {
            target.rect.origin.x = end
        } else if proposed > reveal / 2 {
            target.rect.origin.x = reveal
        } else {
            target.rect.origin.x = 0
        }
    }
}
