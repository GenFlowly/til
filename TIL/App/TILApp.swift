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
        case ready(Journal)
        case failed(String)
    }

    let options: LaunchOptions
    let settings: AppSettings
    private(set) var phase: Phase = .loading

    init(options: LaunchOptions) {
        self.options = options
        settings = AppSettings(defaults: options.makeDefaults())
    }

    func start() async {
        guard case .loading = phase else { return }
        // An export can outlive its share sheet if the app was closed mid-share.
        JournalExport.removeFiles()
        do {
            let store = try Self.openStore(options)
            let journal = Journal(store: store, clock: options.clock, calendar: options.calendar)
            if let seed = options.seed { try await DemoData.seed(seed, into: journal) }
            phase = .ready(journal)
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
            case .ready(let journal):
                RootView(autostart: boot.options.autostart)
                    .environment(journal)
            case .failed(let message):
                StartupErrorView(message: message)
            }
        }
        .environment(boot.settings)
        .environment(AppRouter.shared)
        .preferredColorScheme(boot.colorScheme)
        .task { await boot.start() }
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
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: Tab = .today
    @State private var flow: EntryFlowRequest?
    /// The day the flow last opened by itself, so closing it isn't undone by the next foreground.
    @State private var autostartedDay: DayKey?
    @State private var shownDay: DayKey?

    var body: some View {
        TabView(selection: $tab) {
            TodayScreen()
                .tabItem { Label("Today", systemImage: "sun.min") }
                .tag(Tab.today)
            CalendarScreen()
                .tabItem { Label("Calendar", systemImage: "calendar") }
                .tag(Tab.calendar)
        }
        .tint(TILColor.textPrimary)
        .environment(\.openEntryFlow, OpenEntryFlowAction { section in
            flow = EntryFlowRequest(day: journal.today, start: section)
        })
        .sheet(item: $flow) { request in
            EntryFlowScreen(request: request) { flow = nil }
        }
        .task {
            shownDay = journal.today
            await openFlowIfNothingWritten()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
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
    }

    /// Open the app, cursor already in the first field: no home screen in the way on a day with nothing written.
    private func openFlowIfNothingWritten() async {
        let today = journal.today
        guard autostart, flow == nil, autostartedDay != today else { return }
        guard let entry = try? await journal.entry(for: today), entry.isEmpty else { return }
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
