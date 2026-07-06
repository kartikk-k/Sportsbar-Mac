import Foundation

// MARK: - Sport

/// The sports the app tracks. Each maps to an ESPN scoreboard path.
enum Sport: String, CaseIterable, Identifiable, Codable {
    case football
    case formula1
    case mma

    var id: String { rawValue }

    var title: String {
        switch self {
        case .football: return "Football"
        case .formula1: return "Formula 1"
        case .mma: return "MMA"
        }
    }

    /// SF Symbol used in the tab bar.
    var symbol: String {
        switch self {
        case .football: return "soccerball"
        case .formula1: return "flag.checkered"
        case .mma: return "figure.boxing"
        }
    }

    /// Short emoji used for compact menu bar text.
    var emoji: String {
        switch self {
        case .football: return "⚽️"
        case .formula1: return "🏎️"
        case .mma: return "🥊"
        }
    }
}

// MARK: - Live status

/// Normalised lifecycle state of an event, derived from ESPN's `status.type.state`.
enum EventState: String, Codable {
    case pre    // scheduled / upcoming
    case live   // in progress
    case post   // finished

    init(espnState: String) {
        switch espnState.lowercased() {
        case "in": self = .live
        case "post": self = .post
        default: self = .pre
        }
    }
}

// MARK: - Competitor

/// One side of an event: a football team, an F1 driver, or an MMA fighter.
struct Competitor: Identifiable, Codable, Hashable {
    var id: String
    var name: String        // display name (team / driver / fighter)
    var shortName: String
    var score: String?      // football goals; nil for others
    var order: Int?         // finishing / grid position (F1)
    var isWinner: Bool
    var isHome: Bool
    var logoURL: String?
}

// MARK: - Event

/// A single normalised sports event, sport-agnostic at the UI layer.
struct SportsEvent: Identifiable, Codable, Hashable {
    var id: String
    var sport: Sport
    var name: String          // full name, e.g. "Arsenal at Chelsea"
    var shortName: String
    var league: String        // e.g. "English Premier League", "UFC"
    var date: Date
    var state: EventState
    var statusDetail: String  // e.g. "45' +2", "Final", "Fri, Aug 21 at 3:00 PM"
    var venue: String?
    var competitors: [Competitor]

    /// Sub-label describing the event context (weight class, session type…).
    var note: String?

    var isLive: Bool { state == .live }

    /// The two headline competitors, if this is a head-to-head event.
    var homeCompetitor: Competitor? {
        competitors.first(where: { $0.isHome }) ?? competitors.first
    }
    var awayCompetitor: Competitor? {
        competitors.first(where: { !$0.isHome }) ?? (competitors.count > 1 ? competitors[1] : nil)
    }

    /// A compact "Home 1 - 2 Away" style score string for football.
    var compactScore: String? {
        guard let h = homeCompetitor, let a = awayCompetitor,
              let hs = h.score, let as_ = a.score else { return nil }
        return "\(h.shortName) \(hs)–\(as_) \(a.shortName)"
    }
}
