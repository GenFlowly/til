import SwiftUI

struct TodayScreen: View {
    @Environment(Journal.self) private var journal
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var model: TodayViewModel?
    @State private var editor: EditorRequest?

    var body: some View {
        Group {
            if let model { content(model) } else { TILColor.bgCanvas }
        }
        .background(TILColor.bgCanvas.ignoresSafeArea())
        .task(id: journal.revision) {
            if model == nil { model = TodayViewModel(journal: journal) }
            await model?.load()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, model?.day != journal.today { journal.touch() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in journal.touch() }
        .entryEditor($editor)
    }

    private func content(_ model: TodayViewModel) -> some View {
        ScrollView {
            VStack(spacing: TILSpace.s16) {
                header(model)
                progressCard(model)
                promptList(model)
                WeekCard(items: model.week)
            }
            .padding(.horizontal, TILSpace.s20)
            .padding(.top, TILSpace.s6)
            .padding(.bottom, TILSpace.s24)
        }
    }

    private func header(_ model: TodayViewModel) -> some View {
        let stacked = dynamicType >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: TILSpace.s8)) : AnyLayout(HStackLayout(alignment: .bottom))
        return layout {
            titles(model)
            if !stacked { Spacer(minLength: TILSpace.s12) }
            if model.streak > 0 { StreakPill(days: model.streak).padding(.bottom, stacked ? 0 : 3) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func titles(_ model: TodayViewModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Today")
                .font(TILFont.largeTitle)
                .foregroundStyle(TILColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("today.title")
            Text(model.dateText)
                .font(TILFont.subhead)
                .foregroundStyle(TILColor.textSecondary)
                .accessibilityIdentifier("today.date")
        }
    }

    private func progressCard(_ model: TodayViewModel) -> some View {
        HStack(spacing: TILSpace.s18) {
            DayRing(filled: model.entry.filledPrompts, size: .large)
            Text(model.progressText)
                .font(TILFont.title)
                .foregroundStyle(TILColor.textPrimary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, TILSpace.s20)
        .padding(.vertical, TILSpace.s16)
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Today's progress")
        .accessibilityValue("\(model.filledCount) of 3 complete")
        .accessibilityIdentifier("today.progress")
    }

    private func promptList(_ model: TodayViewModel) -> some View {
        VStack(spacing: 0) {
            ForEach(Prompt.allCases) { prompt in
                PromptRow(prompt: prompt, bullets: model.entry.bullets(for: prompt)) {
                    editor = EditorRequest(day: model.day, focus: prompt)
                }
                if prompt.next != nil { Hairline().padding(.leading, 62) }
            }
        }
        .card()
        .clipShape(RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
    }
}

/// One prompt on Today: tap to write.
struct PromptRow: View {
    let prompt: Prompt
    let bullets: [Bullet]
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: bullets.isEmpty ? .center : .top, spacing: TILSpace.s12) {
                PromptTile(prompt: prompt)
                VStack(alignment: .leading, spacing: bullets.isEmpty ? 1 : TILSpace.s6) {
                    Text(prompt.title)
                        .font(TILFont.headline)
                        .foregroundStyle(TILColor.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, bullets.isEmpty ? 0 : TILSpace.s6)
                    if bullets.isEmpty {
                        Text("Add a note").font(TILFont.subhead).foregroundStyle(TILColor.textSecondary)
                    } else {
                        VStack(alignment: .leading, spacing: TILSpace.s4) {
                            ForEach(bullets) { BulletText(prompt: prompt, text: $0.text) }
                        }
                    }
                }
                if bullets.isEmpty {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(TILColor.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, TILSpace.s16)
            .padding(.vertical, TILSpace.s12)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityLabel(prompt.title)
        .accessibilityValue(bullets.isEmpty ? "Empty" : bullets.map(\.text).joined(separator: ". "))
        .accessibilityHint(bullets.isEmpty ? "Add a note" : "Edit or add notes")
        .accessibilityIdentifier("today.prompt.\(prompt.rawValue)")
    }
}

struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(configuration.isPressed ? TILColor.borderHairline.opacity(0.5) : .clear)
    }
}

struct WeekCard: View {
    let items: [WeekDayItem]

    var body: some View {
        VStack(alignment: .leading, spacing: TILSpace.s10) {
            Text("This week")
                .font(TILFont.subheadEmphasized)
                .foregroundStyle(TILColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                ForEach(items) { item in
                    VStack(spacing: TILSpace.s6) {
                        DayRing(filled: item.filled, size: .small)
                        Text(item.symbol)
                            .font(item.isToday ? Font.system(.caption, weight: .bold) : TILFont.caption)
                            .foregroundStyle(item.isToday ? TILColor.textPrimary : TILColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(item.isToday ? "Today" : item.symbol)
                    .accessibilityValue(item.isFuture ? "Upcoming" : "\(item.filled.count) of 3")
                }
            }
        }
        .padding(EdgeInsets(top: 14, leading: 18, bottom: 12, trailing: 18))
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.week")
    }
}
