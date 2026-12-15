import SwiftUI

enum SettingsRoute: Hashable {
    case language
}

/// The Settings sheet, presented from the root. The screen inside is built again when the language changes, so every
/// word on it follows at once; the navigation path lives out here, so the language picker stays open through that.
struct SettingsSheet: View {
    @Environment(AppSettings.self) private var settings
    @State private var path: [SettingsRoute] = []

    var body: some View {
        SettingsScreen(path: $path).id(settings.language)
    }
}

/// Every knob the app has, in one sheet from the calendar gear. Cards on the canvas, as in Figma.
struct SettingsScreen: View {
    @Binding var path: [SettingsRoute]
    @Environment(AppSettings.self) private var settings
    @Environment(Journal.self) private var journal
    @Environment(CloudSync.self) private var cloud
    @Environment(\.dismiss) private var dismiss
    /// nil until checked; Export only shows once there is something to export.
    @State private var hasEntries: Bool?
    @State private var exporting = false
    @State private var confirmingDelete = false

    var body: some View {
        @Bindable var settings = settings
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: TILSpace.s20) {
                    group("Appearance") {
                        Picker("Appearance", selection: $settings.appearance) {
                            ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .accessibilityIdentifier("settings.appearance")
                    }

                    group("Language") {
                        card {
                            NavigationLink(value: SettingsRoute.language) {
                                ValueRow {
                                    Text("Language").foregroundStyle(TILColor.textPrimary)
                                } value: {
                                    HStack(spacing: TILSpace.s8) {
                                        Text(settings.languageInUse.name).foregroundStyle(TILColor.textSecondary)
                                        Image(systemName: "chevron.right")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(TILColor.textSecondary)
                                            .accessibilityHidden(true)
                                    }
                                }
                                .padding(.horizontal, TILSpace.s16)
                                .frame(minHeight: 48)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityValue(settings.languageInUse.name)
                            .accessibilityIdentifier("settings.language")
                        }
                    }

                    group("Daily question",
                          note: settings.notificationsDenied ? String(app: "Notifications are off for TIL. Turn them on in the Settings app, then try again.") : nil) {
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

                    group("Timebox") {
                        card {
                            ValueRow {
                                Text("Countdown while writing").foregroundStyle(TILColor.textPrimary)
                            } value: {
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

                    group("Data", note: CloudStatusText.footnote(cloud.status)) {
                        card {
                            CloudStatusRow(status: cloud.status, now: journal.clock.now())
                            Hairline().padding(.leading, TILSpace.s16)
                            if hasEntries != false {
                                Button { Task { await export() } } label: {
                                    HStack {
                                        Text("Export entries").foregroundStyle(TILColor.textPrimary)
                                        Spacer(minLength: TILSpace.s8)
                                        Image(systemName: "square.and.arrow.up").foregroundStyle(TILColor.textPrimary).accessibilityHidden(true)
                                    }
                                    .padding(.horizontal, TILSpace.s16)
                                    .frame(minHeight: 48)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(hasEntries == nil || exporting)
                                .accessibilityIdentifier("settings.export")
                            } else {
                                Text("Nothing to export yet")
                                    .foregroundStyle(TILColor.textSecondary)
                                    .padding(.horizontal, TILSpace.s16)
                                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            }
                        }
                    }

                    if hasEntries == true {
                        card {
                            Button { confirmingDelete = true } label: {
                                Text("Delete all entries")
                                    .foregroundStyle(TILColor.textDestructive)
                                    .padding(.horizontal, TILSpace.s16)
                                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("settings.deleteAll")
                        }
                    }
                }
                .font(TILFont.body)
                .padding(.horizontal, TILSpace.s20)
                .padding(.top, TILSpace.s8)
                .padding(.bottom, TILSpace.s24)
            }
            .background(TILColor.bgCanvas.ignoresSafeArea())
            .navigationTitle(String(app: "Settings"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("settings.done")
                }
            }
            .navigationDestination(for: SettingsRoute.self) { route in
                switch route {
                case .language: LanguagePicker()
                }
            }
        }
        .tint(TILColor.textPrimary)
        .task { hasEntries = (try? await journal.earliestDay()) != nil }
        .alert(String(app: "Delete all entries?"), isPresented: $confirmingDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { Task { await deleteAll() } }
        } message: {
            Text(CloudStatusText.deleteMessage(cloud.status))
        }
    }

    private func deleteAll() async {
        do {
            try await journal.deleteEverything()
            hasEntries = false
        } catch {
            hasEntries = (try? await journal.earliestDay()) != nil
        }
    }

    /// Small caps caption and the controls, as in the Figma Settings sheet. A note appears only when something needs
    /// fixing (notifications refused, iCloud off or full); the controls explain themselves otherwise.
    private func group<Content: View>(_ title: LocalizedStringResource, note: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: TILSpace.s8) {
            FieldLabel(text: String(app: title))
                .padding(.leading, TILSpace.s4)
                .accessibilityAddTraits(.isHeader)
            content()
            if let note {
                Text(note)
                    .font(TILFont.footnote)
                    .foregroundStyle(TILColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, TILSpace.s4)
            }
        }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .background(TILColor.bgSurface, in: RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
    }

    /// The file is written on tap and removed as soon as the share sheet closes, so no copy of the journal is left
    /// in the app's temporary folder.
    private func export() async {
        exporting = true
        defer { exporting = false }
        guard let entries = try? await journal.allEntries(), !entries.isEmpty,
              let url = try? JournalExport.writeFile(JournalExport.markdown(entries, calendar: journal.calendar)) else { return }
        ShareSheet.present(url) { JournalExport.removeFiles() }
    }
}

/// UIKit's share sheet, for its completion callback: SwiftUI's ShareLink never says when the sheet has closed.
@MainActor
enum ShareSheet {
    static func present(_ url: URL, onClose: @escaping @MainActor () -> Void) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard var top = scene?.keyWindow?.rootViewController else { return onClose() }
        while let presented = top.presentedViewController { top = presented }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.completionWithItemsHandler = { activity, completed, _, _ in
            // Cancelling a destination (a half-written Mail, say) returns to the sheet with completed == false;
            // the file is still needed then. Done, or the whole sheet dismissed, means it isn't.
            guard completed || activity == nil else { return }
            MainActor.assumeIsolated { onClose() }
        }
        top.present(sheet, animated: true)
    }
}
