import SwiftUI

/// Every knob the app has, in one sheet from the calendar gear. Cards on the canvas, as in Figma.
struct SettingsScreen: View {
    @Environment(AppSettings.self) private var settings
    @Environment(Journal.self) private var journal
    @Environment(\.dismiss) private var dismiss
    @State private var exportURL: URL?
    @State private var exportReady = false

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: TILSpace.s20) {
                    group("Appearance", note: "System follows your iPhone.") {
                        Picker("Appearance", selection: $settings.appearance) {
                            ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .accessibilityIdentifier("settings.appearance")
                    }

                    group("Daily question",
                          note: settings.notificationsDenied
                            ? "Notifications are off for TIL. Turn them on in the Settings app, then try again."
                            : "A notification asks \u{201C}What did you ship today?\u{201D} at the same time each day and opens straight into the first question.") {
                        card {
                            Toggle("Ask me every day", isOn: Binding(
                                get: { settings.dailyQuestionEnabled },
                                set: { on in Task { await settings.setDailyQuestion(on) } }))
                                .tint(TILColor.accentNext)
                                .foregroundStyle(TILColor.textPrimary)
                                .padding(.horizontal, TILSpace.s16)
                                .frame(minHeight: 48)
                                .accessibilityIdentifier("settings.dailyQuestion")
                            if settings.dailyQuestionEnabled {
                                Hairline().padding(.leading, TILSpace.s16)
                                DatePicker("At", selection: Binding(
                                    get: { settings.questionTime(calendar: journal.calendar) },
                                    set: { settings.setQuestionTime($0, calendar: journal.calendar) }),
                                           displayedComponents: .hourAndMinute)
                                    .foregroundStyle(TILColor.textPrimary)
                                    .padding(.horizontal, TILSpace.s16)
                                    .frame(minHeight: 48)
                                    .accessibilityIdentifier("settings.questionTime")
                            }
                        }
                    }

                    group("Timebox", note: "Short entries keep the habit going. The countdown never stops you.") {
                        card {
                            HStack {
                                Text("Countdown while writing").foregroundStyle(TILColor.textPrimary)
                                Spacer(minLength: TILSpace.s8)
                                Picker("Countdown while writing", selection: $settings.timeboxMinutes) {
                                    ForEach(AppSettings.timeboxOptions, id: \.self) { Text(AppSettings.timeboxTitle($0)).tag($0) }
                                }
                                .pickerStyle(.menu)
                                .labelsHidden()
                                .tint(TILColor.textSecondary)
                                .accessibilityLabel("Countdown while writing")
                                .accessibilityValue(AppSettings.timeboxTitle(settings.timeboxMinutes))
                                .accessibilityIdentifier("settings.timebox")
                            }
                            .padding(.horizontal, TILSpace.s16)
                            .frame(minHeight: 48)
                        }
                    }

                    group("Data", note: "A Markdown file of every day, to keep or share.") {
                        card {
                            if let exportURL {
                                ShareLink(item: exportURL) {
                                    HStack {
                                        Text("Export entries").foregroundStyle(TILColor.textPrimary)
                                        Spacer(minLength: TILSpace.s8)
                                        Image(systemName: "square.and.arrow.up").foregroundStyle(TILColor.textPrimary).accessibilityHidden(true)
                                    }
                                    .padding(.horizontal, TILSpace.s16)
                                    .frame(minHeight: 48)
                                    .contentShape(Rectangle())
                                }
                                .accessibilityIdentifier("settings.export")
                            } else {
                                Text(exportReady ? "Nothing to export yet" : "Preparing export\u{2026}")
                                    .foregroundStyle(TILColor.textSecondary)
                                    .padding(.horizontal, TILSpace.s16)
                                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            }
                        }
                    }
                }
                .font(TILFont.body)
                .padding(.horizontal, TILSpace.s20)
                .padding(.top, TILSpace.s8)
                .padding(.bottom, TILSpace.s24)
            }
            .background(TILColor.bgCanvas.ignoresSafeArea())
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("settings.done")
                }
            }
        }
        .tint(TILColor.textPrimary)
        .task { await prepareExport() }
    }

    /// Small caps caption, the controls, and a footnote, as in the Figma Settings sheet.
    private func group<Content: View>(_ title: String, note: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: TILSpace.s8) {
            FieldLabel(text: title)
                .padding(.leading, TILSpace.s4)
                .accessibilityAddTraits(.isHeader)
            content()
            Text(note)
                .font(TILFont.footnote)
                .foregroundStyle(TILColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, TILSpace.s4)
        }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .background(TILColor.bgSurface, in: RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
    }

    private func prepareExport() async {
        defer { exportReady = true }
        guard let entries = try? await journal.allEntries(), !entries.isEmpty else { return }
        exportURL = try? JournalExport.writeFile(JournalExport.markdown(entries, calendar: journal.calendar))
    }
}
