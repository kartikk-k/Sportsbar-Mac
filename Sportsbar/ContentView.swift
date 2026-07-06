import SwiftUI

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
        HStack(spacing: 4) {
            Image(systemName: content.symbol)
            if let text = content.text {
                Text(text)
                    .foregroundStyle(content.isLiveHighlight ? Color.red : Color.primary)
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
        }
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
