import SwiftUI

/// The minimal content shown in a per-sport pinned window. Stripped to the
/// essentials — anyone following the sport recognises it from logos + score.
struct PinnedSportView: View {
    let sport: Sport
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var store: SportsStore

    @State private var expanded = false

    private var event: SportsEvent? { store.liveEvent(for: sport) }

    /// F1/MMA can expand; football has nothing extra to show.
    private var canExpand: Bool { sport == .formula1 }

    var body: some View {
        // The close/expand controls float top-right over the content, so no
        // dedicated header bar or divider wastes vertical space.
        content
            .overlay(alignment: .topTrailing) { controls }
            .background(WindowDragArea())   // whole window is draggable
            .frame(width: 240)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var controls: some View {
        HStack(spacing: 8) {
            if canExpand {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() }
                } label: {
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain).help(expanded ? "Collapse" : "Expand")
            }
            Button {
                settings.pinnedSports.remove(sport)
                settings.pinnedSports = settings.pinnedSports
                PinnedWindowManager.shared.sync(settings: settings, store: nil)
            } label: {
                Image(systemName: "xmark").foregroundStyle(.secondary)
            }
            .buttonStyle(.plain).help("Unpin")
        }
        .font(.caption)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var content: some View {
        if let event {
            switch sport {
            case .football: FootballPinned(event: event)
            case .formula1: F1Pinned(event: event, favoriteID: settings.favoriteDriverID, expanded: expanded)
            case .mma: MMAPinned(event: event)
            }
        }
    }
}

// MARK: - Football (no icon/title, no LIVE line, no expand)

private struct FootballPinned: View {
    let event: SportsEvent
    @ObservedObject private var logos = LogoCache.shared

    var body: some View {
        VStack(spacing: 8) {
            Text(event.league)
                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                .padding(.trailing, 20)   // clear the floating close button
            HStack(spacing: 8) {
                side(event.homeCompetitor)
                Text(scoreText)
                    .font(.system(size: 17, weight: .bold, design: .rounded)).monospacedDigit()
                side(event.awayCompetitor)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(12)
    }

    private var scoreText: String {
        "\(event.homeCompetitor?.score ?? "0")–\(event.awayCompetitor?.score ?? "0")"
    }

    @ViewBuilder
    private func side(_ team: Competitor?) -> some View {
        if let team {
            VStack(spacing: 3) {
                if let img = logos.image(for: team.logoURL) {
                    Image(nsImage: img).resizable().scaledToFit().frame(width: 30, height: 30)
                } else {
                    Image(systemName: "shield.fill").font(.title2).foregroundStyle(.secondary)
                }
                Text(team.shortName).font(.caption2).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Formula 1 (small GP header, team logos, collapsible)

private struct F1Pinned: View {
    let event: SportsEvent
    let favoriteID: String
    let expanded: Bool
    @ObservedObject private var logos = LogoCache.shared

    private var focus: [Competitor] { event.f1FocusWindow(favoriteID: favoriteID) }
    private var all: [Competitor] { event.driversByPosition }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            // GP location as a small secondary label, like the football league.
            HStack(spacing: 5) {
                if let flag = event.flag { Text(flag).font(.system(size: 12)) }
                Text(event.name).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Text(lapText).font(.caption2).foregroundStyle(.secondary)
            }
            .padding(.trailing, 42)   // clear the floating expand + close buttons
            .padding(.bottom, 1)

            ForEach(expanded ? all : focus) { d in
                driverRow(d)
            }
        }
        .padding(10)
    }

    private func driverRow(_ d: Competitor) -> some View {
        let isFav = d.id == favoriteID
        return HStack(spacing: 8) {
            Text("P\(d.order ?? 0)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(isFav ? Color.primary : .secondary)
                .frame(width: 26, alignment: .leading)

            // Team logo instead of the colour rectangle.
            if let img = logos.image(for: F1TeamLogos.logoURL(forTeam: d.team)) {
                Image(nsImage: img).resizable().scaledToFit().frame(width: 16, height: 16)
            } else {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color(hex: d.teamColorHex) ?? .secondary)
                    .frame(width: 3, height: 14)
            }

            Text(d.name)
                .font(.system(size: 13, weight: isFav ? .semibold : .regular)).lineLimit(1)
            if isFav {
                Image(systemName: "star.fill").foregroundStyle(.yellow).font(.system(size: 9))
            }
            Spacer(minLength: 4)

            if let badge = d.f1Status?.badge {
                Text(badge)
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(badge == "OUT" ? Color.red.opacity(0.25) : Color.orange.opacity(0.25))
                    .foregroundStyle(badge == "OUT" ? .red : .orange)
                    .clipShape(Capsule())
            } else if let gap = d.gap {
                Text(gap).font(.system(size: 11, design: .rounded)).monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var lapText: String {
        if let r = event.statusDetail.range(of: #"Lap \d+/\d+"#, options: .regularExpression) {
            return String(event.statusDetail[r])
        }
        return event.note ?? ""
    }
}

// MARK: - MMA (no icon/title, country flags, no expand)

private struct MMAPinned: View {
    let event: SportsEvent
    @ObservedObject private var logos = LogoCache.shared

    private var fighters: [Competitor] { Array(event.competitors.prefix(2)) }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                if let a = fighters.first { fighter(a) }
                Text("vs").font(.caption2).foregroundStyle(.secondary)
                if fighters.count > 1 { fighter(fighters[1]) }
            }
            .frame(maxWidth: .infinity)
            Text(roundText).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
        }
        .padding(12)
        .padding(.top, 6)   // leave room above for the floating close button
    }

    @ViewBuilder
    private func fighter(_ f: Competitor) -> some View {
        VStack(spacing: 3) {
            if let img = logos.image(for: f.logoURL) {   // country flag
                Image(nsImage: img).resizable().scaledToFit().frame(width: 24, height: 16)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
            }
            Text(f.shortName).font(.system(size: 13)).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private var roundText: String {
        if let r = event.statusDetail.range(of: #"R\d[^·]*"#, options: .regularExpression) {
            return "Round \(event.statusDetail[r])"
        }
        return event.statusDetail
    }
}

// MARK: - Drag helper

/// An invisible NSView that lets the window be dragged by its background.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
    private final class DragView: NSView {
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
}
