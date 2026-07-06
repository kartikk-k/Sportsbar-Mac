import SwiftUI
import Combine

// MARK: - App entry

@main
struct SportsbarApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var store: SportsStore
    @StateObject private var launchAtLogin = LaunchAtLogin()

    init() {
        let settings = AppSettings()
        _settings = StateObject(wrappedValue: settings)
        _store = StateObject(wrappedValue: SportsStore(settings: settings))
    }

    var body: some Scene {
        MenuBarExtra {
            ContentView()
                .environmentObject(settings)
                .environmentObject(store)
                .environmentObject(launchAtLogin)
        } label: {
            MenuBarLabel()
                .environmentObject(settings)
                .environmentObject(store)
                .task {
                    // Start data + restore pinned windows on launch, so both
                    // work even if the popover is never opened.
                    store.startAutoRefresh()
                    store.startSimulationLoop()
                    PinnedWindowManager.shared.sync(settings: settings, store: store)
                }
                // Reconcile windows whenever live data or settings change.
                .onReceive(store.objectWillChange) { _ in
                    PinnedWindowManager.shared.sync(settings: settings, store: store)
                }
                .onReceive(settings.objectWillChange) { _ in
                    PinnedWindowManager.shared.sync(settings: settings, store: store)
                }
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Menu bar label

/// The content shown in the macOS menu bar. All the decision logic lives in
/// `MenuBarResolver`; this view just renders its result next to the icon.
struct MenuBarLabel: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var store: SportsStore
    @ObservedObject private var logos = LogoCache.shared

    private var resolver: MenuBarResolver {
        MenuBarResolver(
            display: settings.menuBarDisplay,
            showLiveScore: settings.showLiveScore,
            preferredSport: settings.preferredSport,
            favoriteDriverID: settings.favoriteDriverID
        )
    }

    var body: some View {
        let content = resolver.resolve(using: store)
        // Live football with cached logos → one composed image (no SF icon).
        if let fb = content.footballScore,
           let composed = logos.composedFootballLabel(
               homeURL: fb.homeLogoURL, awayURL: fb.awayLogoURL, score: fb.scoreText) {
            Image(nsImage: composed)
        } else if let f1 = content.f1Driver {
            // F1: a single composed image (team logo + code + position). No SF
            // icon — the team logo already reads as F1, and a standalone
            // Image(nsImage:) is what MenuBarExtra renders reliably.
            Image(nsImage: logos.composedF1Driver(
                teamLogoURL: f1.teamLogoURL, colorHex: f1.teamColorHex,
                code: f1.code, position: f1.position, badge: f1.badge))
        } else {
            HStack(spacing: 4) {
                Image(systemName: content.symbol)
                if let fb = content.footballScore {
                    // Logos still downloading — show the score as a placeholder.
                    Text(fb.scoreText).monospacedDigit()
                } else if let text = content.text {
                    Text(text)
                        .foregroundStyle(content.isLiveHighlight ? Color.red : Color.primary)
                }
            }
        }
    }
}

// MARK: - Popover content

struct ContentView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var store: SportsStore

    @State private var selectedSport: Sport = .football
    @State private var showingSettings = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if showingSettings {
                SettingsView(selectedSport: selectedSport)
            } else {
                sportTabs
                Divider()
                eventList
            }
        }
        .frame(width: 340, height: 460)
        .onAppear {
            selectedSport = settings.lastSport
            store.startAutoRefresh()
            store.startSimulationLoop()
            PinnedWindowManager.shared.sync(settings: settings, store: store)
        }
    }

    private var isCurrentSportPinned: Bool {
        settings.pinnedSports.contains(selectedSport)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 14) {
            Text("Sportsbar").font(.headline)
            Spacer()
            Button { Task { await store.refresh(sport: selectedSport) } } label: {
                if store.loadingSports.contains(selectedSport) {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .buttonStyle(.plain).help("Refresh")

            // Pin the currently-selected sport to its own floating window.
            Button {
                settings.togglePinned(selectedSport)
                PinnedWindowManager.shared.sync(settings: settings, store: store)
            } label: {
                Image(systemName: isCurrentSportPinned ? "pin.fill" : "pin")
            }
            .buttonStyle(.plain)
            .help(isCurrentSportPinned ? "Unpin \(selectedSport.title)" : "Pin \(selectedSport.title)")

            Button {
                withAnimation { showingSettings.toggle() }
            } label: {
                Image(systemName: showingSettings ? "chevron.left" : "gearshape")
            }
            .buttonStyle(.plain)
            .help(showingSettings ? "Back" : "Settings")

            Button { NSApplication.shared.terminate(nil) } label: {
                Image(systemName: "power")
            }
            .buttonStyle(.plain).help("Quit Sportsbar")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: Tabs

    private var sportTabs: some View {
        PillTabBar(
            items: Sport.allCases.map {
                .init(tab: $0, title: $0.title, symbol: $0.menuBarSymbol)
            },
            selection: $selectedSport,
            onSelect: { settings.lastSport = $0 }
        )
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: List

    private var eventList: some View {
        let events = store.upcoming(for: selectedSport)
        return Group {
            if store.loadingSports.contains(selectedSport) && events.isEmpty {
                loading
            } else if let error = store.errorsBySport[selectedSport], events.isEmpty {
                errorState(error)
            } else if events.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(events) { event in
                            row(for: event)
                            Divider().opacity(0.4)
                        }
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 6)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func row(for event: SportsEvent) -> some View {
        switch event.sport {
        case .football: FootballRow(event: event)
        case .formula1: FormulaRow(event: event, favoriteDriverID: settings.favoriteDriverID)
        case .mma: MMARow(event: event)
        }
    }

    private var loading: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text("Loading \(selectedSport.title)…")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "wifi.exclamationmark").font(.title2).foregroundStyle(.secondary)
            Text("Couldn't load events").font(.callout)
            Text(message).font(.caption2).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).padding(.horizontal)
            Button("Retry") { Task { await store.refresh(sport: selectedSport) } }
                .controlSize(.small)
        }
        .padding()
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: selectedSport.symbol).font(.title).foregroundStyle(.secondary)
            Text("No upcoming \(selectedSport.title) events")
                .font(.callout).foregroundStyle(.secondary)
            if selectedSport == .football {
                Text("Add more leagues in Settings.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding()
    }

}
