import SwiftUI

/// Months newest first under a pinned strip of this month's patterns. Tap a day to open it.
struct CalendarScreen: View {
    @Environment(Journal.self) private var journal
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var model: CalendarViewModel?
    @State private var path: [DayKey] = []
    @State private var scrollToTop = 0

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let model { content(model) } else { TILColor.bgCanvas }
            }
            .background(TILColor.bgCanvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: DayKey.self) { day in DayScreen(day: day) }
        }
        .task(id: journal.revision) {
            if model == nil { model = CalendarViewModel(journal: journal) }
            await model?.load()
        }
    }

    private func content(_ model: CalendarViewModel) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: TILSpace.s14) {
                header(model)
                PatternStrip(stats: model.patterns)
            }
            .padding(.horizontal, TILSpace.s20)
            .padding(.top, TILSpace.s6)
            .padding(.bottom, TILSpace.s4)
            ScrollViewReader { proxy in
                ScrollView {
                    // A plain stack: months are few, and a lazy one drops titles from the accessibility tree as text grows.
                    VStack(alignment: .leading, spacing: TILSpace.s24) {
                        ForEach(model.months) { month in
                            MonthView(month: month, symbols: model.weekdaySymbols) { path.append($0) }
                                .id(month.id)
                        }
                    }
                    .padding(.horizontal, TILSpace.s20)
                    .padding(.top, TILSpace.s12)
                    .padding(.bottom, TILSpace.s24)
                }
                .onChange(of: scrollToTop) { _, _ in
                    guard let first = model.months.first else { return }
                    withAnimation { proxy.scrollTo(first.id, anchor: .top) }
                }
            }
        }
    }

    private func header(_ model: CalendarViewModel) -> some View {
        let stacked = dynamicType.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: TILSpace.s8)) : AnyLayout(HStackLayout(alignment: .top))
        return layout {
            VStack(alignment: .leading, spacing: TILSpace.s2) {
                Text("Calendar")
                    .font(TILFont.largeTitle)
                    .foregroundStyle(TILColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("calendar.title")
                Text(model.streakLine)
                    .font(TILFont.footnote)
                    .foregroundStyle(TILColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("calendar.streaks")
            }
            if !stacked { Spacer(minLength: TILSpace.s8) }
            HStack(spacing: TILSpace.s8) {
                Button { scrollToTop += 1 } label: {
                    Text("Today")
                        .font(TILFont.subheadEmphasized)
                        .foregroundStyle(TILColor.textPrimary)
                        .padding(.horizontal, TILSpace.s14)
                        .frame(minHeight: 34)
                        .background { Capsule().fill(TILColor.bgSurface).shadow(color: .black.opacity(0.08), radius: 4, y: 2) }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Scrolls to this month")
                .accessibilityIdentifier("calendar.today")
                Button { router.settingsPresented = true } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(TILColor.textPrimary)
                        .frame(width: 34, height: 34)
                        .background { Circle().fill(TILColor.bgSurface).shadow(color: .black.opacity(0.08), radius: 4, y: 2) }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("calendar.settings")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// This month's three numbers. Pinned, so they stay meaningful wherever the months are scrolled.
private struct PatternStrip: View {
    let stats: [PatternStat]
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        let stacked = dynamicType.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            ForEach(Array(stats.enumerated()), id: \.element.id) { index, stat in
                if index > 0 {
                    Rectangle().fill(TILColor.borderHairline)
                        .frame(width: stacked ? nil : 1, height: stacked ? 1 : nil)
                        .padding(stacked ? .horizontal : .vertical, stacked ? TILSpace.s12 : TILSpace.s4)
                }
                PatternStatView(stat: stat)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, TILSpace.s10)
        // The shadow sits on the card shape only, in neutral black: on the whole view it would halo the text,
        // and in the text colour it would glow in dark mode.
        .background {
            RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous)
                .fill(TILColor.bgSurface)
                .shadow(color: .black.opacity(0.06), radius: 8, y: 4)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calendar.strip")
    }
}

private struct PatternStatView: View {
    let stat: PatternStat

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(stat.value).font(TILFont.headline).foregroundStyle(TILColor.textPrimary).lineLimit(1).minimumScaleFactor(0.8)
                if !stat.of.isEmpty { Text(stat.of).font(TILFont.footnote).foregroundStyle(TILColor.textSecondary) }
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(TILColor.ringTrack)
                    Capsule().fill(stat.section.accent).frame(width: geometry.size.width * min(1, max(0, stat.fraction)))
                }
            }
            .frame(height: 3)
            // As many lines as the language needs: a third of the width fits "Promises kept" on one line but
            // "Gehaltene Versprechen" on two, and one more at larger sizes. The strip grows with it.
            Text(stat.label).font(TILFont.caption).foregroundStyle(TILColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, TILSpace.s12)
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stat.label)
        .accessibilityValue(stat.of.isEmpty ? stat.value : String(app: "\(stat.value) of \(String(stat.of.dropFirst(2)))", comment: "Such as \"10 of 11\""))
        .accessibilityIdentifier("calendar.stat.\(stat.id)")
    }
}

private struct MonthView: View {
    let month: CalendarMonth
    let symbols: [String]
    @Environment(Journal.self) private var journal
    private var fullWeekdays: [String] { WeekLayout.symbols(journal.calendar, short: false) }
    let open: (DayKey) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        VStack(alignment: .leading, spacing: TILSpace.s8) {
            Text(month.title)
                .font(TILFont.question)
                .foregroundStyle(TILColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("calendar.month.\(month.month)")
            if dynamicType.isAccessibilitySize { list } else { grid }
        }
    }

    private var grid: some View {
        VStack(spacing: TILSpace.s6) {
            HStack(spacing: 0) {
                ForEach(Array(symbols.enumerated()), id: \.offset) { index, symbol in
                    // Read as the full weekday name, as Calendar does, rather than a lone letter.
                    Text(symbol).font(TILFont.caption).foregroundStyle(TILColor.textSecondary).frame(maxWidth: .infinity)
                        .accessibilityLabel(fullWeekdays.indices.contains(index) ? fullWeekdays[index] : symbol)
                }
            }
            ForEach(Array(month.weeks.enumerated()), id: \.offset) { _, week in
                HStack(spacing: 0) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, cell in
                        Group {
                            if let cell { DayCell(cell: cell) { open(cell.day) } } else { Color.clear.frame(height: 44) }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    /// At accessibility text sizes the seven-column grid has no room for the numbers,
    /// so the month becomes a list of full-width rows that can grow without limit.
    private var list: some View {
        VStack(spacing: 0) {
            let days = month.cells.filter { !$0.isFuture }.reversed()
            ForEach(Array(days.enumerated()), id: \.element.id) { index, cell in
                if index > 0 { Hairline().padding(.leading, TILSpace.s16) }
                DayListRow(cell: cell) { open(cell.day) }
            }
        }
        .card()
        .clipShape(RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
    }
}

private func dayValue(_ cell: CalendarCell) -> String {
    cell.isFuture ? String(app: "Upcoming") : cell.filled.count == 3 ? String(app: "Complete") : String(app: "\(cell.filled.count) of 3")
}

private struct DayCell: View {
    let cell: CalendarCell
    let action: () -> Void
    @Environment(Journal.self) private var journal

    var body: some View {
        Button(action: action) {
            ZStack {
                DayRing(filled: cell.filled, size: .cell)
                Text(cell.day.day, format: .number)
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
        .accessibilityLabel(cell.isToday ? String(app: "Today, \(DayFormat.long(cell.day, calendar: journal.calendar))") : DayFormat.long(cell.day, calendar: journal.calendar))
        .accessibilityValue(dayValue(cell))
        .accessibilityIdentifier("calendar.day.\(cell.day)")
    }
}

private struct DayListRow: View {
    let cell: CalendarCell
    let action: () -> Void
    @Environment(Journal.self) private var journal

    var body: some View {
        Button(action: action) {
            HStack(spacing: TILSpace.s12) {
                DayRing(filled: cell.filled, size: .small)
                VStack(alignment: .leading, spacing: 0) {
                    Text(cell.isToday ? String(app: "Today") : DayFormat.medium(cell.day, calendar: journal.calendar))
                        .font(TILFont.body)
                        .foregroundStyle(TILColor.textPrimary)
                    Text(dayValue(cell)).font(TILFont.subhead).foregroundStyle(TILColor.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, TILSpace.s16)
            .padding(.vertical, TILSpace.s10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(CellButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("calendar.day.\(cell.day)")
    }
}

/// Pressed feedback without the automatic disabled dimming of `.plain`, which pushed upcoming days below 4.5:1.
private struct CellButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}
