import SwiftUI

/// The daily entry: three short steps, one question each, then "Noted.". Shown as a sheet; swiping it away saves.
struct EntryFlowScreen: View {
    let request: EntryFlowRequest
    let onClose: () -> Void
    @Environment(Journal.self) private var journal
    @State private var model: EntryFlowViewModel?
    @FocusState private var focused: EntryField?

    var body: some View {
        // A real container (not a Group, which would hand these modifiers to every child): the VoiceOver escape
        // gesture closes the sheet from anywhere inside it.
        ZStack {
            TILColor.bgCanvas.ignoresSafeArea()
            if let model, model.loaded { content(model) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { onClose() }
        .presentationDragIndicator(.visible)
        .task {
            guard model == nil else { return }
            let model = EntryFlowViewModel(journal: journal, day: request.day, start: request.start)
            self.model = model
            await model.load()
            // A sheet still animating in drops focus requests, so the cursor arrives once it has settled.
            try? await Task.sleep(for: .milliseconds(450))
            focused = model.focus
        }
        .onChange(of: model?.focus) { _, field in focused = field }
        .onChange(of: focused) { _, field in if let field { model?.focus = field } }
        .onDisappear {
            guard let model else { return }
            Task { await model.save() }
        }
    }

    @ViewBuilder
    private func content(_ model: EntryFlowViewModel) -> some View {
        switch model.stage {
        case .step(let section):
            StepView(model: model, section: section, focused: $focused)
                .id(section)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    StepBar(label: model.stepLabel, actionTitle: model.actionTitle) { Task { await model.advance() } }
                }
        case .saved:
            SavedView(model: model, onClose: onClose)
        }
    }
}

private struct StepView: View {
    let model: EntryFlowViewModel
    let section: EntrySection
    var focused: FocusState<EntryField?>.Binding
    @Environment(Journal.self) private var journal
    @Environment(AppSettings.self) private var settings

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                if model.asksPromiseCheck, let promise = model.yesterdaysPromise {
                    PromiseCheckPanel(promise: promise, identifierPrefix: "flow") { model.answerPromise($0) }
                        .padding(.top, TILSpace.s12)
                }
                if !model.answeredLines.isEmpty {
                    VStack(alignment: .leading, spacing: TILSpace.s8) {
                        ForEach(Array(model.answeredLines.enumerated()), id: \.offset) { index, line in
                            AnsweredRow(color: line.section?.accent ?? TILColor.accentNext, text: Text(line.text), identifier: "flow.answered.\(index)")
                        }
                    }
                    .padding(.top, TILSpace.s12)
                }
                if model.asksPromiseCheck || !model.answeredLines.isEmpty {
                    Hairline().padding(.top, TILSpace.s14).padding(.bottom, TILSpace.s2)
                } else {
                    Spacer().frame(height: TILSpace.s4)
                }
                // 44 pt tall (the countdown is a full-size target), so the question follows without extra padding.
                stepHeader
                Text(section.question)
                    .font(TILFont.question)
                    .foregroundStyle(TILColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("flow.question")
                fields
            }
            .padding(.horizontal, TILSpace.s24)
            .padding(.top, TILSpace.s12)
            .padding(.bottom, TILSpace.s24)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var header: some View {
        HStack {
            FieldLabel(text: DayFormat.medium(model.day, calendar: journal.calendar))
            Spacer()
            Text("Day \(model.dayNumber)")
                .font(TILFont.footnoteEmphasized)
                .foregroundStyle(TILColor.streakText)
                .padding(.horizontal, TILSpace.s10)
                .padding(.vertical, TILSpace.s4)
                .background(TILColor.streakBg, in: Capsule())
                .accessibilityIdentifier("flow.day")
        }
    }

    private var stepHeader: some View {
        HStack(spacing: TILSpace.s10) {
            FieldLabel(text: model.eyebrow)
            ProgressDots(current: section)
            Spacer()
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                if let timer = model.timer(at: journal.clock.now(), minutes: settings.timeboxMinutes) {
                    TimerRing(progress: timer.progress, text: timer.text)
                }
            }
        }
    }

    @ViewBuilder
    private var fields: some View {
        switch section {
        case .accomplished:
            VStack(alignment: .leading, spacing: TILSpace.s14) {
                FlowField(field: .outcome, model: model, focused: focused)
                FlowField(field: .helped, model: model, focused: focused)
            }
            .padding(.top, TILSpace.s18)
        case .fellShort:
            VStack(alignment: .leading, spacing: TILSpace.s12) {
                Text("Describe the process, not yourself.")
                    .font(TILFont.footnote)
                    .foregroundStyle(TILColor.textSecondary)
                    .padding(.top, TILSpace.s4)
                // The causes sit above the fields so the keyboard never hides them: one tap is a valid answer.
                VStack(alignment: .leading, spacing: TILSpace.s2) {
                    FieldLabel(text: EntryField.cause.label)
                    FlowLayout(spacing: TILSpace.s6, lineSpacing: 0) {
                        ForEach(Cause.allCases) { cause in
                            CauseChip(cause: cause, selected: model.draft.cause == cause) { model.toggleCause(cause) }
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Cause")
                }
                FlowField(field: .intended, model: model, focused: focused)
                FlowField(field: .prevented, model: model, focused: focused)
            }
            .padding(.top, TILSpace.s6)
        case .tomorrow:
            VStack(alignment: .leading, spacing: TILSpace.s12) {
                FlowLayout(spacing: TILSpace.s6, lineSpacing: TILSpace.s8) {
                    Text("If").font(TILFont.body).foregroundStyle(TILColor.textPrimary)
                    BlankField(field: .trigger, model: model, focused: focused)
                    Text("then I will").font(TILFont.body).foregroundStyle(TILColor.textPrimary)
                    BlankField(field: .action, model: model, focused: focused)
                }
                FlowLayout(spacing: TILSpace.s6, lineSpacing: TILSpace.s8) {
                    Text("Done when").font(TILFont.body).foregroundStyle(TILColor.textPrimary)
                    BlankField(field: .doneWhen, model: model, focused: focused)
                }
                Text("One promise. Specific beats ambitious.")
                    .font(TILFont.footnote)
                    .foregroundStyle(TILColor.textSecondary)
                    // Longer in most languages than in English, so it wraps rather than run off the edge.
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, TILSpace.s14)
        }
    }
}

/// Typing a Return moves on instead of adding a line, so the text fields can wrap but never hold line breaks.
@MainActor
private func returnAwareBinding(_ field: EntryField, model: EntryFlowViewModel) -> Binding<String> {
    Binding(
        get: { model.value(field) },
        set: { text in
            if text.contains("\n") {
                model.set(field, text.replacingOccurrences(of: "\n", with: ""))
                Task { await model.submit(from: field) }
            } else {
                model.set(field, text)
            }
        })
}

/// A labelled answer: small caps label, the text, and an underline in the section accent while it has the cursor.
private struct FlowField: View {
    let field: EntryField
    let model: EntryFlowViewModel
    var focused: FocusState<EntryField?>.Binding

    var body: some View {
        let active = focused.wrappedValue == field
        VStack(alignment: .leading, spacing: TILSpace.s4) {
            FieldLabel(text: field.label, emphasized: active)
            TextField("", text: returnAwareBinding(field, model: model),
                      prompt: Text(field.placeholder).foregroundStyle(TILColor.textSecondary), axis: .vertical)
                .font(TILFont.body)
                .foregroundStyle(TILColor.textPrimary)
                .tint(field.section.accent)
                .lineLimit(1...6)
                .submitLabel(.next)
                .focused(focused, equals: field)
                .padding(.vertical, TILSpace.s6)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(active ? field.section.accent : TILColor.borderHairline).frame(height: active ? 1.5 : 1)
                }
                .accessibilityLabel(field.label)
                .accessibilityIdentifier("flow.\(field.rawValue)")
        }
    }
}

/// A fill-in-the-blank inside a sentence ("If [standup ends] then I will [...]"). Grows with its text and wraps
/// within the line; tinted once filled, underlined in the Tomorrow accent while empty or being edited.
private struct BlankField: View {
    let field: EntryField
    let model: EntryFlowViewModel
    var focused: FocusState<EntryField?>.Binding

    var body: some View {
        let text = model.value(field)
        let active = focused.wrappedValue == field
        let filled = !DayEntry.trimmed(text).isEmpty
        // The hidden text sizes the blank; the field sits over it so both wrap at the same width.
        Text(text.isEmpty ? field.placeholder : text + " ")
            .font(TILFont.headline)
            .hidden()
            .overlay(alignment: .topLeading) {
                TextField("", text: returnAwareBinding(field, model: model),
                          prompt: Text(field.placeholder).font(TILFont.headline).foregroundStyle(TILColor.textSecondary), axis: .vertical)
                    .font(TILFont.headline)
                    .foregroundStyle(TILColor.textPrimary)
                    .tint(TILColor.accentNext)
                    .submitLabel(field == .doneWhen ? .done : .next)
                    .focused(focused, equals: field)
                    .accessibilityLabel(field.label)
                    .accessibilityIdentifier("flow.\(field.rawValue)")
            }
            .padding(.horizontal, TILSpace.s8)
            .padding(.vertical, 3)
            .background(filled && !active ? TILColor.tintNext : TILColor.bgSurface,
                        in: RoundedRectangle(cornerRadius: TILRadius.xs, style: .continuous))
            .overlay(alignment: .bottom) {
                if active || !filled { Rectangle().fill(TILColor.accentNext).frame(height: 2) }
            }
            .clipShape(RoundedRectangle(cornerRadius: TILRadius.xs, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture { focused.wrappedValue = field }
    }
}

/// Yesterday's promise and a calm Yes / Partly / No.
struct PromiseCheckPanel: View {
    let promise: TomorrowPromise
    /// "flow" in the entry flow, "day" on Today, so the two never share accessibility identifiers.
    let identifierPrefix: String
    let answer: (PromiseCheck) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        // One set of views that changes layout with the text size (a ViewThatFits would swap them for copies,
        // which reads to assistive tech as text that doesn't scale).
        let stacked = dynamicType >= .xxLarge
        let row = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: TILSpace.s8)) : AnyLayout(HStackLayout(spacing: TILSpace.s8))
        // Side by side the buttons keep their natural width, so "Partly" never breaks mid-word to make room for the
        // spacer; at larger sizes whole buttons wrap onto the next line instead.
        let buttons = stacked ? AnyLayout(FlowLayout(spacing: TILSpace.s8, lineSpacing: TILSpace.s8)) : AnyLayout(HStackLayout(spacing: TILSpace.s8))
        VStack(alignment: .leading, spacing: TILSpace.s10) {
            PromiseCard(eyebrow: String(app: "Yesterday you said"), promise: promise, identifier: "\(identifierPrefix).promise")
            row {
                Text("Did it happen?").font(TILFont.subhead).foregroundStyle(TILColor.textSecondary)
                if !stacked { Spacer(minLength: TILSpace.s8) }
                buttons {
                    ForEach(PromiseCheck.allCases) { check in
                        ChoiceButton(title: check.buttonTitle, identifier: "\(identifierPrefix).promise.\(check.rawValue)") { answer(check) }
                    }
                }
                .fixedSize(horizontal: !stacked, vertical: false)
            }
        }
    }
}

/// "Noted." A calm acknowledgement, tomorrow's promise, and one way out.
private struct SavedView: View {
    let model: EntryFlowViewModel
    let onClose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: TILSpace.s24)
                    CompletionMark(animated: !reduceMotion)
                    Text("Noted.")
                        .font(TILFont.largeTitle)
                        .foregroundStyle(TILColor.textPrimary)
                        .padding(.top, TILSpace.s24)
                        .accessibilityLabel("Noted. Your entry is saved.")
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("saved.title")
                    Text(model.savedDetail)
                        .font(TILFont.subhead)
                        .foregroundStyle(TILColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, TILSpace.s6)
                        .accessibilityIdentifier("saved.detail")
                    Spacer(minLength: TILSpace.s24)
                    if let promise = model.saved.promise {
                        PromiseCard(eyebrow: String(app: "Tomorrow"), promise: promise, identifier: "saved.promise")
                        Text("We\u{2019}ll ask how it went tomorrow.")
                            .font(TILFont.footnote)
                            .foregroundStyle(TILColor.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.top, TILSpace.s10)
                    }
                    WideButton(title: String(app: "Close"), identifier: "saved.close", action: onClose)
                        .padding(.top, TILSpace.s20)
                }
                .padding(.horizontal, TILSpace.s24)
                .padding(.bottom, TILSpace.s16)
                .frame(minHeight: geometry.size.height)
            }
        }
        .onAppear { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }
}
