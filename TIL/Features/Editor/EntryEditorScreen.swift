import SwiftUI

struct EditorRequest: Identifiable, Equatable {
    let id = UUID()
    let day: DayKey
    let focus: Prompt?
}

/// The sheet for writing or editing one day.
struct EntryEditorScreen: View {
    let request: EditorRequest
    /// Called with the receipt after a save, or nil when the person cancels.
    let onFinish: (SaveReceipt?) -> Void

    @Environment(Journal.self) private var journal
    @State private var model: EntryEditorViewModel?
    @State private var confirmDiscard = false
    @State private var saving = false
    @State private var saveError: String?
    @State private var openedOn: DayKey?

    var body: some View {
        NavigationStack {
            Group {
                if let model {
                    EditorContent(model: model, title: DayFormat.medium(request.day, calendar: journal.calendar))
                } else {
                    TILColor.bgCanvas
                }
            }
            .background(TILColor.bgCanvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(TILColor.bgCanvas, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if model?.isDirty == true { confirmDiscard = true } else { onFinish(nil) }
                    }
                    .accessibilityIdentifier("editor.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .fontWeight(.semibold)
                        .disabled(model == nil || saving)
                        .accessibilityIdentifier("editor.save")
                }
            }
            .confirmationDialog("Discard changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { onFinish(nil) }
                Button("Keep editing", role: .cancel) {}
            }
            .alert("Couldn't save", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(saveError ?? "")
            }
        }
        .tint(TILColor.textPrimary)
        .interactiveDismissDisabled(model?.isDirty ?? false)
        .task {
            guard model == nil else { return }
            openedOn = journal.today
            let entry = (try? await journal.entry(for: request.day)) ?? DayEntry(day: request.day)
            model = EntryEditorViewModel(entry: entry, focusing: request.focus)
        }
    }

    private func save() async {
        guard let model, !saving else { return }
        saving = true
        defer { saving = false }
        model.endEditing()
        do {
            onFinish(try await journal.save(model.makeEntry(), editingSince: openedOn))
        } catch {
            saveError = error.localizedDescription
        }
    }
}

private struct EditorContent: View {
    let model: EntryEditorViewModel
    let title: String

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(TILFont.title)
                        .foregroundStyle(TILColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("editor.title")
                        .padding(.top, TILSpace.s6)
                    ForEach(Prompt.allCases) { prompt in
                        EditorSection(model: model, prompt: prompt)
                        if prompt.next != nil { Hairline() }
                    }
                }
                .padding(.horizontal, TILSpace.s20)
                .padding(.bottom, TILSpace.s24)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.focus) { _, focus in
                guard let focus else { return }
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(focus.line, anchor: .center) }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.focus != nil { PromptSwitcherBar(model: model) }
        }
    }
}

private struct EditorSection: View {
    let model: EntryEditorViewModel
    let prompt: Prompt
    @Environment(\.dynamicTypeSize) private var dynamicType
    @ScaledMetric(relativeTo: .body) private var dot: CGFloat = 6

    var body: some View {
        VStack(alignment: .leading, spacing: TILSpace.s8) {
            HStack(spacing: TILSpace.s8) {
                SectionMarker(prompt: prompt, done: model.isFilled(prompt))
                Text(prompt.title)
                    .font(TILFont.footnoteEmphasized)
                    .foregroundStyle(TILColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(model.isFilled(prompt) ? "Has notes" : "Empty")

            VStack(alignment: .leading, spacing: TILSpace.s4) {
                ForEach(Array(model.lines(for: prompt).enumerated()), id: \.element.id) { index, line in
                    HStack(alignment: .top, spacing: TILSpace.s12) {
                        Circle()
                            .fill(prompt.accent)
                            .frame(width: dot, height: dot)
                            .padding(.top, (textLineHeight(for: .body, dynamicType) - dot) / 2)
                            .opacity(model.showsDot(line, in: prompt) ? 1 : 0)
                            .accessibilityHidden(true)
                        BulletTextView(
                            text: line.text,
                            placeholder: index == 0 && model.lines(for: prompt).count == 1 ? "Add a note" : "",
                            isFocused: model.focus == .init(prompt: prompt, line: line.id),
                            accessibilityLabel: "\(prompt.title), note \(index + 1)",
                            identifier: "editor.\(prompt.rawValue).\(index)",
                            tint: UIColor(prompt.accent),
                            onChange: { model.setText($0, line: line.id, in: prompt) },
                            onReturn: { model.returnPressed(line: line.id, in: prompt) },
                            onEmptyBackspace: { model.backspaceOnEmpty(line: line.id, in: prompt) },
                            onFocus: { model.didFocus(line: line.id, in: prompt) })
                    }
                    .id(line.id)
                }
            }

            if model.showsAddRow(prompt) {
                Button {
                    model.moveFocus(to: prompt)
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(TILFont.subhead)
                        .foregroundStyle(TILColor.textSecondary)
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add to \(prompt.title)")
                .accessibilityIdentifier("editor.add.\(prompt.rawValue)")
            }
        }
        .padding(.top, TILSpace.s14)
        .padding(.bottom, TILSpace.s12)
    }
}

/// Sits on top of the keyboard: jump to a prompt, or move to the next one.
private struct PromptSwitcherBar: View {
    let model: EntryEditorViewModel

    var body: some View {
        HStack(spacing: TILSpace.s4) {
            ForEach(Prompt.allCases) { prompt in
                let selected = model.focus?.prompt == prompt
                Button {
                    model.moveFocus(to: prompt)
                } label: {
                    RoundedRectangle(cornerRadius: TILRadius.sm, style: .continuous)
                        .fill(selected ? prompt.tint : .clear)
                        .frame(width: 34, height: 30)
                        .overlay(Image(systemName: prompt.symbol).font(.system(size: 15)).foregroundStyle(selected ? prompt.accent : TILColor.textSecondary))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(prompt.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("editor.jump.\(prompt.rawValue)")
            }
            Spacer()
            Button(model.actionTitle) { model.advance() }
                .font(TILFont.headline)
                .foregroundStyle(TILColor.textPrimary)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityIdentifier("editor.next")
        }
        .padding(.horizontal, TILSpace.s6)
        .padding(.trailing, TILSpace.s10)
        .background(TILColor.accessoryBg)
        .overlay(alignment: .top) { Rectangle().fill(TILColor.accessoryBorder).frame(height: 1) }
    }
}
