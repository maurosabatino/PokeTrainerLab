import Foundation

struct UserProfile: Codable {
    var cardLanguage: CardLanguage
    var appLanguage: String
    var competitiveFormat: DeckFormat

    static let `default` = UserProfile(
        cardLanguage: CardLanguage.appDefault,
        appLanguage: Locale.current.language.languageCode?.identifier ?? "it",
        competitiveFormat: .standard
    )
}
