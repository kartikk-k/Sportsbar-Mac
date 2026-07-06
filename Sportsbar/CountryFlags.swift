import Foundation

/// Derives a country flag emoji for a Formula 1 Grand Prix from its name.
///
/// F1 races are named after a country ("Belgian", "Japanese") or, for a few,
/// a city/place ("Miami", "Las Vegas", "Monaco"). We match the most specific
/// keyword in the label and map it to an ISO region → flag emoji.
enum CountryFlags {

    /// Ordered so more specific / multi-word keys are checked first (e.g.
    /// "Mexico City" before "Mexico", "United States" before "States").
    private static let keywordToRegion: [(keyword: String, region: String)] = [
        // City / place-named races (checked first — most specific).
        ("mexico city", "MX"),
        ("são paulo", "BR"), ("sao paulo", "BR"),
        ("las vegas", "US"),
        ("abu dhabi", "AE"),
        ("united states", "US"),
        ("barcelona", "ES"), ("catalunya", "ES"),
        ("miami", "US"),
        ("monaco", "MC"),
        ("singapore", "SG"),

        // Country-adjective races.
        ("australian", "AU"),
        ("chinese", "CN"),
        ("japanese", "JP"),
        ("bahrain", "BH"),
        ("saudi arabian", "SA"), ("saudi", "SA"),
        ("canadian", "CA"),
        ("austrian", "AT"),
        ("british", "GB"),
        ("belgian", "BE"),
        ("hungarian", "HU"),
        ("dutch", "NL"),
        ("italian", "IT"),
        ("spanish", "ES"),
        ("azerbaijan", "AZ"),
        ("mexican", "MX"),
        ("brazilian", "BR"),
        ("qatar", "QA"),
        ("emilia", "IT"), ("romagna", "IT"),
        ("french", "FR"),
        ("german", "DE"),
        ("portuguese", "PT"),
        ("russian", "RU"),
        ("turkish", "TR"),
        ("styrian", "AT"),
        ("tuscan", "IT"),
        ("eifel", "DE"),
        ("sakhir", "BH"),
        ("korean", "KR"),
        ("indian", "IN"),
        ("european", "EU"),
        ("malaysian", "MY"),
    ]

    /// Flag emoji for a Grand Prix name, or nil if no country is recognised.
    static func flag(forRaceName name: String) -> String? {
        let lower = name.lowercased()
        for (keyword, region) in keywordToRegion where lower.contains(keyword) {
            return emojiFlag(region)
        }
        return nil
    }

    /// Turns an ISO 3166-1 alpha-2 code into its regional-indicator flag emoji.
    private static func emojiFlag(_ region: String) -> String? {
        let code = region.uppercased()
        guard code.count == 2 else { return nil }
        // "EU" has no regional-indicator flag; use the EU flag directly.
        if code == "EU" { return "🇪🇺" }
        var scalarView = String.UnicodeScalarView()
        for ch in code.unicodeScalars {
            guard let scalar = UnicodeScalar(127_397 + ch.value) else { return nil }
            scalarView.append(scalar)
        }
        return String(scalarView)
    }
}
