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
    /// Project default when the user has not picked a language yet.
    public static let appDefault = CardLanguage(identifier: "it-IT")
    public static let japanese = CardLanguage(identifier: "ja-JP")
    public static let korean = CardLanguage(identifier: "ko-KR")
    public static let chinese = CardLanguage(identifier: "zh-TW")
    /// Languages a physical copy can be tracked in, catalog or not.
    public static let ownedCopyLanguages: [CardLanguage] = [
        appDefault, english, japanese,
        CardLanguage(identifier: "fr-FR"), CardLanguage(identifier: "de-DE"),
        CardLanguage(identifier: "es-ES"), CardLanguage(identifier: "pt-BR"),
        korean, chinese
    ]
    public var shortCode: String { String(identifier.prefix(2)).uppercased() }
}
