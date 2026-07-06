import SwiftUI
import AppKit
import Combine

/// Manages the floating pinned windows: one per manually-pinned sport, plus an
/// optional single "auto-pin" window that follows the priority live event.
///
/// Windows are borderless always-on-top NSPanels with the popover's material.
/// A manually-pinned sport's window is only shown while that sport is LIVE
/// (hidden otherwise, per the product decision). The auto window shows the
/// preferred sport's live event, else any live event.
@MainActor
final class PinnedWindowManager {
    static let shared = PinnedWindowManager()

    private var sportWindows: [Sport: NSPanel] = [:]
    private var autoWindow: NSPanel?
    private weak var settings: AppSettings?
    private weak var store: SportsStore?

    /// Reconcile open windows with current settings + live state. Call whenever
    /// pins, auto-pin, or live events change.
    func sync(settings: AppSettings?, store: SportsStore?) {
        if let settings { self.settings = settings }
        if let store { self.store = store }
        guard let settings = self.settings, let store = self.store else { return }

        // Per-sport manual pins: window visible only while that sport is live.
        for sport in Sport.allCases {
            let shouldShow = settings.pinnedSports.contains(sport) && store.liveEvent(for: sport) != nil
            if shouldShow {
                showSportWindow(sport, settings: settings, store: store)
            } else {
                closeSportWindow(sport)
            }
        }

        // Auto-pin: a single window following the priority live event.
        if settings.autoPin, let event = store.autoPinEvent(preferring: settings.preferredSport) {
            showAutoWindow(for: event.sport, settings: settings, store: store)
        } else {
            closeAutoWindow()
        }
    }

    // MARK: - Sport windows

    private func showSportWindow(_ sport: Sport, settings: AppSettings, store: SportsStore) {
        if sportWindows[sport] != nil { return }
        let view = PinnedSportView(sport: sport)
            .environmentObject(settings)
            .environmentObject(store)
        sportWindows[sport] = makePanel(hosting: view, offsetIndex: sportWindows.count)
    }

    private func closeSportWindow(_ sport: Sport) {
        sportWindows[sport]?.close()
        sportWindows[sport] = nil
    }

    // MARK: - Auto window

    private var autoWindowSport: Sport?

    private func showAutoWindow(for sport: Sport, settings: AppSettings, store: SportsStore) {
        // Rebuild if the sport changed (content view is per-sport).
        if autoWindow != nil, autoWindowSport == sport { return }
        closeAutoWindow()
        let view = PinnedSportView(sport: sport)
            .environmentObject(settings)
            .environmentObject(store)
        autoWindow = makePanel(hosting: view, offsetIndex: 0)
        autoWindowSport = sport
    }

    private func closeAutoWindow() {
        autoWindow?.close()
        autoWindow = nil
        autoWindowSport = nil
    }

    // MARK: - Panel factory

    private func makePanel<V: View>(hosting view: V, offsetIndex: Int) -> NSPanel {
        let hosting = NSHostingController(rootView: view)
        let panel = NSPanel(contentViewController: hosting)
        panel.styleMask = [.borderless, .nonactivatingPanel]
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.contentView?.wantsLayer = true
        panel.contentView?.layer?.cornerRadius = 12
        panel.contentView?.layer?.masksToBounds = true

        // Cascade windows so stacked pins don't overlap exactly.
        if let screen = NSScreen.main {
            let f = panel.frame
            let x = screen.visibleFrame.maxX - f.width - 24 - CGFloat(offsetIndex) * 20
            let y = screen.visibleFrame.maxY - f.height - 24 - CGFloat(offsetIndex) * 20
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }
        panel.orderFront(nil)
        return panel
    }
}
