import SwiftUI

/// The two settings panes.
private enum SettingsTab: String, CaseIterable, Identifiable {
    case global = "Global"
    case sports = "Sports"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .global: return "gearshape"
        case .sports: return "trophy"
        }
    }
}

/// In-popover settings, split into Global (app behaviour) and Sports
/// (per-sport preferences).
struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var store: SportsStore
    @EnvironmentObject var launchAtLogin: LaunchAtLogin

    /// The sport selected in the main view — used to auto-expand its section.
    let selectedSport: Sport

    @State private var tab: SettingsTab = .global

    var body: some View {
        VStack(spacing: 0) {
            settingsTabBar
            Divider()
            ScrollView {
                switch tab {
                case .global: GlobalSettings()
                case .sports: SportsSettings(initialSport: selectedSport)
                }
            }
        }
    }

    private var settingsTabBar: some View {
        PillTabBar(
            items: SettingsTab.allCases.map {
                .init(tab: $0, title: $0.rawValue, symbol: nil)
            },
            selection: $tab
        )
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - Global settings

private struct GlobalSettings: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var store: SportsStore
    @EnvironmentObject var launchAtLogin: LaunchAtLogin
    @State private var loginError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            menuBarSection
            windowSection
            refreshSection
            startupSection
        }
        .padding(14)
    }

    // MARK: Floating window

    private var windowSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsSectionHeader("Floating Windows")

            Toggle(isOn: Binding(
                get: { settings.autoPin },
                set: { settings.autoPin = $0
                       PinnedWindowManager.shared.sync(settings: settings, store: store) }
            )) {
                Text("Auto-pin the priority sport when live").font(.system(size: 13))
            }
            .toggleStyle(.switch).controlSize(.small)
            Text("Shows one floating window following your preferred sport's live event, or any live event if it's idle.")
                .font(.caption2).foregroundStyle(.secondary)

            Divider().padding(.vertical, 2)

            Text("Pin a sport to its own small always-on-top window (shown only while it's live):")
                .font(.caption2).foregroundStyle(.secondary)
            ForEach(Sport.allCases) { sport in
                CheckRow(
                    title: sport.title,
                    symbol: sport.menuBarSymbol,
                    isOn: settings.pinnedSports.contains(sport)
                ) {
                    settings.togglePinned(sport)
                    PinnedWindowManager.shared.sync(settings: settings, store: store)
                }
            }
        }
    }

    // MARK: Startup

    private var startupSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsSectionHeader("Startup")
            Toggle(isOn: Binding(
                get: { launchAtLogin.isEnabled },
                set: { loginError = launchAtLogin.setEnabled($0) }
            )) {
                Text("Launch Sportsbar at login").font(.system(size: 13))
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            if let loginError {
                Text(loginError).font(.caption2).foregroundStyle(.red)
            }
        }
        .onAppear { launchAtLogin.refresh() }
    }

    // MARK: Menu bar

    private var menuBarSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsSectionHeader("Menu Bar")

            HStack {
                Text("Display").font(.system(size: 13))
                Spacer()
                Picker("Display", selection: Binding(
                    get: { settings.menuBarDisplay },
                    set: { settings.menuBarDisplay = $0 }
                )) {
                    ForEach(MenuBarDisplay.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }

            Divider().padding(.vertical, 2)

            CheckRow(
                title: "Show live score",
                isOn: settings.showLiveScore
            ) { settings.showLiveScore.toggle() }
            Text(settings.showLiveScore
                 ? "During a live match the score is shown in the menu bar."
                 : "During a live match a red “LIVE” marker is shown instead.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    // MARK: Auto refresh

    private var refreshSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsSectionHeader("Auto-refresh")
            HStack {
                Text("Live updates every").font(.system(size: 13))
                Spacer()
                Text(intervalLabel(settings.liveRefreshSeconds))
                    .font(.system(size: 13, weight: .semibold)).monospacedDigit()
            }
            Slider(
                value: Binding(
                    get: { settings.liveRefreshSeconds },
                    set: { settings.liveRefreshSeconds = $0 }
                ),
                in: AppSettings.liveRefreshMin...AppSettings.liveRefreshMax,
                step: 15
            )
            Text("When nothing is live, Sportsbar refreshes once an hour.")
                .font(.caption2).foregroundStyle(.secondary)
            if let updated = store.lastUpdated {
                Text("Last updated \(updated.formatted(date: .omitted, time: .shortened)).")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func intervalLabel(_ seconds: Double) -> String {
        let s = Int(seconds)
        if s < 60 { return "\(s)s" }
        let m = s / 60, rem = s % 60
        return rem == 0 ? "\(m)m" : "\(m)m \(rem)s"
    }

}

// MARK: - Sports settings

private struct SportsSettings: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var store: SportsStore

    let initialSport: Sport
    @State private var expanded: Set<Sport> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            preferredSportSection

            VStack(alignment: .leading, spacing: 6) {
                Divider().padding(.bottom, 4)
                SettingsSectionHeader("Sport Options", "slider.horizontal.3", iconColor: .white.opacity(0.6))
                Text("Choose which leagues and details to follow for each sport.")
                    .font(.caption2).foregroundStyle(.secondary)
                ForEach(Array(Sport.allCases.enumerated()), id: \.element) { index, sport in
                    if index > 0 { Divider() }
                    SportDisclosure(
                        sport: sport,
                        isExpanded: expanded.contains(sport)
                    ) {
                        toggle(sport)
                    } content: {
                        sportOptions(for: sport)
                    }
                }
            }

            simulateSection
        }
        .padding(14)
        .onAppear {
            // Open the section for the sport the user was just viewing.
            if expanded.isEmpty { expanded = [initialSport] }
        }
    }

    // MARK: Simulate live (DEV)

    private var simulateSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider().padding(.bottom, 4)
            SettingsSectionHeader("Simulate Live", "ladybug.fill", iconColor: .white.opacity(0.6))
            Text("Developer aid: fake a live event for the checked sports (updates every 30s) so you can preview how live scores look off-season.")
                .font(.caption2).foregroundStyle(.secondary)
            ForEach(Sport.allCases) { sport in
                CheckRow(
                    title: sport.title,
                    symbol: sport.menuBarSymbol,
                    isOn: settings.simulatedLiveSports.contains(sport)
                ) { settings.toggleSimulatedLive(sport) }
            }
        }
    }

    private func toggle(_ sport: Sport) {
        withAnimation(.easeInOut(duration: 0.15)) {
            if expanded.contains(sport) { expanded.remove(sport) }
            else { expanded.insert(sport) }
        }
    }

    // MARK: Preferred sport

    private var preferredSportSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsSectionHeader("Preferred Sport", "star", iconColor: .white.opacity(0.6))
            Text("Its live score wins when several are live, and its next event shows in the menu bar when nothing is live.")
                .font(.caption2).foregroundStyle(.secondary)
            ForEach(Sport.allCases) { sport in
                RadioRow(
                    title: sport.title,
                    symbol: sport.menuBarSymbol,
                    isOn: settings.preferredSport == sport
                ) { settings.preferredSport = sport }
            }
        }
    }

    // MARK: Per-sport option bodies

    @ViewBuilder
    private func sportOptions(for sport: Sport) -> some View {
        switch sport {
        case .football: footballOptions
        case .formula1: formulaOptions
        case .mma: mmaOptions
        }
    }

    private var footballOptions: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Leagues to follow").font(.caption).foregroundStyle(.secondary)
            ForEach(FootballLeague.all) { league in
                CheckRow(
                    title: league.name,
                    isOn: settings.selectedFootballLeagues.contains(league.id)
                ) {
                    settings.toggleFootballLeague(league.id)
                    Task { await store.refresh(sport: .football) }
                }
            }
        }
    }

    private var formulaOptions: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Favourite driver").font(.caption).foregroundStyle(.secondary)
            Text("Pick a driver to see their live position highlighted during sessions.")
                .font(.caption2).foregroundStyle(.secondary)
            let drivers = availableDrivers
            if drivers.isEmpty {
                Text("Driver list appears once an F1 session has data.")
                    .font(.caption2).foregroundStyle(.secondary)
            } else {
                Picker("Favourite driver", selection: driverBinding) {
                    Text("None").tag("")
                    ForEach(drivers) { driver in
                        Text(driver.name).tag(driver.id)
                    }
                }
                .labelsHidden()
            }
        }
    }

    private var mmaOptions: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("UFC cards and fight nights are shown automatically. More MMA options coming soon.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var availableDrivers: [Competitor] {
        var seen = Set<String>()
        var result: [Competitor] = []
        for event in store.events(for: .formula1) {
            for c in event.competitors where !seen.contains(c.id) {
                seen.insert(c.id)
                result.append(c)
            }
        }
        return result.sorted { $0.name < $1.name }
    }

    private var driverBinding: Binding<String> {
        Binding(
            get: { settings.favoriteDriverID },
            set: { newID in
                settings.favoriteDriverID = newID
                settings.favoriteDriverName = availableDrivers.first { $0.id == newID }?.name ?? ""
            }
        )
    }
}

// MARK: - Reusable rows

/// Section heading, optionally with a leading icon.
struct SettingsSectionHeader: View {
    let title: String
    let symbol: String?
    let iconColor: Color
    init(_ title: String, _ symbol: String? = nil, iconColor: Color = .accentColor) {
        self.title = title
        self.symbol = symbol
        self.iconColor = iconColor
    }
    var body: some View {
        HStack(spacing: 5) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.caption2)
                    .foregroundStyle(iconColor)
            }
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .tracking(0.4)
        }
    }
}

/// A radio-style option row (optionally with a leading symbol).
private struct RadioRow: View {
    let title: String
    var symbol: String? = nil
    let isOn: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: isOn ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isOn ? Color.accentColor : .secondary)
                if let symbol {
                    Image(systemName: symbol).frame(width: 18)
                }
                Text(title).font(.system(size: 13))
                Spacer()
            }
        }
        .buttonStyle(.plain)
    }
}

/// A checkbox-style option row (optionally with a leading symbol).
private struct CheckRow: View {
    let title: String
    var symbol: String? = nil
    let isOn: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isOn ? Color.accentColor : .secondary)
                if let symbol {
                    Image(systemName: symbol).frame(width: 18)
                }
                Text(title).font(.system(size: 13))
                Spacer()
            }
        }
        .buttonStyle(.plain)
    }
}

/// A collapsible per-sport section with a header row and disclosed content.
private struct SportDisclosure<Content: View>: View {
    let sport: Sport
    let isExpanded: Bool
    let onToggle: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: onToggle) {
                HStack(spacing: 8) {
                    Image(systemName: sport.menuBarSymbol).frame(width: 20)
                    Text(sport.title).font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                content()
                    .padding(.leading, 4)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.vertical, 8)
    }
}
