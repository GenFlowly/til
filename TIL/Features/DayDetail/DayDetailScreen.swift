import SwiftUI

struct DayDetailScreen: View {
    let day: DayKey
    @Environment(Journal.self) private var journal
    @State private var model: DayDetailViewModel?
    @State private var editor: EditorRequest?
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        Group {
            if let model { content(model) } else { TILColor.bgCanvas }
        }
        .background(TILColor.bgCanvas.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(TILColor.bgCanvas, for: .navigationBar)
        .task(id: journal.revision) {
            if model == nil { model = DayDetailViewModel(journal: journal, day: day) }
            await model?.load()
        }
        .entryEditor($editor)
    }

    private func content(_ model: DayDetailViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TILSpace.s18) {
                HStack {
                    Text(model.title)
                        .font(TILFont.title)
                        .foregroundStyle(TILColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("detail.title")
                    Spacer()
                    DayRing(filled: model.entry.filledPrompts, size: .medium)
                }
                VStack(spacing: 0) {
                    ForEach(Prompt.allCases) { prompt in
                        section(prompt, model: model)
                        if prompt.next != nil { Hairline().padding(.horizontal, TILSpace.s16) }
                    }
                }
                .card()
                .clipShape(RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
            }
            .padding(.horizontal, TILSpace.s20)
            .padding(.top, TILSpace.s8)
            .padding(.bottom, TILSpace.s24)
        }
        .safeAreaInset(edge: .bottom) { pager(model) }
    }

    @ViewBuilder
    private func section(_ prompt: Prompt, model: DayDetailViewModel) -> some View {
        let bullets = model.entry.bullets(for: prompt)
        let value = bullets.isEmpty ? "Empty" : bullets.map(\.text).joined(separator: ". ")
        if model.isEditable {
            Button {
                editor = EditorRequest(day: model.day, focus: prompt)
            } label: {
                sectionBody(prompt, bullets: bullets, emptyText: "Add a note")
            }
            .buttonStyle(RowButtonStyle())
            .accessibilityLabel(prompt.title)
            .accessibilityValue(value)
            .accessibilityHint("Edit")
            .accessibilityIdentifier("detail.section.\(prompt.rawValue)")
        } else {
            // Past days are locked: shown, not editable.
            sectionBody(prompt, bullets: bullets, emptyText: "Nothing written")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(prompt.title)
                .accessibilityValue(value)
                .accessibilityIdentifier("detail.section.\(prompt.rawValue)")
        }
    }

    private func sectionBody(_ prompt: Prompt, bullets: [Bullet], emptyText: String) -> some View {
        VStack(alignment: .leading, spacing: TILSpace.s10) {
            HStack(spacing: TILSpace.s10) {
                PromptTile(prompt: prompt, size: .small)
                Text(prompt.title).font(TILFont.footnoteEmphasized).foregroundStyle(TILColor.textSecondary)
            }
            if bullets.isEmpty {
                Text(emptyText).font(TILFont.body).foregroundStyle(TILColor.textSecondary)
            } else {
                VStack(alignment: .leading, spacing: TILSpace.s6) {
                    ForEach(bullets) { BulletText(prompt: prompt, text: $0.text, style: .body) }
                }
            }
        }
        .padding(EdgeInsets(top: 14, leading: 16, bottom: 16, trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func pager(_ model: DayDetailViewModel) -> some View {
        // Side by side at regular sizes; stacked at accessibility sizes so weekday names never break mid-word.
        let stacked = dynamicType.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout())
        return layout {
            Button { Task { await model.showPrevious() } } label: {
                Label(stacked ? "Previous day" : model.previousTitle, systemImage: "chevron.left").labelStyle(PagerLabelStyle(leading: true))
            }
            .accessibilityLabel("Previous day, \(model.previousTitle)")
            .accessibilityIdentifier("detail.previous")
            if !stacked { Spacer() }
            if model.canShowNext {
                Button { Task { await model.showNext() } } label: {
                    Label(stacked ? "Next day" : model.nextTitle, systemImage: "chevron.right").labelStyle(PagerLabelStyle(leading: false))
                }
                .accessibilityLabel("Next day, \(model.nextTitle)")
                .accessibilityIdentifier("detail.next")
            }
        }
        .font(TILFont.subheadEmphasized)
        .foregroundStyle(TILColor.textPrimary)
        .padding(.horizontal, TILSpace.s20)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(TILColor.bgCanvas)
    }
}

private struct PagerLabelStyle: LabelStyle {
    let leading: Bool
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: TILSpace.s6) {
            if leading { configuration.icon.font(.system(.footnote, weight: .bold)) }
            configuration.title
            if !leading { configuration.icon.font(.system(.footnote, weight: .bold)) }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
