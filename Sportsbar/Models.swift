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
    /// Symbol used in the in-popover tab bar.
    var symbol: String {
        switch self {
        case .football: return "soccerball"
        case .formula1: return "flag.checkered"
        case .mma: return "figure.boxing"
        }
    }

    /// Symbol shown in the macOS menu bar for this sport.
    var menuBarSymbol: String {
        switch self {
        case .football: return "soccerball.inverse"
        case .formula1: return "steeringwheel.and.hands"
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

// MARK: - F1 driver status

/// On-track status of an F1 driver during a live session, derived from ESPN's
/// competitor `status.type.name` (e.g. STATUS_RACING / STATUS_IN_PIT / ...).
enum F1Status: String, Codable {
    case racing
    case pit        // in the pits
    case out        // retired / DNF / crashed out
    case finished   // classified
    case scheduled  // not started

    /// Short badge shown next to the position (nil = nothing to badge).
    var badge: String? {
        switch self {
        case .pit: return "PIT"
        case .out: return "OUT"
        case .racing, .finished, .scheduled: return nil
        }
    }

    init(espnStatusName: String?) {
        switch (espnStatusName ?? "").uppercased() {
        case let s where s.contains("PIT"): self = .pit
        case let s where s.contains("RETIR"), let s where s.contains("DNF"),
             let s where s.contains("OUT"), let s where s.contains("DNS"),
             let s where s.contains("WITHDRAW"): self = .out
        case let s where s.contains("CLASSIFIED"), let s where s.contains("FINAL"): self = .finished
        case let s where s.contains("RACING"), let s where s.contains("IN_PROGRESS"): self = .racing
        default: self = .racing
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
    var order: Int?         // finishing / grid / running position (F1)
    var isWinner: Bool
    var isHome: Bool
    var logoURL: String?

    // F1-specific live detail (nil for other sports / when unavailable).
    var f1Status: F1Status? = nil
    var carNumber: String? = nil
    var team: String? = nil        // constructor, e.g. "Ferrari"
    var teamColorHex: String? = nil // e.g. "DC0000"
    var gap: String? = nil          // gap to leader / ahead, e.g. "+4.2s"
    var lapsCompleted: Int? = nil
    var pitsTaken: Int? = nil

    /// A 3-letter F1 driver code (VER, HAM…), derived from the last name.
    /// Falls back to the first three letters of the display name.
    var driverCode: String {
        // shortName is often "L. Hamilton" or already "HAM"; prefer the surname.
        let surname = name.split(separator: " ").last.map(String.init) ?? name
        let letters = surname.uppercased().filter { $0.isLetter }
        return String(letters.prefix(3))
    }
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

    /// Country flag emoji (e.g. F1 Grand Prix host country), if known.
    var flag: String?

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

    /// F1 drivers sorted by running position.
    var driversByPosition: [Competitor] {
        competitors.filter { $0.order != nil }.sorted { ($0.order ?? 99) < ($1.order ?? 99) }
    }

    /// The 3-driver window for the compact F1 view: the focus driver plus the
    /// one directly above and below. Falls back to the top 3 if no favourite is
    /// in the field. `favoriteID` empty → top 3.
    func f1FocusWindow(favoriteID: String) -> [Competitor] {
        let ordered = driversByPosition
        guard !ordered.isEmpty else { return [] }
        if let idx = ordered.firstIndex(where: { $0.id == favoriteID }) {
            let lower = max(0, idx - 1)
            let upper = min(ordered.count - 1, idx + 1)
            return Array(ordered[lower...upper])
        }
        return Array(ordered.prefix(3))
    }

    /// A short, human countdown to the event for the menu bar, e.g.
    /// `7d`, `18h`, `1h25m`. Returns nil if the date is unknown or in the past.
    var countdownLabel: String? {
        guard date != .distantFuture else { return nil }
        let seconds = date.timeIntervalSinceNow
        guard seconds > 0 else { return nil }
        return SportsEvent.formatCountdown(seconds)
    }

    /// Formats a positive interval into a compact, human-readable countdown:
    /// - ≥ 1 day  → whole days, rounded up ("7d")
    /// - 2h–24h   → whole hours ("18h")
    /// - < 2h     → hours + minutes ("1h25m"), or minutes only ("42m")
    static func formatCountdown(_ seconds: TimeInterval) -> String {
        let totalMinutes = Int(seconds / 60)
        let days = seconds / 86_400
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        if seconds >= 86_400 {
            // Round up so "6 days 3 hours" reads as "7d", matching how people count.
            return "\(Int(ceil(days)))d"
        }
        if seconds >= 7_200 {           // 2 hours or more (but under a day)
            return "\(hours)h"
        }
        if hours >= 1 {                 // under 2 hours: show hours + minutes
            return "\(hours)h\(minutes)m"
        }
        return "\(max(minutes, 1))m"    // under an hour: minutes (never "0m")
    }
}
