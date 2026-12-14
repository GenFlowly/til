import SwiftUI
import UIKit

/// The Today tab.
struct TodayScreen: View {
    @Environment(CloudSync.self) private var cloud

    var body: some View {
        NavigationStack {
            if cloud.isWaitingForDownload { RestoreScreen() } else { DayScreen(day: nil) }
        }
    }
}

/// One day's answers. Tap a row to edit it in place; swipe left to delete (a full swipe deletes straight away); long
/// press for Copy and Delete. Every delete can be undone for a few seconds.
///
/// The Today tab shows only the next action: yesterday's check, one Write row, and the written answers in one card
/// under their section names. A day opened from the calendar shows every section in its own card, with field labels.
struct DayScreen: View {
    /// nil: today, following the clock (the Today tab).
    let day: DayKey?
    @Environment(Journal.self) private var journal
    @Environment(AppSettings.self) private var settings
    @Environment(\.openEntryFlow) private var openEntryFlow
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var model: DayViewModel?
    @State private var editing: DayViewModel.RowKind?
    @State private var draft = ""
    @State private var draftTrigger = ""
    @State private var draftAction = ""
    @State private var openRow: String?
    @FocusState private var editFocus: EditFocus?

    private enum EditFocus: Hashable { case text, trigger, action }

    var body: some View {
        Group {
            if let model { page(model) } else { TILColor.bgCanvas }
        }
        .background(TILColor.bgCanvas.ignoresSafeArea())
        .toolbar(day == nil ? .hidden : .automatic, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: journal.revision) {
            if model == nil { model = DayViewModel(journal: journal, day: day) }
            await model?.load()
        }
    }

    private func page(_ model: DayViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(model)
                    .padding(.horizontal, TILSpace.s4)
                    .padding(.top, TILSpace.s6)

                if model.followsToday {
                    todayContent(model)
                } else {
                    dayContent(model)
                }
            }
            .padding(.horizontal, TILSpace.s20)
            .padding(.bottom, TILSpace.s24)
            .animation(.easeInOut(duration: 0.25), value: model.entry)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { toast(model) }
        .onChange(of: editFocus) { _, focus in
            if focus == nil, editing != nil { commit(model) }
        }
        .animation(.easeInOut(duration: 0.2), value: model.undo)
    }

    // MARK: Header

    @ViewBuilder
    private func header(_ model: DayViewModel) -> some View {
        if model.followsToday {
            let stacked = dynamicType >= .xxLarge
            let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: TILSpace.s8)) : AnyLayout(HStackLayout(alignment: .bottom))
            layout {
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.title)
                        .font(TILFont.largeTitle)
                        .foregroundStyle(TILColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("today.title")
                    Text(model.dateLine)
                        .font(TILFont.subhead)
                        .foregroundStyle(TILColor.textSecondary)
                        .accessibilityIdentifier("today.date")
                }
                if !stacked { Spacer(minLength: TILSpace.s12) }
                WeekStrip(days: model.week, summary: model.weekSummary, alignment: stacked ? .leading : .trailing)
                    .padding(.bottom, stacked ? 0 : 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack {
                Text(model.title)
                    .font(TILFont.title)
                    .foregroundStyle(TILColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("day.title")
                Spacer(minLength: TILSpace.s8)
                DayRing(filled: model.entry.filledSections, size: .medium)
                    .accessibilityElement()
                    .accessibilityLabel("Progress")
                    .accessibilityValue("\(model.entry.filledSections.count) of 3")
                    .accessibilityIdentifier("day.ring")
            }
        }
    }

    // MARK: Today

    @ViewBuilder
    private func todayContent(_ model: DayViewModel) -> some View {
        if model.asksPromiseCheck, let promise = model.yesterdaysPromise {
            PromiseCheckCard(promise: promise) { check in Task { await model.answerPromise(check) } }
                .padding(.top, TILSpace.s16)
        } else if let check = model.answeredPromiseCheck {
            promiseCheckLine(check)
        }
        if let prompt = model.writePrompt(timeboxMinutes: settings.timeboxMinutes) {
            WriteRow(title: prompt.title, detail: prompt.detail) { openEntryFlow(prompt.start) }
                .padding(.top, TILSpace.s14)
        }
        let sections = model.writtenSections
        if !sections.isEmpty {
            answersCard(sections, model: model)
                .padding(.top, TILSpace.s14)
        }
        if let note = model.todayFootnote {
            Text(note)
                .font(TILFont.footnote)
                .foregroundStyle(TILColor.textSecondary)
                .padding(.horizontal, TILSpace.s4)
                .padding(.top, TILSpace.s12)
                .accessibilityIdentifier("today.footnote")
        }
    }

    /// Today's answers in one card: each written section's header, then its answers without field labels.
    private func answersCard(_ sections: [EntrySection], model: DayViewModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(sections.enumerated()), id: \.element) { index, section in
                if index > 0 { Hairline().padding(.leading, TILSpace.s16) }
                VStack(alignment: .leading, spacing: 0) {
                    SectionHeaderView(section: section, title: section.shortTitle)
                        .padding(.horizontal, TILSpace.s16)
                        .padding(.top, TILSpace.s14)
                        .padding(.bottom, TILSpace.s2)
                        .accessibilityIdentifier("day.section.\(section.rawValue)")
                    ForEach(model.rows(in: section)) { row in
                        rowView(row, model: model, compact: true)
                    }
                }
                .padding(.bottom, TILSpace.s6)
            }
        }
        // A rounded background rather than a clip: resting rows are transparent and each swipe clips itself, and
        // clipped section headers read to the accessibility audit as text that may be cut off at larger sizes.
        .background(TILColor.bgSurface, in: RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
    }

    private func promiseCheckLine(_ check: PromiseCheck) -> some View {
        AnsweredRow(color: TILColor.accentNext,
                    text: Text("Yesterday\u{2019}s promise: \(Text(check.summary).fontWeight(.semibold).foregroundStyle(TILColor.textPrimary))"),
                    identifier: "day.promiseCheck")
            .padding(.horizontal, TILSpace.s4)
            .padding(.top, TILSpace.s14)
    }

    // MARK: A day from the calendar

    @ViewBuilder
    private func dayContent(_ model: DayViewModel) -> some View {
        if model.asksPromiseCheck, let promise = model.yesterdaysPromise {
            PromiseCheckPanel(promise: promise, identifierPrefix: "day") { check in Task { await model.answerPromise(check) } }
                .padding(.top, TILSpace.s16)
        } else if let check = model.answeredPromiseCheck {
            promiseCheckLine(check)
        }

        if model.isMissedDay {
            VStack(alignment: .leading, spacing: TILSpace.s4) {
                Text("Nothing written").font(TILFont.headline).foregroundStyle(TILColor.textPrimary)
                Text("Missed days happen. Tomorrow is a fresh one.").font(TILFont.subhead).foregroundStyle(TILColor.textSecondary)
            }
            .padding(TILSpace.s16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .padding(.top, TILSpace.s20)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("day.missed")
        } else {
            ForEach(EntrySection.allCases) { section in
                SectionHeaderView(section: section)
                    .padding(.horizontal, TILSpace.s4)
                    .padding(.top, TILSpace.s20)
                    .padding(.bottom, TILSpace.s8)
                    .accessibilityIdentifier("day.section.\(section.rawValue)")
                sectionCard(section, model: model)
            }
        }
    }

    private func sectionCard(_ section: EntrySection, model: DayViewModel) -> some View {
        let rows = model.rows(in: section)
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { Hairline().padding(.leading, TILSpace.s16) }
                rowView(row, model: model)
            }
            if model.showsAddRow(section) {
                if !rows.isEmpty { Hairline().padding(.leading, TILSpace.s16) }
                Button { openEntryFlow(section) } label: {
                    HStack(spacing: TILSpace.s10) {
                        Image(systemName: "plus.circle").font(.system(size: 20)).foregroundStyle(section.accent).accessibilityHidden(true)
                        Text(model.addLabel(section)).font(TILFont.subheadEmphasized).foregroundStyle(TILColor.textPrimary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, TILSpace.s16)
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("day.add.\(section.rawValue)")
            } else if rows.isEmpty {
                Text("Nothing noted")
                    .font(TILFont.subhead)
                    .foregroundStyle(TILColor.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, TILSpace.s16)
                    .accessibilityIdentifier("day.empty.\(section.rawValue)")
            }
        }
        .background(TILColor.bgSurface)
        .clipShape(RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
    }

    /// `compact`: Today's card, where the section header names the answer, so the field label is left out on screen.
    /// VoiceOver still reads it, and the editor still shows it.
    @ViewBuilder
    private func rowView(_ row: DayViewModel.Row, model: DayViewModel, compact: Bool = false) -> some View {
        if editing == row.kind {
            editor(row, model: model)
                .padding(.horizontal, TILSpace.s16)
                .padding(.vertical, TILSpace.s10)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            SwipeToDeleteRow(
                id: row.id, openRow: $openRow, accessibilityLabel: row.label, accessibilityValue: row.value,
                copyText: row.value,
                onTap: { beginEdit(row, model: model) },
                onDelete: { Task { await model.delete(row.kind) } }
            ) {
                if compact {
                    compactAnswer(row, model: model)
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        FieldLabel(text: row.label)
                        if let cause = row.cause {
                            CauseChip(cause: cause, selected: true)
                        } else {
                            Text(row.value)
                                .font(TILFont.body)
                                .foregroundStyle(TILColor.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .transition(.opacity.combined(with: .move(edge: .leading)))
        }
    }

    /// The promise reads in bold, "Done when" as a secondary sentence, the cause as an outlined chip.
    @ViewBuilder
    private func compactAnswer(_ row: DayViewModel.Row, model: DayViewModel) -> some View {
        if let cause = row.cause {
            CauseChip(cause: cause, selected: true, outlined: true)
        } else {
            let doneWhen = row.kind == .field(.doneWhen)
            Text(model.todayText(for: row))
                .font(row.kind == .promise ? TILFont.headline : doneWhen ? TILFont.subhead : TILFont.body)
                .foregroundStyle(doneWhen ? TILColor.textSecondary : TILColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func editor(_ row: DayViewModel.Row, model: DayViewModel) -> some View {
        VStack(alignment: .leading, spacing: TILSpace.s6) {
            FieldLabel(text: row.label, emphasized: true)
            switch row.kind {
            case .field(.cause):
                FlowLayout(spacing: TILSpace.s6, lineSpacing: 0) {
                    ForEach(Cause.allCases) { cause in
                        CauseChip(cause: cause, selected: model.entry.cause == cause) {
                            editing = nil
                            Task { await model.setCause(cause) }
                        }
                    }
                }
            case .promise:
                inlineField("If", text: returnCommits($draftTrigger, next: .action, model: model), focus: .trigger, id: "day.edit.trigger")
                inlineField("then I will", text: returnCommits($draftAction, next: nil, model: model), focus: .action, id: "day.edit.action")
            case .field:
                inlineField(nil, text: returnCommits($draft, next: nil, model: model), focus: .text, id: "day.edit.\(row.id)")
            }
        }
    }

    private func inlineField(_ prompt: LocalizedStringKey?, text: Binding<String>, focus: EditFocus, id: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: TILSpace.s6) {
            if let prompt { Text(prompt).font(TILFont.body).foregroundStyle(TILColor.textSecondary) }
            TextField("", text: text, axis: .vertical)
                .font(TILFont.body)
                .foregroundStyle(TILColor.textPrimary)
                .lineLimit(1...6)
                .submitLabel(.done)
                .focused($editFocus, equals: focus)
                .accessibilityLabel(prompt ?? "Answer")
                .accessibilityIdentifier(id)
        }
    }

    /// Return saves (or moves from "If" to "then I will"); the field never holds a line break.
    private func returnCommits(_ binding: Binding<String>, next: EditFocus?, model: DayViewModel) -> Binding<String> {
        Binding(
            get: { binding.wrappedValue },
            set: { text in
                guard text.contains("\n") else { binding.wrappedValue = text; return }
                binding.wrappedValue = text.replacingOccurrences(of: "\n", with: "")
                if let next { editFocus = next } else { commit(model) }
            })
    }

    private func beginEdit(_ row: DayViewModel.Row, model: DayViewModel) {
        if editing != nil { commit(model) }
        openRow = nil
        switch row.kind {
        case .promise:
            draftTrigger = DayEntry.trimmed(model.entry.value(.trigger))
            draftAction = DayEntry.trimmed(model.entry.value(.action))
        case .field:
            draft = model.editText(for: row.kind)
        }
        editing = row.kind
        if case .field(.cause) = row.kind { return }
        Task {
            try? await Task.sleep(for: .milliseconds(80))
            editFocus = row.kind == .promise ? .trigger : .text
        }
    }

    private func commit(_ model: DayViewModel) {
        guard let kind = editing else { return }
        editing = nil
        editFocus = nil
        let draft = draft, trigger = draftTrigger, action = draftAction
        Task {
            switch kind {
            case .promise: await model.updatePromise(trigger: trigger, action: action)
            case .field(let field): await model.update(field, text: draft)
            }
        }
    }

    // MARK: Undo

    @ViewBuilder
    private func toast(_ model: DayViewModel) -> some View {
        if let undo = model.undo {
            ToastView(message: undo.message, actionTitle: String(localized: "Undo")) { Task { await model.undoLastDelete() } }
                .padding(.horizontal, TILSpace.s24)
                .padding(.bottom, TILSpace.s8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: undo.id) {
                    try? await Task.sleep(for: .seconds(5))
                    model.dismissUndo(undo.id)
                }
        }
    }
}
