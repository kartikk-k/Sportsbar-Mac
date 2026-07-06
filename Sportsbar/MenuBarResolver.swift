import Foundation

/// A live football score rendered with club logos in the menu bar:
/// `[home logo] 1–2 [away logo]`.
struct FootballLogoScore {
    var homeLogoURL: String?
    var awayLogoURL: String?
    var scoreText: String       // "1–2"
}

/// A live F1 driver readout: team logo/colour + 3-letter code + position, e.g.
/// `[Red Bull logo] VER P1` (optionally with a PIT/OUT badge).
struct F1LiveDriver {
    var teamLogoURL: String?
    var teamColorHex: String?
    var code: String            // "VER"
    var position: Int
    var badge: String?          // "PIT" / "OUT" / nil
}

/// The resolved menu bar contents: which icon, what text (if any), and whether
/// the text is a live highlight (rendered in red).
struct MenuBarContent {
    var symbol: String          // SF Symbol for the icon
    var text: String?           // trailing text, or nil for icon-only
    var isLiveHighlight: Bool   // true → render text in red (a live marker)
    /// When set, the label renders club logos + score instead of `text`.
    var footballScore: FootballLogoScore? = nil
    /// When set, the label renders a team-colour swatch + driver code + position.
    var f1Driver: F1LiveDriver? = nil
}

/// The single, ordered decision pipeline for what the menu bar shows.
///
/// The menu bar is the product of several stacked conditions, not one rule.
/// Every filter lives here so precedence is explicit and easy to change.
///
///   Base mode (radio — `MenuBarDisplay`):
///     ├─ .iconOnly   → icon alone (but a live event can still show, see below)
///     └─ .nextEvent  → icon + countdown to the next event
///
///   Show live score (independent checkbox — `showLiveScore`):
///     • on  → while an event is live, show its score/position
///     • off → while an event is live, show "LIVE" in red instead
///     Either way, a live event always surfaces something; the toggle only
///     controls whether that something is the score or a plain red marker.
///
///   Which LIVE event wins (several live):
///     1. the preferred sport, if it's live
///     2. otherwise the soonest-started live event
///
///   Which UPCOMING event shows (nothing live, .nextEvent mode):
///     1. any event within the imminent window (≤24h), soonest first —
///        overrides the preferred sport (a match in 9h beats a race in 12d)
///     2. otherwise the preferred sport's next event
///     3. otherwise the soonest upcoming event across all sports
///
///   The icon always reflects the surfaced event's sport (falling back to the
///   preferred sport's icon when nothing is surfaced).
struct MenuBarResolver {
    let display: MenuBarDisplay
    let showLiveScore: Bool
    let preferredSport: Sport
    let favoriteDriverID: String

    /// Neutral icon shown in icon-only mode when nothing is live.
    static let neutralSymbol = "sportscourt.fill"

    func resolve(using store: SportsStore) -> MenuBarContent {
        // A live event is always worth surfacing, regardless of base mode.
        if let live = store.headlineLiveEvent(preferring: preferredSport) {
            if showLiveScore {
                // Football → club logos + score.
                if live.sport == .football, let logoScore = footballLogoScore(live) {
                    return MenuBarContent(
                        symbol: live.sport.menuBarSymbol, text: nil,
                        isLiveHighlight: false, footballScore: logoScore
                    )
                }
                // F1 → team colour + driver code + position.
                if live.sport == .formula1, let driver = f1LiveDriver(live) {
                    return MenuBarContent(
                        symbol: live.sport.menuBarSymbol, text: nil,
                        isLiveHighlight: false, f1Driver: driver
                    )
                }
            }
            // Show the score/label when the toggle is on AND one exists;
            // otherwise fall back to a red "LIVE" marker.
            let score = showLiveScore ? liveScoreText(live) : nil
            return MenuBarContent(
                symbol: live.sport.menuBarSymbol,
                text: score ?? "LIVE",
                isLiveHighlight: score == nil
            )
        }

        // Icon-only mode with nothing live: show the neutral app icon.
        if display == .iconOnly {
            return MenuBarContent(
                symbol: Self.neutralSymbol,
                text: nil,
                isLiveHighlight: false
            )
        }

        // Next-event mode but no upcoming event to show: preferred sport's icon.
        guard let upcoming = store.headlineUpcomingEvent(preferring: preferredSport) else {
            return MenuBarContent(
                symbol: preferredSport.menuBarSymbol,
                text: nil,
                isLiveHighlight: false
            )
        }

        return MenuBarContent(
            symbol: upcoming.sport.menuBarSymbol,
            text: upcomingText(upcoming),
            isLiveHighlight: false
        )
    }

    // MARK: - Text builders

    /// Build the logo+score payload for a live football match.
    private func footballLogoScore(_ event: SportsEvent) -> FootballLogoScore? {
        guard let home = event.homeCompetitor, let away = event.awayCompetitor,
              let hs = home.score, let as_ = away.score else { return nil }
        return FootballLogoScore(
            homeLogoURL: home.logoURL,
            awayLogoURL: away.logoURL,
            scoreText: "\(hs)–\(as_)"
        )
    }

    /// The F1 driver to surface: favourite if set, else the current leader.
    private func f1FocusDriver(_ event: SportsEvent) -> Competitor? {
        event.competitors.first(where: { $0.id == favoriteDriverID })
            ?? event.competitors.min(by: { ($0.order ?? 99) < ($1.order ?? 99) })
    }

    /// Build the F1 driver payload (team logo/colour + code + position + badge).
    private func f1LiveDriver(_ event: SportsEvent) -> F1LiveDriver? {
        guard let d = f1FocusDriver(event), let order = d.order else { return nil }
        return F1LiveDriver(
            teamLogoURL: F1TeamLogos.logoURL(forTeam: d.team),
            teamColorHex: d.teamColorHex,
            code: d.driverCode,
            position: order,
            badge: d.f1Status?.badge
        )
    }

    /// Score / position string for a live event, or nil if none is available
    /// (in which case the caller shows a plain "LIVE" marker).
    private func liveScoreText(_ event: SportsEvent) -> String? {
        switch event.sport {
        case .football:
            return event.compactScore
        case .formula1:
            guard let d = f1FocusDriver(event), let order = d.order else { return nil }
            var text = "\(d.driverCode) P\(order)"
            if let badge = d.f1Status?.badge { text += " \(badge)" }
            return text
        case .mma:
            return mmaText(event)
        }
    }

    /// MMA menu bar text: "McGregor v Holloway · R2" (fighters + round).
    private func mmaText(_ event: SportsEvent) -> String? {
        let fighters = event.competitors.prefix(2).map { $0.shortName }
        guard fighters.count == 2 else { return event.statusDetail }
        let bout = "\(fighters[0]) v \(fighters[1])"
        // Pull a compact round marker from the status detail if present.
        if let round = event.statusDetail.range(of: #"R\d"#, options: .regularExpression) {
            return "\(bout) · \(event.statusDetail[round])"
        }
        return bout
    }

    /// Countdown label for an upcoming event, prefixed with a flag when known
    /// (F1). The sport is already conveyed by the icon, so no emoji here.
    private func upcomingText(_ event: SportsEvent) -> String? {
        let countdown = event.countdownLabel
        if let flag = event.flag {
            if let countdown { return "\(flag) \(countdown)" }
            return flag
        }
        return countdown
    }
}
