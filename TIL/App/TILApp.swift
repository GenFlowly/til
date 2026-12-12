import SwiftUI

@main
struct TILApp: App {
    @State private var boot = AppBootstrap(options: LaunchOptions(arguments: ProcessInfo.processInfo.arguments))

    var body: some Scene {
        WindowGroup {
            AppRoot(boot: boot)
                .preferredColorScheme(boot.options.colorScheme)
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
    private(set) var phase: Phase = .loading

    init(options: LaunchOptions) { self.options = options }

    func start() async {
        guard case .loading = phase else { return }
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
}

struct AppRoot: View {
    let boot: AppBootstrap

    var body: some View {
        Group {
            switch boot.phase {
            case .loading:
                SplashView()
            case .ready(let journal):
                RootView().environment(journal)
            case .failed(let message):
                StartupErrorView(message: message)
            }
        }
        .task { await boot.start() }
    }
}

/// Same picture as the launch screen, so the hand-off is invisible.
struct SplashView: View {
    var body: some View {
        ZStack {
            TILColor.bgCanvas.ignoresSafeArea()
            DayRing(filled: Set(Prompt.allCases), size: .xl)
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

struct RootView: View {
    enum Tab: Hashable { case today, calendar }
    @State private var tab: Tab = .today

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
    }
}
