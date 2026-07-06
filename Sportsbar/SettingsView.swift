import SwiftUI

/// In-popover settings: menu bar display mode, football leagues, F1 favourite driver.
struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var store: SportsStore

    /// The sport currently selected in the main view, so we can show
    /// contextual settings (e.g. F1 driver picker).
    let selectedSport: Sport

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                menuBarSection
                footballSection
                formulaSection
            }
            .padding(14)
        }
    }

    // MARK: Menu bar display

    private var menuBarSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Menu Bar", "menubar.rectangle")
            ForEach(MenuBarDisplay.allCases) { mode in
                Button {
                    settings.menuBarDisplay = mode
                } label: {
                    HStack {
                        Image(systemName: settings.menuBarDisplay == mode ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(settings.menuBarDisplay == mode ? Color.accentColor : .secondary)
                        Text(mode.label).font(.system(size: 13))
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            }
            Text("“Live score” only shows text while a match is in progress.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    // MARK: Football leagues

    private var footballSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Football Leagues", "soccerball")
            ForEach(FootballLeague.all) { league in
                Button {
                    settings.toggleFootballLeague(league.id)
                    Task { await store.refresh(sport: .football) }
                } label: {
                    HStack {
                        Image(systemName: settings.selectedFootballLeagues.contains(league.id) ? "checkmark.square.fill" : "square")
                            .foregroundStyle(settings.selectedFootballLeagues.contains(league.id) ? Color.accentColor : .secondary)
                        Text(league.name).font(.system(size: 13))
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: F1 favourite driver

    private var formulaSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Formula 1 Driver", "star")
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

    /// Drivers discovered from the current F1 event field.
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

    // MARK: Helpers

    private func sectionHeader(_ title: String, _ symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(.tint)
            Text(title).font(.subheadline.weight(.semibold))
        }
    }
}
