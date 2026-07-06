import Foundation

// MARK: - ESPN raw JSON models
//
// These mirror the (undocumented) `site.api.espn.com` scoreboard shape.
// Everything is optional/defensive because the API is unofficial and can
// change or omit fields without notice.

private struct ESPNScoreboard: Decodable {
    let leagues: [ESPNLeague]?
    let events: [ESPNEvent]?
}

private struct ESPNLeague: Decodable {
    let name: String?
    let abbreviation: String?
    let calendar: [ESPNCalendarEntry]?
}

/// A calendar entry. ESPN returns these either as plain date strings (football)
/// or as rich objects with a label and dates (F1, MMA). We only keep the rich
/// form; string entries decode to an empty entry we later ignore.
private struct ESPNCalendarEntry: Decodable {
    let label: String?
    let startDate: String?
    let endDate: String?
    let eventRef: String?

    private enum CodingKeys: String, CodingKey {
        case label, startDate, endDate, event
    }
    private enum EventKeys: String, CodingKey { case ref = "$ref" }

    init(from decoder: Decoder) throws {
        // String-form entries: swallow gracefully.
        if let single = try? decoder.singleValueContainer(),
           let _ = try? single.decode(String.self) {
            label = nil; startDate = nil; endDate = nil; eventRef = nil
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = try c.decodeIfPresent(String.self, forKey: .label)
        startDate = try c.decodeIfPresent(String.self, forKey: .startDate)
        endDate = try c.decodeIfPresent(String.self, forKey: .endDate)
        if let ev = try? c.nestedContainer(keyedBy: EventKeys.self, forKey: .event) {
            eventRef = try? ev.decode(String.self, forKey: .ref)
        } else {
            eventRef = nil
        }
    }
}

private struct ESPNEvent: Decodable {
    let id: String
    let name: String?
    let shortName: String?
    let date: String?
    let competitions: [ESPNCompetition]?
}

private struct ESPNCompetition: Decodable {
    let id: String?
    let date: String?
    let venue: ESPNVenue?
    let status: ESPNStatus?
    let competitors: [ESPNCompetitor]?
    let type: ESPNCompetitionType?
    let notes: [ESPNNote]?
}

private struct ESPNCompetitionType: Decodable {
    let abbreviation: String?   // F1 session (Race/Qual), MMA weight class
    let text: String?
}

private struct ESPNNote: Decodable {
    let headline: String?
}

private struct ESPNVenue: Decodable {
    let fullName: String?
    let address: ESPNAddress?
}

private struct ESPNAddress: Decodable {
    let city: String?
    let country: String?
}

private struct ESPNStatus: Decodable {
    let displayClock: String?
    let type: ESPNStatusType?
}

private struct ESPNStatusType: Decodable {
    let name: String?           // e.g. STATUS_CLASSIFIED / STATUS_IN_PIT
    let state: String?         // pre / in / post
    let completed: Bool?
    let description: String?    // "Scheduled", "In Progress", "Final"
    let detail: String?         // "Fri, August 21st at 3:00 PM EDT"
    let shortDetail: String?
}

private struct ESPNCompetitor: Decodable {
    let id: String?
    let homeAway: String?
    let winner: Bool?
    let score: String?
    let order: Int?
    let team: ESPNTeam?
    let athlete: ESPNAthlete?
    // F1 live extras (present on the scoreboard during a session).
    let status: ESPNCompetitorStatus?
    let vehicle: ESPNVehicle?
    let statistics: [ESPNStatCategory]?
}

private struct ESPNCompetitorStatus: Decodable {
    let type: ESPNStatusType?
}

private struct ESPNVehicle: Decodable {
    let number: String?
    let manufacturer: String?
    let teamColor: String?
}

/// A statistics category (e.g. "general") holding individual stat entries.
private struct ESPNStatCategory: Decodable {
    let stats: [ESPNStat]?
}

private struct ESPNStat: Decodable {
    let name: String?
    let abbreviation: String?
    let value: Double?
    let displayValue: String?
}

private struct ESPNTeam: Decodable {
    let id: String?
    let displayName: String?
    let shortDisplayName: String?
    let abbreviation: String?
    let logo: String?
}

private struct ESPNAthlete: Decodable {
    let id: String?
    let displayName: String?
    let shortName: String?
    let flag: ESPNFlag?
    let headshot: ESPNHeadshot?
}

private struct ESPNFlag: Decodable { let href: String? }
private struct ESPNHeadshot: Decodable { let href: String? }

// MARK: - Service

enum ESPNError: Error, LocalizedError {
    case badResponse(Int)
    case network(Error)

    var errorDescription: String? {
        switch self {
        case .badResponse(let code): return "Server returned status \(code)."
        case .network(let e): return e.localizedDescription
        }
    }
}

/// A league within a sport that we fetch (football has many; F1/MMA have one).
struct LeagueEndpoint: Identifiable, Hashable {
    let id: String        // ESPN slug, e.g. "eng.1"
    let sportPath: String // ESPN sport path, e.g. "soccer"
    let displayName: String

    var url: URL {
        URL(string: "https://site.api.espn.com/apis/site/v2/sports/\(sportPath)/\(id)/scoreboard")!
    }
}

/// Fetches and normalises ESPN scoreboard data.
struct ESPNService {
    private let session: URLSession

    /// ESPN returns timestamps like `2026-07-11T21:00Z` — no seconds — which the
    /// standard `.withInternetDateTime` parser rejects. We try a couple of
    /// explicit formats so dates always parse.
    private static let dateFormatters: [DateFormatter] = {
        let patterns = ["yyyy-MM-dd'T'HH:mmXXXXX", "yyyy-MM-dd'T'HH:mm:ssXXXXX"]
        return patterns.map { pattern in
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "UTC")
            f.dateFormat = pattern
            return f
        }
    }()

    private func parseDate(_ string: String?) -> Date? {
        guard let string, !string.isEmpty else { return nil }
        for formatter in Self.dateFormatters {
            if let date = formatter.date(from: string) { return date }
        }
        return nil
    }

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    /// Fetch and merge events for a set of league endpoints belonging to one sport.
    func fetchEvents(for sport: Sport, endpoints: [LeagueEndpoint]) async -> (events: [SportsEvent], error: String?) {
        var all: [SportsEvent] = []
        var lastError: String?

        await withTaskGroup(of: Result<[SportsEvent], Error>.self) { group in
            for endpoint in endpoints {
                group.addTask {
                    do {
                        let events = try await fetchOne(sport: sport, endpoint: endpoint)
                        return .success(events)
                    } catch {
                        return .failure(error)
                    }
                }
            }
            for await result in group {
                switch result {
                case .success(let events): all.append(contentsOf: events)
                case .failure(let error): lastError = error.localizedDescription
                }
            }
        }

        // Dedupe by id (in case leagues overlap), keep the newest state.
        var byID: [String: SportsEvent] = [:]
        for e in all { byID[e.id] = e }
        let merged = byID.values.sorted(by: eventSort)

        // Only surface an error if we got nothing at all.
        return (merged, all.isEmpty ? lastError : nil)
    }

    private func fetchOne(sport: Sport, endpoint: LeagueEndpoint) async throws -> [SportsEvent] {
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(from: endpoint.url)
        } catch {
            throw ESPNError.network(error)
        }
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw ESPNError.badResponse(http.statusCode)
        }

        let board = try JSONDecoder().decode(ESPNScoreboard.self, from: data)
        let league = board.leagues?.first
        let leagueName = league?.name ?? endpoint.displayName

        var events = (board.events ?? []).compactMap { raw in
            normalise(raw, sport: sport, leagueName: leagueName)
        }

        // The scoreboard often returns only the current/last event. For sports
        // whose calendar lists named future events (F1 races, MMA cards), fold
        // those in so the "next event" is available even in a quiet week.
        if sport == .formula1 || sport == .mma {
            events += upcomingFromCalendar(
                league?.calendar ?? [],
                sport: sport,
                leagueName: leagueName,
                existing: events
            )
        }
        return events
    }

    /// Build lightweight scheduled events from calendar entries that lie in the
    /// future and aren't already represented by a live scoreboard event.
    private func upcomingFromCalendar(
        _ calendar: [ESPNCalendarEntry],
        sport: Sport,
        leagueName: String,
        existing: [SportsEvent]
    ) -> [SportsEvent] {
        let now = Date()
        let existingNames = Set(existing.map { $0.name })

        return calendar.compactMap { entry -> SportsEvent? in
            guard let label = entry.label, !label.isEmpty,
                  let start = parseDate(entry.startDate), start > now,
                  !existingNames.contains(label) else { return nil }

            // Stable id derived from the event ref, else the label.
            let id = entry.eventRef?
                .components(separatedBy: "/events/").last?
                .components(separatedBy: "?").first ?? "cal-\(label)"

            return SportsEvent(
                id: id,
                sport: sport,
                name: label,
                shortName: label,
                league: leagueName,
                date: start,
                state: .pre,
                statusDetail: "Scheduled",
                venue: nil,
                competitors: [],
                note: nil,
                flag: sport == .formula1 ? CountryFlags.flag(forRaceName: label) : nil
            )
        }
    }

    // MARK: - Normalisation

    private func normalise(_ raw: ESPNEvent, sport: Sport, leagueName: String) -> SportsEvent? {
        guard let comp = raw.competitions?.first else { return nil }

        let statusType = comp.status?.type
        let state = EventState(espnState: statusType?.state ?? "pre")
        let date = parseDate(comp.date) ?? parseDate(raw.date) ?? Date.distantFuture

        let competitors: [Competitor] = (comp.competitors ?? []).map { c in
            let isHome = (c.homeAway ?? "home") == "home"
            if let team = c.team {
                return Competitor(
                    id: c.id ?? team.id ?? UUID().uuidString,
                    name: team.displayName ?? "—",
                    shortName: team.shortDisplayName ?? team.abbreviation ?? team.displayName ?? "—",
                    score: c.score,
                    order: c.order,
                    isWinner: c.winner ?? false,
                    isHome: isHome,
                    logoURL: team.logo
                )
            } else {
                let athlete = c.athlete
                // Extract F1 live detail from the statistics/status/vehicle blocks.
                let stats = flattenStats(c.statistics)
                let f1Status: F1Status? = sport == .formula1
                    ? F1Status(espnStatusName: c.status?.type?.name)
                    : nil
                // ESPN's `place` stat is the running position; fall back to order.
                let position = stats["place"].flatMap { Int($0.value ?? 0) }
                    ?? stats["P"].flatMap { Int($0.value ?? 0) }
                return Competitor(
                    id: c.id ?? athlete?.id ?? UUID().uuidString,
                    name: athlete?.displayName ?? "—",
                    shortName: athlete?.shortName ?? athlete?.displayName ?? "—",
                    score: c.score,
                    order: (position ?? 0) > 0 ? position : c.order,
                    isWinner: c.winner ?? false,
                    isHome: isHome,
                    logoURL: athlete?.headshot?.href ?? athlete?.flag?.href,
                    f1Status: f1Status,
                    carNumber: c.vehicle?.number,
                    team: c.vehicle?.manufacturer,
                    teamColorHex: c.vehicle?.teamColor,
                    gap: nil,
                    lapsCompleted: stats["lapsCompleted"].flatMap { Int($0.value ?? 0) },
                    pitsTaken: stats["pitsTaken"].flatMap { Int($0.value ?? 0) }
                )
            }
        }

        // Status detail: prefer live clock, then human-readable detail.
        let statusDetail = liveStatusDetail(sport: sport, state: state, status: comp.status)

        var venue: String? = comp.venue?.fullName
        if let city = comp.venue?.address?.city {
            venue = comp.venue?.fullName.map { "\($0), \(city)" } ?? city
        }

        let name = raw.name ?? raw.shortName ?? "Event"

        return SportsEvent(
            id: raw.id,
            sport: sport,
            name: name,
            shortName: raw.shortName ?? raw.name ?? "Event",
            league: leagueName,
            date: date,
            state: state,
            statusDetail: statusDetail,
            venue: venue,
            competitors: competitors,
            note: comp.type?.text ?? comp.type?.abbreviation,
            flag: sport == .formula1 ? CountryFlags.flag(forRaceName: name) : nil
        )
    }

    /// Flatten ESPN's statistics categories into a name/abbr → stat lookup.
    private func flattenStats(_ categories: [ESPNStatCategory]?) -> [String: ESPNStat] {
        var map: [String: ESPNStat] = [:]
        for cat in categories ?? [] {
            for stat in cat.stats ?? [] {
                if let n = stat.name { map[n] = stat }
                if let a = stat.abbreviation { map[a] = stat }
            }
        }
        return map
    }

    private func liveStatusDetail(sport: Sport, state: EventState, status: ESPNStatus?) -> String {
        let type = status?.type
        if state == .live {
            // Football exposes a running clock; use it when present.
            if let clock = status?.displayClock, !clock.isEmpty, clock != "0:00" {
                return "LIVE · \(clock)"
            }
            return type?.shortDetail ?? type?.description ?? "LIVE"
        }
        if state == .post {
            return type?.description ?? "Final"
        }
        return type?.detail ?? type?.shortDetail ?? type?.description ?? "Scheduled"
    }

    private func eventSort(_ a: SportsEvent, _ b: SportsEvent) -> Bool {
        // Live first, then soonest upcoming, then most recent finished.
        if a.isLive != b.isLive { return a.isLive }
        return a.date < b.date
    }
}
