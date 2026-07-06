import Foundation

/// DEV-ONLY. Generates fake *live* events for selected sports so we can see how
/// each sport renders live scores/positions/rounds while nothing real is on.
/// Data mutates on each `tick()` (wired to a 30s timer in `SportsStore`).
///
/// Remove this file (and its call sites) once real live data is routinely
/// available for testing.
struct LiveSimulator {
    /// A monotonically increasing counter driven by the caller, used to evolve
    /// scores deterministically without needing Date/random (both unavailable
    /// in some contexts and awkward to reproduce).
    var tick: Int = 0

    func liveEvents(for sports: Set<Sport>) -> [Sport: SportsEvent] {
        var result: [Sport: SportsEvent] = [:]
        for sport in sports {
            switch sport {
            case .football: result[sport] = football()
            case .formula1: result[sport] = formula1()
            case .mma: result[sport] = mma()
            }
        }
        return result
    }

    // MARK: - Football: evolving score + match clock

    private func football() -> SportsEvent {
        // Goals accrue slowly as the tick advances.
        let homeGoals = (tick / 3) % 4
        let awayGoals = (tick / 5) % 3
        let minute = min(90, 12 + tick * 2)

        let home = Competitor(
            id: "sim-fb-home", name: "Arsenal", shortName: "ARS",
            score: "\(homeGoals)", order: nil, isWinner: false, isHome: true,
            logoURL: "https://a.espncdn.com/i/teamlogos/soccer/500/359.png"
        )
        let away = Competitor(
            id: "sim-fb-away", name: "Chelsea", shortName: "CHE",
            score: "\(awayGoals)", order: nil, isWinner: false, isHome: false,
            logoURL: "https://a.espncdn.com/i/teamlogos/soccer/500/363.png"
        )
        return SportsEvent(
            id: "sim-football", sport: .football,
            name: "Arsenal vs Chelsea", shortName: "ARS vs CHE",
            league: "SIMULATED · Premier League",
            date: Date(), state: .live,
            statusDetail: "LIVE · \(minute)'",
            venue: "Emirates Stadium", competitors: [home, away],
            note: nil, flag: nil
        )
    }

    // MARK: - Formula 1: shuffling driver order

    private func formula1() -> SportsEvent {
        // A small grid whose order rotates each tick so positions change.
        // (id, name, car#, team, teamColor)
        let base: [(String, String, String, String, String)] = [
            ("sim-f1-ver", "Verstappen", "1", "Red Bull", "3671C6"),
            ("sim-f1-nor", "Norris", "4", "McLaren", "FF8000"),
            ("sim-f1-lec", "Leclerc", "16", "Ferrari", "DC0000"),
            ("sim-f1-ham", "Hamilton", "44", "Ferrari", "DC0000"),
            ("sim-f1-rus", "Russell", "63", "Mercedes", "00D2BE"),
            ("sim-f1-pia", "Piastri", "81", "McLaren", "FF8000"),
        ]
        let shift = tick % base.count
        let ordered = Array(base[shift...] + base[..<shift])
        let lap = min(57, 5 + tick)

        let drivers = ordered.enumerated().map { idx, d -> Competitor in
            let pos = idx + 1
            // Rotate a driver through the pits / out to exercise the badges.
            let status: F1Status
            if (tick + idx) % 11 == 0 { status = .pit }
            else if (tick + idx) % 17 == 0 { status = .out }
            else { status = .racing }

            // Fake a cumulative gap to the leader.
            let gap: String? = pos == 1
                ? "Leader"
                : String(format: "+%.1fs", Double(pos - 1) * 2.3 + Double((tick + idx) % 5) * 0.4)

            return Competitor(
                id: d.0, name: d.1, shortName: String(d.1.prefix(3)).uppercased(),
                score: nil, order: pos, isWinner: false, isHome: idx == 0,
                logoURL: nil,
                f1Status: status,
                carNumber: d.2,
                team: d.3,
                teamColorHex: d.4,
                gap: gap,
                lapsCompleted: max(0, lap - (idx == 0 ? 0 : 1)),
                pitsTaken: (tick + idx) / 20
            )
        }
        return SportsEvent(
            id: "sim-formula1", sport: .formula1,
            name: "Belgian Grand Prix", shortName: "Belgian GP",
            league: "SIMULATED · Formula 1",
            date: Date(), state: .live,
            statusDetail: "LIVE · Lap \(lap)/57",
            venue: "Spa-Francorchamps", competitors: drivers,
            note: "Race", flag: "🇧🇪"
        )
    }

    // MARK: - MMA: round + fighters

    private func mma() -> SportsEvent {
        let round = min(5, 1 + (tick / 4))
        let secondsIntoRound = (tick * 7) % 300
        let clock = String(format: "%d:%02d", (300 - secondsIntoRound) / 60, (300 - secondsIntoRound) % 60)

        let a = Competitor(
            id: "sim-mma-a", name: "Conor McGregor", shortName: "McGregor",
            score: nil, order: nil, isWinner: false, isHome: true,
            logoURL: "https://a.espncdn.com/i/teamlogos/countries/500/irl.png"  // Ireland
        )
        let b = Competitor(
            id: "sim-mma-b", name: "Max Holloway", shortName: "Holloway",
            score: nil, order: nil, isWinner: false, isHome: false,
            logoURL: "https://a.espncdn.com/i/teamlogos/countries/500/usa.png"  // USA
        )
        return SportsEvent(
            id: "sim-mma", sport: .mma,
            name: "McGregor vs Holloway 2", shortName: "McGregor vs Holloway",
            league: "SIMULATED · UFC",
            date: Date(), state: .live,
            statusDetail: "LIVE · R\(round) \(clock)",
            venue: nil, competitors: [a, b],
            note: "Lightweight · Round \(round)/5", flag: nil
        )
    }
}
