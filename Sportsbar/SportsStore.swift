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

    /// Poll faster when something is live, slower otherwise.
    private var refreshInterval: TimeInterval {
        hasLiveEvents ? 30 : 120
    }

    var hasLiveEvents: Bool {
        eventsBySport.values.flatMap { $0 }.contains { $0.isLive }
    }

    init(settings: AppSettings) {
        self.settings = settings
    }

    // MARK: - Fetching

    func events(for sport: Sport) -> [SportsEvent] {
        eventsBySport[sport] ?? []
    }

    /// Upcoming + live events for a sport, oldest-live first then soonest.
    func upcoming(for sport: Sport) -> [SportsEvent] {
        events(for: sport).filter { $0.state != .post || $0.isLive }
    }

    func liveEvents(for sport: Sport) -> [SportsEvent] {
        events(for: sport).filter { $0.isLive }
    }

    /// The single most relevant event across all sports for the menu bar label.
    var headlineEvent: SportsEvent? {
        let all = eventsBySport.values.flatMap { $0 }
        if let live = all.filter({ $0.isLive }).min(by: { $0.date < $1.date }) {
            return live
        }
        return all.filter { $0.state == .pre }.min(by: { $0.date < $1.date })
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
}
