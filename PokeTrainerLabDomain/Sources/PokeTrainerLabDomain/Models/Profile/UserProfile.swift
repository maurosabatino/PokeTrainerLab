import Foundation

public struct UserProfile: Sendable, Hashable, Codable {
    public var cardLanguage: CardLanguage
    public var appLanguage: String
    public var competitiveFormat: DeckFormat

    public init(cardLanguage: CardLanguage, appLanguage: String, competitiveFormat: DeckFormat) {
        self.cardLanguage = cardLanguage
        self.appLanguage = appLanguage
        self.competitiveFormat = competitiveFormat
    }

    public static let `default` = UserProfile(
        cardLanguage: CardLanguage.appDefault,
        appLanguage: "it",
        competitiveFormat: .standard
    )
}
