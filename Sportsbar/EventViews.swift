import SwiftUI

// MARK: - Shared helpers

private let relativeDateFormatter: RelativeDateTimeFormatter = {
    let f = RelativeDateTimeFormatter()
    f.unitsStyle = .short
    return f
}()

private let dayTimeFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "EEE d MMM · h:mm a"
    return f
}()

extension SportsEvent {
    /// Absolute date/time of the event, e.g. "Tue 7 Jul · 12:30 am".
    var scheduleDateLabel: String {
        if date == .distantFuture { return "TBD" }
        return dayTimeFormatter.string(from: date)
    }

    /// Relative countdown without brackets, e.g. "in 9 hr", shown on the right.
    /// nil when the event isn't in the future.
    var scheduleRelativeLabel: String? {
        guard date != .distantFuture, date > Date() else { return nil }
        return relativeDateFormatter.localizedString(for: date, relativeTo: Date())
    }
}

/// The schedule line for an upcoming event: absolute date on the left, the
/// relative countdown (no brackets) pushed to the right on the same line.
struct ScheduleLine: View {
    let event: SportsEvent

    var body: some View {
        HStack(spacing: 6) {
            Text(event.scheduleDateLabel)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            if let rel = event.scheduleRelativeLabel {
                Text(rel)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Small colored status pill shown on each row.
struct StatusPill: View {
    let event: SportsEvent

    private var color: Color {
        switch event.state {
        case .live: return .red
        case .post: return .secondary
        case .pre: return .accentColor
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            if event.isLive {
                Circle().fill(color).frame(width: 6, height: 6)
            }
            Text(event.statusDetail)
                .font(.caption2.weight(event.isLive ? .bold : .regular))
        }
        .foregroundStyle(event.isLive ? color : .secondary)
        .lineLimit(1)
    }
}

// MARK: - Football row

/// A football fixture: two teams, logos, live/final score or kickoff time.
struct FootballRow: View {
    let event: SportsEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(event.league)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                StatusPill(event: event)
            }

            teamLine(event.homeCompetitor)
            teamLine(event.awayCompetitor)

            if event.state == .pre {
                ScheduleLine(event: event)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(event.isLive ? Color.red.opacity(0.06) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private func teamLine(_ team: Competitor?) -> some View {
        if let team {
            HStack(spacing: 8) {
                RemoteImage(urlString: team.logoURL, size: 18, fallbackSymbol: "shield")
                Text(team.name)
                    .font(.system(size: 13, weight: team.isWinner ? .semibold : .regular))
                    .lineLimit(1)
                Spacer()
                if let score = team.score, event.state != .pre {
                    Text(score)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(event.isLive ? .primary : .secondary)
                }
            }
        }
    }
}

// MARK: - F1 row

/// A Formula 1 event. If a favourite driver is set and appears in the field,
/// their live position is highlighted.
struct FormulaRow: View {
    let event: SportsEvent
    let favoriteDriverID: String

    private var favorite: Competitor? {
        event.competitors.first { $0.id == favoriteDriverID }
    }
    private var podium: [Competitor] {
        event.competitors
            .filter { $0.order != nil }
            .sorted { ($0.order ?? 99) < ($1.order ?? 99) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if let flag = event.flag {
                    Text(flag).font(.system(size: 15))
                } else {
                    Image(systemName: "flag.checkered")
                        .foregroundStyle(.secondary)
                }
                Text(event.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Spacer()
                StatusPill(event: event)
            }

            if let note = event.note, !note.isEmpty {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if !podium.isEmpty {
                // Show the leaderboard; highlight the favourite if present.
                ForEach(podium.prefix(6)) { driver in
                    DriverRow(driver: driver, isFavorite: driver.id == favoriteDriverID)
                }
                // If the favourite is outside the top 6, pin their row below.
                if let fav = favorite, (fav.order ?? 99) > 6 {
                    Divider().opacity(0.3)
                    DriverRow(driver: fav, isFavorite: true)
                }
            } else if event.state == .pre {
                if let venue = event.venue {
                    Text(venue).font(.caption2).foregroundStyle(.secondary)
                }
                ScheduleLine(event: event)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(event.isLive ? Color.red.opacity(0.06) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// One driver line in the F1 leaderboard: position, team-colour bar, car number,
/// name, gap, and a PIT/OUT badge when applicable.
struct DriverRow: View {
    let driver: Competitor
    let isFavorite: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text("P\(driver.order ?? 0)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(isFavorite ? Color.primary : .secondary)
                .frame(width: 26, alignment: .leading)

            // Team colour bar.
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Color(hex: driver.teamColorHex) ?? .secondary)
                .frame(width: 3, height: 14)

            if let num = driver.carNumber {
                Text(num)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(width: 18, alignment: .trailing)
            }

            Text(driver.name)
                .font(.system(size: 13, weight: isFavorite ? .semibold : .regular))
                .lineLimit(1)
            if isFavorite {
                Image(systemName: "star.fill").foregroundStyle(.yellow).font(.system(size: 9))
            }

            Spacer(minLength: 4)

            if let badge = driver.f1Status?.badge {
                Text(badge)
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(badge == "OUT" ? Color.red.opacity(0.25) : Color.orange.opacity(0.25))
                    .foregroundStyle(badge == "OUT" ? .red : .orange)
                    .clipShape(Capsule())
            } else if let gap = driver.gap {
                Text(gap)
                    .font(.system(size: 11, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - MMA row

/// An MMA bout: two fighters, weight class, and round/result when live or final.
struct MMARow: View {
    let event: SportsEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(event.league)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                StatusPill(event: event)
            }

            Text(event.name)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(2)

            if let note = event.note, !note.isEmpty {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            ForEach(event.competitors.prefix(2)) { fighter in
                HStack(spacing: 8) {
                    RemoteImage(urlString: fighter.logoURL, size: 18, fallbackSymbol: "person.fill")
                    Text(fighter.name)
                        .font(.system(size: 13, weight: fighter.isWinner ? .semibold : .regular))
                        .lineLimit(1)
                    if fighter.isWinner {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(.green).font(.caption2)
                    }
                    Spacer()
                }
            }

            if event.state == .pre {
                ScheduleLine(event: event)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(event.isLive ? Color.red.opacity(0.06) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Color from hex

extension Color {
    /// Build a Color from a 6-digit hex string like "DC0000" (nil if invalid).
    init?(hex: String?) {
        guard var hex else { return nil }
        hex = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard hex.count == 6, let value = Int(hex, radix: 16) else { return nil }
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}
