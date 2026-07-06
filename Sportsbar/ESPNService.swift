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
    private let isoFormatter: ISO8601DateFormatter

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        self.isoFormatter = f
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
        let leagueName = board.leagues?.first?.name ?? endpoint.displayName

        return (board.events ?? []).compactMap { raw in
            normalise(raw, sport: sport, leagueName: leagueName)
        }
    }

    // MARK: - Normalisation

    private func normalise(_ raw: ESPNEvent, sport: Sport, leagueName: String) -> SportsEvent? {
        guard let comp = raw.competitions?.first else { return nil }

        let statusType = comp.status?.type
        let state = EventState(espnState: statusType?.state ?? "pre")
        let date = isoFormatter.date(from: comp.date ?? raw.date ?? "") ?? Date.distantFuture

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
                return Competitor(
                    id: c.id ?? athlete?.id ?? UUID().uuidString,
                    name: athlete?.displayName ?? "—",
                    shortName: athlete?.shortName ?? athlete?.displayName ?? "—",
                    score: c.score,
                    order: c.order,
                    isWinner: c.winner ?? false,
                    isHome: isHome,
                    logoURL: athlete?.headshot?.href ?? athlete?.flag?.href
                )
            }
        }

        // Status detail: prefer live clock, then human-readable detail.
        let statusDetail = liveStatusDetail(sport: sport, state: state, status: comp.status)

        var venue: String? = comp.venue?.fullName
        if let city = comp.venue?.address?.city {
            venue = comp.venue?.fullName.map { "\($0), \(city)" } ?? city
        }

        return SportsEvent(
            id: raw.id,
            sport: sport,
            name: raw.name ?? raw.shortName ?? "Event",
            shortName: raw.shortName ?? raw.name ?? "Event",
            league: leagueName,
            date: date,
            state: state,
            statusDetail: statusDetail,
            venue: venue,
            competitors: competitors,
            note: comp.type?.text ?? comp.type?.abbreviation
        )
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
