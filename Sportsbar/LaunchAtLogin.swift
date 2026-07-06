import Foundation
import Combine
import ServiceManagement

/// Wraps `SMAppService` to register/unregister the app as a login item.
/// macOS 13+; works within the app sandbox with no separate helper target.
@MainActor
final class LaunchAtLogin: ObservableObject {
    /// Whether the app is currently registered to launch at login.
    @Published private(set) var isEnabled: Bool

    init() {
        isEnabled = SMAppService.mainApp.status == .enabled
    }

    /// Refresh from the system (status can change outside the app).
    func refresh() {
        isEnabled = SMAppService.mainApp.status == .enabled
    }

    /// Turn launch-at-login on or off. Returns an error message on failure.
    @discardableResult
    func setEnabled(_ enabled: Bool) -> String? {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
            isEnabled = SMAppService.mainApp.status == .enabled
            return nil
        } catch {
            // Keep the published value in sync with reality.
            isEnabled = SMAppService.mainApp.status == .enabled
            return error.localizedDescription
        }
    }
}
