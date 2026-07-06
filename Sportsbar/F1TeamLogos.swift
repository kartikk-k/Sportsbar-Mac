import Foundation

/// Maps an ESPN F1 constructor/manufacturer name to an official team logo URL
/// (`media.formula1.com`). ESPN doesn't provide constructor logos, so we resolve
/// them by name here.
enum F1TeamLogos {
    /// The F1.com team slug for a manufacturer name (case-insensitive contains).
    private static let slugs: [(match: String, slug: String)] = [
        ("red bull", "red-bull-racing"),
        ("rb", "racing-bulls"),          // checked after "red bull"
        ("racing bulls", "racing-bulls"),
        ("ferrari", "ferrari"),
        ("mercedes", "mercedes"),
        ("mclaren", "mclaren"),
        ("aston martin", "aston-martin"),
        ("alpine", "alpine"),
        ("williams", "williams"),
        ("haas", "haas"),
        ("kick sauber", "kick-sauber"),
        ("sauber", "kick-sauber"),
        ("alphatauri", "racing-bulls"),
    ]

    /// Logo URL for a manufacturer name, or nil if unrecognised.
    static func logoURL(forTeam team: String?) -> String? {
        guard let team = team?.lowercased(), !team.isEmpty else { return nil }
        for (match, slug) in slugs where team.contains(match) {
            return "https://media.formula1.com/content/dam/fom-website/teams/2025/\(slug)-logo.png"
        }
        return nil
    }
}
