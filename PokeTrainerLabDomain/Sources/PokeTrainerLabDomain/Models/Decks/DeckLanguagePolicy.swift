import Foundation

public struct DeckLanguagePolicy: Sendable {
    private let allowedLanguageCodes: Set<String>

    public init(allowedLanguageCodes: Set<String>) {
        self.allowedLanguageCodes = allowedLanguageCodes
    }

    public static let europe = DeckLanguagePolicy(
        allowedLanguageCodes: ["it", "en", "fr", "de", "es", "pt"]
    )

    public func allows(_ language: CardLanguage) -> Bool {
        guard let code = language.identifier
            .lowercased()
            .split(separator: "-")
            .first else { return false }

        return allowedLanguageCodes.contains(String(code))
    }
}
