import Foundation

public struct UserProfile: Sendable, Hashable, Codable {
    /// Name shown in the profile header and top-bar avatar. Empty until
    /// the player sets it in Settings; never invented by the app.
    public var displayName: String
    public var cardLanguage: CardLanguage
    public var appLanguage: String
    public var competitiveFormat: DeckFormat

    public init(
        displayName: String = "",
        cardLanguage: CardLanguage,
        appLanguage: String,
        competitiveFormat: DeckFormat
    ) {
        self.displayName = displayName
        self.cardLanguage = cardLanguage
        self.appLanguage = appLanguage
        self.competitiveFormat = competitiveFormat
    }

    private enum CodingKeys: String, CodingKey {
        case displayName, cardLanguage, appLanguage, competitiveFormat
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Profiles saved before the profile dashboard have no name.
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        cardLanguage = try container.decode(CardLanguage.self, forKey: .cardLanguage)
        appLanguage = try container.decode(String.self, forKey: .appLanguage)
        competitiveFormat = try container.decode(DeckFormat.self, forKey: .competitiveFormat)
    }

    public static let `default` = UserProfile(
        cardLanguage: CardLanguage.appDefault,
        appLanguage: "it",
        competitiveFormat: .standard
    )
}
