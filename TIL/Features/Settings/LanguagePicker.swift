import SwiftUI

/// Pushed from the Language row. System first, with the language the iPhone would give under it, then every language
/// the app ships in its own name, a check on the one in use. Tapping a row changes the language on the spot: this
/// list, the sheet behind it and every screen are built again in it, and the list stays open.
struct LanguagePicker: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router

    var body: some View {
        ScrollView {
            VStack(spacing: TILSpace.s20) {
                card {
                    let system = LanguageCatalog.systemChoice()
                    LanguageRow(name: String(app: "System", comment: "Language: follow the iPhone's setting"),
                                detail: String(app: "\(system.name), from your iPhone",
                                               comment: "Under System in the language list; %@ is a language's name"),
                                chosen: settings.language == nil) { settings.language = nil }
                        .accessibilityIdentifier("language.system")
                }
                card {
                    ForEach(Array(LanguageCatalog.shipped.enumerated()), id: \.element.id) { index, language in
                        if index > 0 { Hairline().padding(.leading, TILSpace.s16) }
                        LanguageRow(name: language.name, code: language.code, chosen: settings.language == language.code) {
                            settings.language = language.code
                        }
                        .accessibilityIdentifier("language.\(language.code)")
                    }
                }
            }
            .font(TILFont.body)
            .padding(.horizontal, TILSpace.s20)
            .padding(.top, TILSpace.s8)
            .padding(.bottom, TILSpace.s24)
        }
        .background(TILColor.bgCanvas.ignoresSafeArea())
        .navigationTitle(String(app: "Language"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { router.settingsPresented = false }.accessibilityIdentifier("settings.done")
            }
        }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .background(TILColor.bgSurface, in: RoundedRectangle(cornerRadius: TILRadius.lg, style: .continuous))
    }
}

/// One language. The name is spoken in that language by VoiceOver, so "Español" is not read as English.
private struct LanguageRow: View {
    let name: String
    var detail: String?
    var code: String?
    let chosen: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            HStack(spacing: TILSpace.s8) {
                VStack(alignment: .leading, spacing: TILSpace.s2) {
                    Text(spokenName)
                        .fontWeight(chosen ? .semibold : .regular)
                        .foregroundStyle(TILColor.textPrimary)
                    if let detail {
                        Text(detail).font(TILFont.footnote).foregroundStyle(TILColor.textSecondary)
                    }
                }
                Spacer(minLength: TILSpace.s8)
                if chosen {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(TILColor.accentDone)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, TILSpace.s16)
            .padding(.vertical, TILSpace.s12)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? [.isSelected] : [])
    }

    private var spokenName: AttributedString {
        var text = AttributedString(name)
        if let code { text.languageIdentifier = code }
        return text
    }
}
