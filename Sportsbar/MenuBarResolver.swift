import Foundation

/// The resolved menu bar contents: which icon, what text (if any), and whether
/// the text is a live highlight (rendered in red).
struct MenuBarContent {
    var symbol: String          // SF Symbol for the icon
    var text: String?           // trailing text, or nil for icon-only
    var isLiveHighlight: Bool   // true → render text in red (a live marker)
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
            // Show the score when the toggle is on AND a score/position exists;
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

    /// Score / position string for a live event, or nil if none is available
    /// (in which case the caller shows a plain "LIVE" marker).
    private func liveScoreText(_ event: SportsEvent) -> String? {
        switch event.sport {
        case .football:
            return event.compactScore
        case .formula1:
            // Prefer the favourite driver; fall back to the current leader.
            let driver = event.competitors.first(where: { $0.id == favoriteDriverID })
                ?? event.competitors.min(by: { ($0.order ?? 99) < ($1.order ?? 99) })
            guard let driver, let order = driver.order else { return nil }
            var text = "P\(order)"
            if let badge = driver.f1Status?.badge { text += " \(badge)" }  // e.g. "P3 PIT"
            return text
        case .mma:
            return nil
        }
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
