import Foundation

/// BCP-47-ish language tag for card display data. Wrapping `String` keeps the
/// domain free of magic strings while staying lightweight and comparable.
public struct CardLanguage: Sendable, Hashable, Codable, Comparable, CustomStringConvertible {
    public let identifier: String

    public init(identifier: String) {
        self.identifier = identifier
    }

    public var description: String { identifier }

    public static func < (lhs: CardLanguage, rhs: CardLanguage) -> Bool {
        lhs.identifier < rhs.identifier
    }

    /// Used by data layer when no language is known.
    public static let unknown = CardLanguage(identifier: "unknown")
    /// Canonical language for competitive identity fields (deck-limit ids,
    /// regulation marks). Must always be present in any persisted card.
    public static let english = CardLanguage(identifier: "en-US")
    public static let italian = CardLanguage(identifier: "it-IT")
    public static let french = CardLanguage(identifier: "fr-FR")
    public static let german = CardLanguage(identifier: "de-DE")
    public static let spanish = CardLanguage(identifier: "es-ES")
    public static let portuguese = CardLanguage(identifier: "pt-BR")
    /// Project default when the user has not picked a language yet.
    public static let appDefault = italian
    public static let japanese = CardLanguage(identifier: "ja-JP")
    public static let korean = CardLanguage(identifier: "ko-KR")
    public static let chinese = CardLanguage(identifier: "zh-TW")
    /// Languages a physical copy can be tracked in, catalog or not.
    public static let ownedCopyLanguages: [CardLanguage] = [
        italian, english, japanese,
        french, german, spanish, portuguese,
        korean, chinese
    ]
    /// The player's international physical deck catalog. Asian-language
    /// printings and an unspecified language remain collectable, not playable.
    public var isInternationalDeckLanguage: Bool {
        let language = identifier.lowercased().split(separator: "-").first.map(String.init)
        return ["en", "it", "fr", "de", "es", "pt"].contains(language ?? "")
    }

    public var shortCode: String { String(identifier.prefix(2)).uppercased() }

    /// Flag for the region subtag (`it-IT` -> 🇮🇹, `en-US` -> 🇺🇸),
    /// derived from regional-indicator scalars so any future
    /// supported language gets its flag without a lookup table.
    /// Languages without a two-letter region fall back to a globe.
    public var flagEmoji: String {
        let region = identifier.split(separator: "-").last.map(String.init) ?? ""
        let letters = region.uppercased().unicodeScalars.filter { ("A" ... "Z").contains(Character($0)) }
        guard letters.count == 2 else { return "🌐" }
        return String(String.UnicodeScalarView(letters.compactMap {
            UnicodeScalar(0x1F1E6 + ($0.value - 65))
        }))
    }

    /// Language name in the user's locale (`it-IT` -> "italiano"),
    /// falling back to the short code for unknown identifiers.
    public var localizedName: String {
        Locale.current.localizedString(forLanguageCode: String(identifier.prefix(2))) ?? shortCode
    }
}
