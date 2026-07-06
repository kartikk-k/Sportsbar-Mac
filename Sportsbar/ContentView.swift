import SwiftUI

// MARK: - App entry

@main
struct SportsbarApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var store: SportsStore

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
        } label: {
            MenuBarLabel()
                .environmentObject(settings)
                .environmentObject(store)
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Menu bar label

/// The content shown in the macOS menu bar, driven by the user's display mode.
struct MenuBarLabel: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var store: SportsStore

    var body: some View {
        switch settings.menuBarDisplay {
        case .iconOnly:
            Image(systemName: "sportscourt.fill")
        case .nextEvent:
            HStack(spacing: 4) {
                Image(systemName: "sportscourt.fill")
                if let text = nextEventText {
                    Text(text)
                }
            }
        case .liveScore:
            HStack(spacing: 4) {
                Image(systemName: "sportscourt.fill")
                if let text = liveText {
                    Text(text)
                }
            }
        }
    }

    private var nextEventText: String? {
        guard let e = store.headlineEvent else { return nil }
        if e.isLive { return liveText }
        let rel = e.date.timeIntervalSinceNow
        if rel < 0 { return e.sport.emoji }
        let hours = Int(rel / 3600)
        if hours < 1 { return "\(e.sport.emoji) <1h" }
        if hours < 48 { return "\(e.sport.emoji) \(hours)h" }
        return "\(e.sport.emoji) \(hours / 24)d"
    }

    private var liveText: String? {
        // Prefer a live football score; otherwise show any live marker.
        let live = Sport.allCases.flatMap { store.liveEvents(for: $0) }
        guard let e = live.first else {
            // Nothing live — fall back to icon only (return nil = just the icon).
            return nil
        }
        if e.sport == .football, let score = e.compactScore {
            return "\(e.sport.emoji) \(score)"
        }
        return "\(e.sport.emoji) LIVE"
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
            Divider()
            footer
        }
        .frame(width: 340, height: 460)
        .onAppear {
            selectedSport = settings.lastSport
            store.startAutoRefresh()
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Image(systemName: "sportscourt.fill").foregroundStyle(.tint)
            Text("Sportsbar").font(.headline)
            Spacer()
            Button {
                withAnimation { showingSettings.toggle() }
            } label: {
                Image(systemName: showingSettings ? "chevron.left" : "gearshape")
            }
            .buttonStyle(.plain)
            .help(showingSettings ? "Back" : "Settings")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: Tabs

    private var sportTabs: some View {
        Picker("Sport", selection: $selectedSport) {
            ForEach(Sport.allCases) { sport in
                Label(sport.title, systemImage: sport.symbol).tag(sport)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .onChange(of: selectedSport) { _, newValue in
            settings.lastSport = newValue
        }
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

    // MARK: Footer

    private var footer: some View {
        HStack {
            if store.loadingSports.contains(selectedSport) {
                ProgressView().controlSize(.mini)
                Text("Refreshing…").font(.caption2).foregroundStyle(.secondary)
            } else if let updated = store.lastUpdated {
                Text("Updated \(updated.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            Button { Task { await store.refresh(sport: selectedSport) } } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain).help("Refresh")
            Button { NSApplication.shared.terminate(nil) } label: {
                Image(systemName: "power")
            }
            .buttonStyle(.plain).help("Quit Sportsbar")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
