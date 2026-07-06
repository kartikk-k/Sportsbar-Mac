import SwiftUI
import AppKit
import Combine

/// Downloads and caches club/team logos as `NSImage` so the menu bar label can
/// render them synchronously. Menu bar `MenuBarExtra` labels can't wait on async
/// image loads, so we pre-fetch on demand and publish when a logo lands, which
/// re-renders the label.
@MainActor
final class LogoCache: ObservableObject {
    static let shared = LogoCache()

    @Published private var images: [String: NSImage] = [:]
    private var inFlight: Set<String> = []

    /// Return a cached logo if present; otherwise kick off a download (which
    /// will publish and trigger a re-render once ready). Returns nil until then.
    func image(for urlString: String?) -> NSImage? {
        guard let urlString, let url = URL(string: urlString) else { return nil }
        if let cached = images[urlString] { return cached }
        fetch(urlString, url: url)
        return nil
    }

    /// Warm the cache for a set of URLs without needing the result now.
    func prefetch(_ urlStrings: [String?]) {
        for s in urlStrings {
            guard let s, let url = URL(string: s), images[s] == nil else { continue }
            fetch(s, url: url)
        }
    }

    private func fetch(_ key: String, url: URL) {
        guard !inFlight.contains(key) else { return }
        inFlight.insert(key)
        Task { [weak self] in
            defer { Task { @MainActor in self?.inFlight.remove(key) } }
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let raw = NSImage(data: data) else { return }
            // Render to a small, menu-bar-sized template-free bitmap.
            let sized = Self.resized(raw, to: NSSize(width: 16, height: 16))
            await MainActor.run { self?.images[key] = sized }
        }
    }

    private static func resized(_ image: NSImage, to size: NSSize) -> NSImage {
        let result = NSImage(size: size)
        result.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: size),
                   from: NSRect(origin: .zero, size: image.size),
                   operation: .sourceOver, fraction: 1.0)
        result.unlockFocus()
        return result
    }

    // MARK: - Composed menu-bar image

    /// Compose `[home logo] score [away logo]` into a single NSImage for the
    /// menu bar. `MenuBarExtra` labels render a single image reliably but are
    /// flaky with multi-view HStacks of downloaded images, so we bake one image.
    /// Returns nil until both logos are cached (caller falls back to text).
    func composedFootballLabel(homeURL: String?, awayURL: String?, score: String) -> NSImage? {
        guard let home = image(for: homeURL), let away = image(for: awayURL) else { return nil }

        let logoSize: CGFloat = 16
        let gap: CGFloat = 4
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
        let scoreSize = (score as NSString).size(withAttributes: attrs)

        let totalWidth = logoSize + gap + scoreSize.width + gap + logoSize
        let height: CGFloat = 18
        let img = NSImage(size: NSSize(width: ceil(totalWidth), height: height))
        img.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high

        var x: CGFloat = 0
        home.draw(in: NSRect(x: x, y: (height - logoSize) / 2, width: logoSize, height: logoSize))
        x += logoSize + gap
        (score as NSString).draw(
            at: NSPoint(x: x, y: (height - scoreSize.height) / 2), withAttributes: attrs)
        x += scoreSize.width + gap
        away.draw(in: NSRect(x: x, y: (height - logoSize) / 2, width: logoSize, height: logoSize))

        img.unlockFocus()
        img.isTemplate = false  // keep full colour in the menu bar
        return img
    }

    /// Compose an F1 driver readout: `[team logo] VER P1` — the constructor logo
    /// (or a team-colour bar until the logo downloads), the 3-letter code, the
    /// position, and an optional PIT/OUT badge. No sport glyph: the team logo
    /// already makes it obviously F1.
    func composedF1Driver(teamLogoURL: String?, colorHex: String?, code: String, position: Int, badge: String?) -> NSImage {
        var label = "\(code) P\(position)"
        if let badge { label += " \(badge)" }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        let color = (badge == "OUT") ? NSColor.systemRed : NSColor.white
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let textSize = (label as NSString).size(withAttributes: attrs)

        let logo = image(for: teamLogoURL)   // nil until downloaded → color bar
        let markWidth: CGFloat = logo != nil ? 18 : 4
        let gap: CGFloat = 6
        let height: CGFloat = 18
        let width = markWidth + gap + textSize.width
        let img = NSImage(size: NSSize(width: ceil(width), height: height))
        img.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high

        var x: CGFloat = 0
        if let logo {
            logo.draw(in: NSRect(x: x, y: (height - markWidth) / 2, width: markWidth, height: markWidth))
        } else {
            (Self.nsColor(hex: colorHex) ?? .secondaryLabelColor).setFill()
            NSBezierPath(roundedRect: NSRect(x: x, y: 2, width: markWidth, height: height - 4),
                         xRadius: 1.5, yRadius: 1.5).fill()
        }
        x += markWidth + gap

        (label as NSString).draw(
            at: NSPoint(x: x, y: (height - textSize.height) / 2), withAttributes: attrs)

        img.unlockFocus()
        img.isTemplate = false
        return img
    }

    /// Parse a 6-digit hex colour into an NSColor.
    private static func nsColor(hex: String?) -> NSColor? {
        guard var hex else { return nil }
        hex = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard hex.count == 6, let v = Int(hex, radix: 16) else { return nil }
        return NSColor(
            red: CGFloat((v >> 16) & 0xFF) / 255,
            green: CGFloat((v >> 8) & 0xFF) / 255,
            blue: CGFloat(v & 0xFF) / 255,
            alpha: 1
        )
    }
}
