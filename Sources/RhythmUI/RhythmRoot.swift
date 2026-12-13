import Foundation
import RhythmCore
import SwiftUI

public struct RhythmRoot: View {
    private static let liveStore = Result { try openStore() }
    private let store: Result<HealthStore, any Error>

    public init() {
        store = Self.liveStore
    }

    public init(store: HealthStore) {
        self.store = .success(store)
    }

    public var body: some View {
        switch store {
        case .success(let store):
            JournalNavigation(store: store)
        case .failure:
            ContentUnavailableView(
                "Journal unavailable",
                systemImage: "book.closed",
                description: Text("Rhythm couldn’t open its local data. Reopen the app to try again.")
            )
        }
    }

    #if os(iOS)
    public static func setUpNudges() {
        let nudges = NudgeCoordinator.shared
        nudges.install()
        if case .success(let store) = liveStore { nudges.configure(store: store) }
    }

    public static func setUpAppleHealthBackgroundDelivery() {
        if case .success(let store) = liveStore {
            AppleHealthAccess.shared.configure(store: store)
        }
    }
    #endif

    #if os(macOS)
    @ViewBuilder
    public static func settingsView() -> some View {
        switch liveStore {
        case .success(let store):
            MacSettingsView(store: store)
        case .failure:
            ContentUnavailableView("Settings unavailable", systemImage: "gearshape")
        }
    }
    #endif

    private static func openStore() throws -> HealthStore {
        let environment = ProcessInfo.processInfo.environment
        var databaseURL = try RhythmStorage.databaseURL(in: RhythmStorage.supportDirectory())

        #if DEBUG
        if let testStore = environment["RHYTHM_TEST_STORE"],
           let id = UUID(uuidString: testStore) {
            databaseURL = databaseURL.deletingLastPathComponent()
                .appending(path: "UITests/\(id.uuidString)", directoryHint: .isDirectory)
                .appending(path: "rhythm.sqlite")
        }
        #endif

        #if targetEnvironment(simulator)
        let container: String? = nil
        #else
        let container = environment["RHYTHM_LOCAL_ONLY"] == "1"
            ? nil
            : Bundle.main.object(forInfoDictionaryKey: "RhythmCloudKitContainer") as? String
        #endif

        return try HealthStore(
            databaseURL: databaseURL,
            cloudKitContainer: container
        )
    }
}

private struct JournalNavigation: View {
    let store: HealthStore

    @State private var isLogging = false
    @State private var syncFailed = false
    @AppStorage(SetupCompletion.key) private var setupCompleted = false
    @State private var tab: JournalDestination = .today
    #if os(iOS)
    @Environment(\.scenePhase) private var scenePhase
    @State private var settingsPresented = false
    #endif
    #if os(macOS)
    @State private var selection: JournalDestination? = .today
    #endif

    private var setupPresented: Binding<Bool> {
        Binding(get: { !setupCompleted && !SetupCompletion.skipForTesting }, set: { _ in })
    }

    var body: some View {
        navigation
            .sheet(isPresented: $isLogging) {
                NavigationStack {
                    ManualIntakeView(store: store)
                }
            }
            .task {
                do {
                    try await store.syncEngine?.start()
                } catch {
                    syncFailed = true
                }
            }
            #if os(macOS)
            .sheet(isPresented: setupPresented) {
                FirstRunSetupView { setupCompleted = true }
            }
            .modifier(MacHealthDataLifecycle(store: store))
            #endif
            #if os(iOS)
            .fullScreenCover(isPresented: setupPresented) {
                FirstRunSetupView { setupCompleted = true }
            }
            .sheet(isPresented: $settingsPresented) {
                NavigationStack {
                    RhythmSettingsView(store: store)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                SheetActionButton("Close Settings", .dismiss) { settingsPresented = false }
                                    .accessibilityIdentifier("close-settings")
                            }
                        }
                }
            }
            .onChange(of: scenePhase, initial: true) { _, phase in
                guard phase == .active else { return }
                AppleHealthAccess.shared.configure(store: store)
                Task { await AppleHealthAccess.shared.refresh() }
            }
            #endif
    }

    private var navigation: some View {
        #if os(iOS)
        TabView(selection: $tab) {
            Tab("Today", systemImage: "book.closed", value: .today) {
                today
                    .safeAreaInset(edge: .bottom, alignment: .trailing) {
                        Button {
                            isLogging = true
                        } label: {
                            Label("Log", systemImage: "plus")
                                .font(.headline)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .accessibilityIdentifier("log-intake")
                        .padding(.trailing, 22)
                        .padding(.bottom, 6)
                    }
            }
            Tab("Review", systemImage: "text.book.closed", value: .reviews) {
                page(.reviews)
            }
        }
        #else
        NavigationSplitView {
            List(selection: $selection) {
                Section("Journal") {
                    ForEach(JournalDestination.allCases) { destination in
                        Label(destination.title, systemImage: destination.icon)
                            .tag(destination)
                    }
                }
            }
            .navigationTitle("Rhythm")
            .safeAreaInset(edge: .bottom) {
                MacJournalSidebarStatus(store: store, syncFailed: syncFailed)
            }
            .navigationSplitViewColumnWidth(min: 168, ideal: 196, max: 250)
        } detail: {
            let destination = selection ?? .today
            Group {
                if destination == .today {
                    today
                } else {
                    page(destination)
                }
            }
            .toolbar {
                if destination == .today {
                    Button {
                        isLogging = true
                    } label: {
                        Label("Log Intake", systemImage: "plus")
                    }
                    .accessibilityIdentifier("log-intake")
                }
            }
        }
        #endif
    }

    private var today: some View {
        JournalPage {
            #if os(iOS)
            HStack(alignment: .top) {
                TodayHeader()
                Spacer()
                Button {
                    settingsPresented = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("open-settings")
            }
            #else
            TodayHeader()
            #endif
            TimelineView(.everyMinute) { context in
                VStack(alignment: .leading, spacing: 22) {
                    if let day = Calendar.current.dateInterval(of: .day, for: context.date) {
                        IntakeTimeline(store: store, day: day)
                    }
                }
            }
        }
        #if os(iOS)
        .refreshable {
            await AppleHealthAccess.shared.refresh()
        }
        #endif
    }

    private func page(_ destination: JournalDestination) -> some View {
        JournalPage {
            JournalHeading(title: destination.heading)
                .accessibilityIdentifier(destination.rawValue + "-heading")
            if destination == .reviews {
                TimelineView(.everyMinute) { context in
                    WeeklyReviewsView(store: store, date: context.date)
                }
            }
        }
    }
}

private struct TodayHeader: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            #if os(macOS)
            Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            #else
            JournalHeading(title: "Today")
            #endif
        }
    }
}

private enum JournalDestination: String, CaseIterable, Identifiable {
    case today, reviews

    var id: Self { self }

    var title: String {
        switch self {
        case .today: "Today"
        case .reviews: "Weekly Reviews"
        }
    }

    var heading: String {
        #if os(iOS)
        switch self {
        case .reviews: "Weekly Review"
        default: title
        }
        #else
        title
        #endif
    }

    var icon: String {
        switch self {
        case .today: "book.closed"
        case .reviews: "text.book.closed"
        }
    }
}

#if os(macOS)
private struct MacJournalSidebarStatus: View {
    let store: HealthStore
    let syncFailed: Bool

    var body: some View {
        Text(syncStatus)
            .accessibilityIdentifier("sidebar-sync-status")
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.bar)
    }

    private var syncStatus: String {
        if store.cloudKitSetupFailed || syncFailed { return "iCloud unavailable" }
        guard let engine = store.syncEngine else { return "Local journal" }
        if engine.isSynchronizing { return "Syncing with iCloud…" }
        return engine.isRunning ? "iCloud sync enabled" : "Starting iCloud sync…"
    }
}
#endif
