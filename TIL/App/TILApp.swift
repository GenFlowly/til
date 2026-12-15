import SwiftUI

@main
struct TILApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var boot = AppBootstrap(options: LaunchOptions(arguments: ProcessInfo.processInfo.arguments))

    var body: some Scene {
        WindowGroup {
            AppRoot(boot: boot)
        }
    }
}

/// Opens the store and loads optional demo data before the UI appears.
@MainActor
@Observable
final class AppBootstrap {
    enum Phase {
        case loading
        case ready(Journal, CloudSync)
        case failed(String)
    }

    let options: LaunchOptions
    let settings: AppSettings
    private(set) var phase: Phase = .loading

    init(options: LaunchOptions) {
        self.options = options
        settings = AppSettings(defaults: options.makeDefaults(), domain: options.defaultsDomain)
    }

    func start() async {
        guard case .loading = phase else { return }
        // An export can outlive its share sheet if the app was closed mid-share.
        JournalExport.removeFiles()
        do {
            let store = try Self.openStore(options)
            let cloud = options.makeCloud(store: store)
            let journal = Journal(store: store, clock: options.clock, calendar: options.calendar, listener: cloud)
            if let seed = options.seed { try await DemoData.seed(seed, into: journal) }
            phase = .ready(journal, cloud)
            await cloud.start(journal: journal)
        } catch {
            phase = .failed(String(describing: error))
        }
    }

    static func openStore(_ options: LaunchOptions) throws -> SQLiteEntryStore {
        if options.databaseName == ":memory:" { return try SQLiteEntryStore(path: ":memory:") }
        let url = try SQLiteEntryStore.defaultURL(named: options.databaseName)
        if options.resetDatabase {
            for suffix in ["", "-wal", "-shm"] {
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
            }
        }
        return try SQLiteEntryStore(path: url.path)
    }

    /// A launch argument wins over the Settings choice, so tests can force an appearance.
    var colorScheme: ColorScheme? { options.colorScheme ?? settings.appearance.colorScheme }
}

struct AppRoot: View {
    let boot: AppBootstrap

    var body: some View {
        Group {
            switch boot.phase {
            case .loading:
                SplashView()
            case .ready(let journal, let cloud):
                RootView(autostart: boot.options.autostart)
                    .environment(journal)
                    .environment(cloud)
            case .failed(let message):
                StartupErrorView(message: message)
            }
        }
        .environment(boot.settings)
        .environment(AppRouter.shared)
        // SwiftUI's own text and formatters follow the chosen language from here; the app's String(app:) follows
        // through LanguageOverride, which AppSettings puts in force.
        .environment(\.locale, boot.settings.locale)
        .onAppear { WindowAppearance.apply(boot.colorScheme) }
        .onChange(of: boot.colorScheme) { _, scheme in WindowAppearance.apply(scheme) }
        .task { await boot.start() }
    }
}

/// Puts the chosen appearance on the app's windows, so every screen follows it at once, sheets included.
/// `preferredColorScheme` didn't: after Dark, choosing Light left the open Settings sheet dark.
@MainActor
enum WindowAppearance {
    static func apply(_ scheme: ColorScheme?) {
        let style: UIUserInterfaceStyle = switch scheme {
        case .light: .light
        case .dark: .dark
        default: .unspecified
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.overrideUserInterfaceStyle = style }
        }
    }
}

/// Same picture as the launch screen, so the hand-off is invisible.
struct SplashView: View {
    var body: some View {
        ZStack {
            TILColor.bgCanvas.ignoresSafeArea()
            DayRing(filled: Set(EntrySection.allCases), size: .xl)
        }
        .accessibilityIdentifier("splash")
    }
}

struct StartupErrorView: View {
    let message: String

    var body: some View {
        VStack(spacing: TILSpace.s12) {
            Text("Your journal could not be opened").font(TILFont.headline).foregroundStyle(TILColor.textPrimary)
            Text(message).font(TILFont.footnote).foregroundStyle(TILColor.textSecondary)
        }
        .multilineTextAlignment(.center)
        .padding(TILSpace.s24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(TILColor.bgCanvas)
    }
}

/// Which entry flow to show: the day and the step to start at.
struct EntryFlowRequest: Identifiable, Equatable {
    let id = UUID()
    let day: DayKey
    let start: EntrySection
}

/// Lets any screen open the entry flow at a section (Today's Add rows).
struct OpenEntryFlowAction {
    let open: @MainActor (EntrySection) -> Void
    @MainActor func callAsFunction(_ section: EntrySection) { open(section) }
}

extension EnvironmentValues {
    @Entry var openEntryFlow = OpenEntryFlowAction { _ in }
}

struct RootView: View {
    enum Tab: Hashable { case today, calendar }
    let autostart: Bool
    @Environment(Journal.self) private var journal
    @Environment(AppRouter.self) private var router
    @Environment(AppSettings.self) private var settings
    @Environment(\.scenePhase) private var scenePhase
    @Environment(CloudSync.self) private var cloud
    @State private var tab: Tab = .today
    @State private var flow: EntryFlowRequest?
    /// The day the flow last opened by itself, so closing it isn't undone by the next foreground.
    @State private var autostartedDay: DayKey?
    @State private var shownDay: DayKey?
    /// How many days a first download brought back, shown once before the daily question opens.
    @State private var restoredDays: Int?

    var body: some View {
        @Bindable var router = router
        // Every screen is built again in the new language. The sheets hang off the ZStack, which stays, so the
        // Settings sheet stays open through a switch: attached to the TabView, it closed with the old one.
        ZStack {
            TabView(selection: $tab) {
                TodayScreen()
                    .tabItem { Label("Today", systemImage: "sun.min") }
                    .tag(Tab.today)
                CalendarScreen()
                    .tabItem { Label("Calendar", systemImage: "calendar") }
                    .tag(Tab.calendar)
            }
            .id(settings.language)
        }
        .tint(TILColor.textPrimary)
        .environment(\.openEntryFlow, OpenEntryFlowAction { section in
            flow = EntryFlowRequest(day: journal.today, start: section)
        })
        .sheet(item: $flow) { request in
            EntryFlowScreen(request: request) { flow = nil }
        }
        .sheet(isPresented: $router.settingsPresented) { SettingsSheet() }
        .task {
            shownDay = journal.today
            await settings.refreshDailyQuestion()
            await openFlowIfNothingWritten()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await cloud.refresh() }
            if shownDay != journal.today {
                shownDay = journal.today
                journal.touch()
            }
            Task { await openFlowIfNothingWritten() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in journal.touch() }
        .onChange(of: router.entryFlowRequests) { _, _ in
            Task { await openFlowForQuestion() }
        }
        .onChange(of: cloud.restore) { _, restore in
            if case .restored(let days) = restore {
                restoredDays = days
                cloud.restoreAcknowledged()
            } else {
                Task { await openFlowIfNothingWritten() }
            }
        }
        .overlay(alignment: .bottom) {
            if let days = restoredDays {
                ToastView(message: String(app: "\(days) days restored from iCloud"), systemImage: "checkmark.icloud")
                    .padding(.horizontal, TILSpace.s24)
                    .padding(.bottom, 64)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task {
                        try? await Task.sleep(for: .seconds(2.5))
                        restoredDays = nil
                        await openFlowIfNothingWritten()
                    }
            }
        }
        .animation(.default, value: restoredDays)
    }

    /// Open the app, cursor already in the first field: no home screen in the way on a day with nothing written.
    /// While yesterday's promise waits for "Did it happen?", Today comes first: the sheet would cover the check.
    private func openFlowIfNothingWritten() async {
        let today = journal.today
        // On a new iPhone the question waits for iCloud, so it never asks about a day written on the old phone.
        guard autostart, flow == nil, autostartedDay != today, !cloud.isWaitingForDownload, restoredDays == nil else { return }
        guard let entry = try? await journal.entry(for: today), entry.isEmpty else { return }
        if entry.promiseCheck == nil, (try? await journal.yesterdaysPromise(before: today)) != nil { return }
        autostartedDay = today
        tab = .today
        flow = EntryFlowRequest(day: today, start: .accomplished)
    }

    /// The daily question was tapped: continue today's entry where it stopped.
    private func openFlowForQuestion() async {
        let today = journal.today
        tab = .today
        guard flow == nil, let entry = try? await journal.entry(for: today), !entry.isComplete else { return }
        let start = EntrySection.allCases.first { !entry.filledSections.contains($0) } ?? .accomplished
        flow = EntryFlowRequest(day: today, start: start)
    }
}
