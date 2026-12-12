import SwiftUI

struct CalendarScreen: View {
    @Environment(Journal.self) private var journal
    @State private var model: CalendarViewModel?
    @State private var path: [DayKey] = []
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let model { content(model) } else { TILColor.bgCanvas }
            }
            .background(TILColor.bgCanvas.ignoresSafeArea())
            .navigationTitle("Calendar")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: DayKey.self) { day in DayDetailScreen(day: day) }
        }
        .task(id: journal.revision) {
            if model == nil { model = CalendarViewModel(journal: journal) }
            await model?.load()
        }
    }

    private func content(_ model: CalendarViewModel) -> some View {
        ScrollView {
            VStack(spacing: TILSpace.s14) {
                header(model)
                stats(model)
                MonthCard(model: model)
                SelectedDayCard(model: model) { path.append(model.selected) }
            }
            .padding(.horizontal, TILSpace.s20)
            .padding(.top, TILSpace.s6)
            .padding(.bottom, TILSpace.s24)
        }
    }

    private func header(_ model: CalendarViewModel) -> some View {
        // At accessibility sizes the month name gets the full width so it never breaks mid-word.
        let stacked = dynamicType.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: TILSpace.s8)) : AnyLayout(HStackLayout(alignment: .bottom))
        return layout {
            VStack(alignment: .leading, spacing: 0) {
                Text(model.monthTitle)
                    .font(TILFont.largeTitle)
                    .foregroundStyle(TILColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("calendar.month")
                Text(model.yearTitle).font(TILFont.subhead).foregroundStyle(TILColor.textSecondary)
            }
            if !stacked { Spacer() }
            HStack(spacing: 0) {
                MonthButton(symbol: "chevron.left", label: "Previous month", identifier: "calendar.previous", enabled: true) {
                    Task { await model.showPreviousMonth() }
                }
                MonthButton(symbol: "chevron.right", label: "Next month", identifier: "calendar.next", enabled: model.canShowNextMonth) {
                    Task { await model.showNextMonth() }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stats(_ model: CalendarViewModel) -> some View {
        // Three columns at regular sizes; one stat per row at accessibility sizes so labels never break mid-word.
        let stacked = dynamicType.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        let divider = Rectangle().fill(TILColor.borderHairline)
            .frame(width: stacked ? nil : 1, height: stacked ? 1 : nil)
            .padding(stacked ? .horizontal : .vertical, stacked ? TILSpace.s14 : TILSpace.s10)
        return layout {
            StatView(value: model.currentStreak, label: "Current streak")
            divider
            StatView(value: model.longestStreak, label: "Longest streak")
            divider
            StatView(value: model.completeThisMonth, label: "Complete days")
        }
        .fixedSize(horizontal: false, vertical: true)
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calendar.stats")
    }
}

private struct MonthButton: View {
    let symbol: String
    let label: String
    let identifier: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle().fill(TILColor.bgSurface).frame(width: 34, height: 34)
                .overlay(Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(TILColor.textPrimary))
                .opacity(enabled ? 1 : 0.4)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

private struct MonthCard: View {
    let model: CalendarViewModel
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        if dynamicType.isAccessibilitySize { MonthList(model: model) } else { grid }
    }

    private var grid: some View {
        VStack(spacing: TILSpace.s8) {
            HStack(spacing: 0) {
                ForEach(Array(model.weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol).font(TILFont.caption).foregroundStyle(TILColor.textSecondary).frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            VStack(spacing: TILSpace.s6) {
                ForEach(Array(model.weeks.enumerated()), id: \.offset) { _, week in
                    HStack(spacing: 0) {
                        ForEach(Array(week.enumerated()), id: \.offset) { _, cell in
                            Group {
                                if let cell {
                                    DayCell(cell: cell, selected: cell.day == model.selected) { Task { await model.select(cell.day) } }
                                } else {
                                    Color.clear.frame(height: 44)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
        .padding(EdgeInsets(top: 14, leading: 8, bottom: 12, trailing: 8))
        .card()
    }
}

/// At accessibility text sizes the seven-column grid has no room for the numbers,
/// so the month becomes a list of full-width rows that can grow without limit.
private struct MonthList: View {
    let model: CalendarViewModel
    @Environment(Journal.self) private var journal

    var body: some View {
        VStack(spacing: 0) {
            ForEach(model.weeks.flatMap { $0 }.compactMap { $0 }.filter { !$0.isFuture }.reversed()) { cell in
                Button { Task { await model.select(cell.day) } } label: {
                    HStack(spacing: TILSpace.s12) {
                        DayRing(filled: cell.filled, size: .small)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(cell.isToday ? "Today" : DayFormat.medium(cell.day, calendar: journal.calendar))
                                .font(cell.day == model.selected ? TILFont.headline : TILFont.body)
                                .foregroundStyle(TILColor.textPrimary)
                            Text(cell.filled.count == 3 ? "Complete" : "\(cell.filled.count) of 3")
                                .font(TILFont.subhead)
                                .foregroundStyle(TILColor.textSecondary)
                        }
                        Spacer(minLength: 0)
                        if cell.day == model.selected {
                            Image(systemName: "checkmark").font(TILFont.headline).foregroundStyle(TILColor.textPrimary).accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal, TILSpace.s16)
                    .padding(.vertical, TILSpace.s10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowButtonStyle())
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(cell.day == model.selected ? .isSelected : [])
                .accessibilityIdentifier("calendar.day.\(cell.day)")
                if cell.day != model.weeks.flatMap({ $0 }).compactMap({ $0 }).first?.day { Hairline().padding(.leading, TILSpace.s16) }
            }
        }
        .card()
        .clipShape(RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
    }
}

private struct DayCell: View {
    let cell: CalendarCell
    let selected: Bool
    let action: () -> Void
    @Environment(Journal.self) private var journal

    var body: some View {
        Button(action: action) {
            ZStack {
                if selected && !cell.isToday {
                    Circle().stroke(TILColor.textPrimary, lineWidth: 1.5).frame(width: 44, height: 44)
                }
                DayRing(filled: cell.filled, size: .cell)
                Text("\(cell.day.day)")
                    .font(cell.isToday ? Font.system(.footnote, weight: .bold) : TILFont.footnote)
                    .foregroundStyle(cell.isFuture ? TILColor.textSecondary : TILColor.textPrimary)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: 24, minHeight: 24)
                    .background { if cell.isToday { Circle().fill(TILColor.streakBg) } }
                    .accessibilityHidden(true)
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(CellButtonStyle())
        .disabled(cell.isFuture)
        .accessibilityShowsLargeContentViewer { Text(DayFormat.long(cell.day, calendar: journal.calendar)) }
        .accessibilityLabel(DayFormat.long(cell.day, calendar: journal.calendar))
        .accessibilityValue(cell.isFuture ? "Upcoming" : cell.filled.count == 3 ? "Complete" : "\(cell.filled.count) of 3")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("calendar.day.\(cell.day)")
    }
}

/// Pressed feedback without the automatic disabled dimming of `.plain`, which pushed upcoming days below 4.5:1.
private struct CellButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

private struct SelectedDayCard: View {
    let model: CalendarViewModel
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: TILSpace.s8) {
                HStack {
                    Text(model.selectedTitle).font(TILFont.subheadEmphasized).foregroundStyle(TILColor.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(TILColor.textSecondary)
                }
                if model.selectedEntry.isEmpty {
                    Text("Nothing written").font(TILFont.callout).foregroundStyle(TILColor.textSecondary)
                } else {
                    VStack(alignment: .leading, spacing: TILSpace.s6) {
                        ForEach(Prompt.allCases) { prompt in
                            let bullets = model.selectedEntry.bullets(for: prompt)
                            if let first = bullets.first {
                                HStack(alignment: .top) {
                                    BulletText(prompt: prompt, text: first.text)
                                    if bullets.count > 1 {
                                        Text("+\(bullets.count - 1)").font(TILFont.footnote).foregroundStyle(TILColor.textSecondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens this day")
        .accessibilityIdentifier("calendar.selected")
    }
}
