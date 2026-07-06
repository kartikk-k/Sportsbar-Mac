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
    /// Human friendly time label for an upcoming event.
    var scheduleLabel: String {
        if date == .distantFuture { return "TBD" }
        if date > Date() {
            let rel = relativeDateFormatter.localizedString(for: date, relativeTo: Date())
            return "\(dayTimeFormatter.string(from: date)) (\(rel))"
        }
        return dayTimeFormatter.string(from: date)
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
                Text(event.scheduleLabel)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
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
                Image(systemName: "flag.checkered")
                    .foregroundStyle(.secondary)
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

            if let fav = favorite, let order = fav.order {
                HStack(spacing: 6) {
                    Image(systemName: "star.fill").foregroundStyle(.yellow).font(.caption2)
                    Text("\(fav.name) — P\(order)")
                        .font(.system(size: 13, weight: .semibold))
                }
            } else if !podium.isEmpty {
                ForEach(podium.prefix(3)) { driver in
                    HStack(spacing: 8) {
                        Text("P\(driver.order ?? 0)")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, alignment: .leading)
                        Text(driver.name).font(.system(size: 13)).lineLimit(1)
                    }
                }
            } else if event.state == .pre {
                if let venue = event.venue {
                    Text(venue).font(.caption2).foregroundStyle(.secondary)
                }
                Text(event.scheduleLabel).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(event.isLive ? Color.red.opacity(0.06) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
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
                Text(event.scheduleLabel).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(event.isLive ? Color.red.opacity(0.06) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
