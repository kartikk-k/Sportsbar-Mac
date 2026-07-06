import Foundation
import SwiftUI
import Combine

// MARK: - Menu bar display mode

/// What the app renders in the macOS menu bar itself.
enum MenuBarDisplay: String, CaseIterable, Identifiable, Codable {
    case iconOnly
    case nextEvent
    case liveScore

    var id: String { rawValue }

    var label: String {
        switch self {
        case .iconOnly: return "Icon only"
        case .nextEvent: return "Icon + next event"
        case .liveScore: return "Icon + live score (when live)"
        }
    }
}

// MARK: - Football leagues

/// The football competitions the user can follow, all ESPN soccer slugs.
struct FootballLeague: Identifiable, Hashable {
    let id: String
    let name: String

    static let all: [FootballLeague] = [
        .init(id: "eng.1", name: "Premier League"),
        .init(id: "esp.1", name: "LaLiga"),
        .init(id: "ger.1", name: "Bundesliga"),
        .init(id: "ita.1", name: "Serie A"),
        .init(id: "fra.1", name: "Ligue 1"),
        .init(id: "uefa.champions", name: "Champions League"),
        .init(id: "uefa.europa", name: "Europa League"),
        .init(id: "usa.1", name: "MLS"),
        .init(id: "fifa.world", name: "FIFA World Cup"),
        .init(id: "fifa.friendly", name: "Int'l Friendlies"),
    ]

    static let defaultSelection: Set<String> = ["eng.1", "esp.1", "uefa.champions"]
}

// MARK: - Settings store

/// App-wide user preferences, persisted to UserDefaults.
@MainActor
final class AppSettings: ObservableObject {
    @AppStorage("menuBarDisplay") private var menuBarDisplayRaw = MenuBarDisplay.iconOnly.rawValue
    @AppStorage("selectedFootballLeagues") private var selectedFootballLeaguesRaw = ""
    @AppStorage("favoriteDriverID") var favoriteDriverID = ""
    @AppStorage("favoriteDriverName") var favoriteDriverName = ""
    @AppStorage("lastSport") private var lastSportRaw = Sport.football.rawValue

    var menuBarDisplay: MenuBarDisplay {
        get { MenuBarDisplay(rawValue: menuBarDisplayRaw) ?? .iconOnly }
        set { menuBarDisplayRaw = newValue.rawValue; objectWillChange.send() }
    }

    var lastSport: Sport {
        get { Sport(rawValue: lastSportRaw) ?? .football }
        set { lastSportRaw = newValue.rawValue; objectWillChange.send() }
    }

    var selectedFootballLeagues: Set<String> {
        get {
            if selectedFootballLeaguesRaw.isEmpty { return FootballLeague.defaultSelection }
            return Set(selectedFootballLeaguesRaw.split(separator: ",").map(String.init))
        }
        set {
            selectedFootballLeaguesRaw = newValue.sorted().joined(separator: ",")
            objectWillChange.send()
        }
    }

    func toggleFootballLeague(_ id: String) {
        var current = selectedFootballLeagues
        if current.contains(id) { current.remove(id) } else { current.insert(id) }
        // Never allow an empty selection — keep at least one league.
        if current.isEmpty { current = [id] }
        selectedFootballLeagues = current
    }

    /// Build the ESPN endpoints to fetch for a given sport.
    func endpoints(for sport: Sport) -> [LeagueEndpoint] {
        switch sport {
        case .football:
            let selected = selectedFootballLeagues
            return FootballLeague.all
                .filter { selected.contains($0.id) }
                .map { LeagueEndpoint(id: $0.id, sportPath: "soccer", displayName: $0.name) }
        case .formula1:
            return [LeagueEndpoint(id: "f1", sportPath: "racing", displayName: "Formula 1")]
        case .mma:
            return [LeagueEndpoint(id: "ufc", sportPath: "mma", displayName: "UFC")]
        }
    }
}
