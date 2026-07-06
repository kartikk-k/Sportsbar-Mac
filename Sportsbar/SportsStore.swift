import Foundation
import SwiftUI
import Combine

/// Central data store: fetches events per sport, caches them, and refreshes
/// on a timer. Drives both the popover UI and the menu bar label.
@MainActor
final class SportsStore: ObservableObject {
    @Published var eventsBySport: [Sport: [SportsEvent]] = [:]
    @Published var loadingSports: Set<Sport> = []
    @Published var errorsBySport: [Sport: String] = [:]
    @Published var lastUpdated: Date?

    private let service = ESPNService()
    private let settings: AppSettings
    private var refreshTask: Task<Void, Never>?

    // DEV: simulated-live support.
    @Published private var simulatedTick = 0
    private var simulationTask: Task<Void, Never>?

    /// Poll at the user's live interval when something is live, else the fixed
    /// idle interval.
    private var refreshInterval: TimeInterval {
        hasLiveEvents
            ? settings.liveRefreshSeconds
            : AppSettings.idleRefreshSeconds
    }

    var hasLiveEvents: Bool {
        Sport.allCases.contains { !liveEvents(for: $0).isEmpty }
    }

    init(settings: AppSettings) {
        self.settings = settings
    }

    // MARK: - Fetching

    /// Real events for a sport, with any simulated live event prepended.
    func events(for sport: Sport) -> [SportsEvent] {
        let real = eventsBySport[sport] ?? []
        if let sim = simulatedEvent(for: sport) {
            return [sim] + real
        }
        return real
    }

    /// DEV: the current simulated live event for a sport, if enabled.
    private func simulatedEvent(for sport: Sport) -> SportsEvent? {
        guard settings.simulatedLiveSports.contains(sport) else { return nil }
        return LiveSimulator(tick: simulatedTick).liveEvents(for: [sport])[sport]
    }

    /// Upcoming + live events for a sport, oldest-live first then soonest.
    func upcoming(for sport: Sport) -> [SportsEvent] {
        events(for: sport).filter { $0.state != .post || $0.isLive }
    }

    func liveEvents(for sport: Sport) -> [SportsEvent] {
        events(for: sport).filter { $0.isLive }
    }

    /// All currently-live events across every sport, preferred sport first.
    func allLiveEvents(preferring preferred: Sport) -> [SportsEvent] {
        Sport.allCases
            .sorted { ($0 == preferred ? 0 : 1) < ($1 == preferred ? 0 : 1) }
            .flatMap { liveEvents(for: $0) }
    }

    /// The single event to auto-pin: the preferred sport's live event, else any
    /// live event (soonest-started).
    func autoPinEvent(preferring preferred: Sport) -> SportsEvent? {
        allLiveEvents(preferring: preferred).first
    }

    /// The live event for a sport (first one), if any.
    func liveEvent(for sport: Sport) -> SportsEvent? {
        liveEvents(for: sport).first
    }

    /// The next upcoming (not-yet-started) event for a sport, soonest first.
    func nextUpcoming(for sport: Sport) -> SportsEvent? {
        events(for: sport)
            .filter { $0.state == .pre && $0.date > Date() }
            .min(by: { $0.date < $1.date })
    }

    /// The live event to surface in the menu bar, honouring the preferred sport:
    /// if the preferred sport is live, it wins; otherwise the soonest live event.
    func headlineLiveEvent(preferring preferred: Sport) -> SportsEvent? {
        if let preferredLive = liveEvents(for: preferred).min(by: { $0.date < $1.date }) {
            return preferredLive
        }
        let allLive = Sport.allCases.flatMap { liveEvents(for: $0) }
        return allLive.min(by: { $0.date < $1.date })
    }

    /// How soon an event must start to override the preferred sport in the
    /// menu bar. Anything sooner than this is treated as "imminent".
    static let imminentWindow: TimeInterval = 24 * 3600

    /// The next-event to surface when nothing is live.
    ///
    /// Priority:
    /// 1. Any event starting within the imminent window (24h) — soonest first —
    ///    regardless of preferred sport. A race 12 days out shouldn't hide a
    ///    match kicking off in 9 hours.
    /// 2. Otherwise the preferred sport's next event.
    /// 3. Otherwise the soonest event across all sports.
    func headlineUpcomingEvent(preferring preferred: Sport) -> SportsEvent? {
        let soonest = Sport.allCases
            .compactMap { nextUpcoming(for: $0) }
            .sorted(by: { $0.date < $1.date })

        if let imminent = soonest.first,
           imminent.date.timeIntervalSinceNow <= Self.imminentWindow {
            return imminent
        }
        if let preferredNext = nextUpcoming(for: preferred) {
            return preferredNext
        }
        return soonest.first
    }

    func refresh(sport: Sport) async {
        loadingSports.insert(sport)
        defer { loadingSports.remove(sport) }

        let endpoints = settings.endpoints(for: sport)
        let result = await service.fetchEvents(for: sport, endpoints: endpoints)
        eventsBySport[sport] = result.events
        errorsBySport[sport] = result.error
        lastUpdated = Date()
    }

    func refreshAll() async {
        await withTaskGroup(of: Void.self) { group in
            for sport in Sport.allCases {
                group.addTask { await self.refresh(sport: sport) }
            }
        }
    }

    // MARK: - Auto refresh

    /// Start the background refresh loop. Idempotent.
    func startAutoRefresh() {
        guard refreshTask == nil else { return }
        refreshTask = Task { [weak self] in
            guard let self else { return }
            await self.refreshAll()
            while !Task.isCancelled {
                let interval = self.refreshInterval
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                if Task.isCancelled { break }
                await self.refreshAll()
            }
        }
    }

    func stopAutoRefresh() {
        refreshTask?.cancel()
        refreshTask = nil
    }

    // MARK: - Simulation (DEV)

    /// DEV: advance the simulated live data every 30s. Idempotent.
    func startSimulationLoop() {
        guard simulationTask == nil else { return }
        simulationTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30 * 1_000_000_000)
                if Task.isCancelled { break }
                self?.simulatedTick += 1
            }
        }
    }
}
