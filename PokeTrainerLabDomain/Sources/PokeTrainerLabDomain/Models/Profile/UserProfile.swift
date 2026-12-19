import Foundation

public struct UserProfile: Sendable, Hashable, Codable {
    /// Name shown in the profile header and top-bar avatar. Empty until
    /// the player sets it in Settings; never invented by the app.
    public var displayName: String
    /// Play! Pokémon identity for the official deck list form. All empty
    /// until the player fills them in Profile/Settings; never invented.
    public var firstName: String
    public var lastName: String
    public var playerID: String
    public var dateOfBirth: PlayerBirthDate?
    /// Manual age-division choice. Nil means "compute it from the date
    /// of birth for the current season".
    public var ageDivisionOverride: PlayAgeDivision?
    public var cardLanguage: CardLanguage
    public var appLanguage: String
    public var competitiveFormat: DeckFormat

    public init(
        displayName: String = "",
        firstName: String = "",
        lastName: String = "",
        playerID: String = "",
        dateOfBirth: PlayerBirthDate? = nil,
        ageDivisionOverride: PlayAgeDivision? = nil,
        cardLanguage: CardLanguage,
        appLanguage: String,
        competitiveFormat: DeckFormat
    ) {
        self.displayName = displayName
        self.firstName = firstName
        self.lastName = lastName
        self.playerID = playerID
        self.dateOfBirth = dateOfBirth
        self.ageDivisionOverride = ageDivisionOverride
        self.cardLanguage = cardLanguage
        self.appLanguage = appLanguage
        self.competitiveFormat = competitiveFormat
    }

    private enum CodingKeys: String, CodingKey {
        case displayName, firstName, lastName, playerID, dateOfBirth
        case ageDivisionOverride, cardLanguage, appLanguage, competitiveFormat
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Profiles saved before the profile dashboard have no name.
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        // Profiles saved before the Play! identity fields decode as empty.
        firstName = try container.decodeIfPresent(String.self, forKey: .firstName) ?? ""
        lastName = try container.decodeIfPresent(String.self, forKey: .lastName) ?? ""
        playerID = try container.decodeIfPresent(String.self, forKey: .playerID) ?? ""
        dateOfBirth = try container.decodeIfPresent(PlayerBirthDate.self, forKey: .dateOfBirth)
        ageDivisionOverride = try container.decodeIfPresent(
            PlayAgeDivision.self, forKey: .ageDivisionOverride
        )
        cardLanguage = try container.decode(CardLanguage.self, forKey: .cardLanguage)
        appLanguage = try container.decode(String.self, forKey: .appLanguage)
        competitiveFormat = try container.decode(DeckFormat.self, forKey: .competitiveFormat)
    }

    /// Name printed as "Player Name" on the official form: first + last
    /// name when set, otherwise the profile display name as a fallback.
    public var playerName: String {
        let fullName = [firstName, lastName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if !fullName.isEmpty { return fullName }
        return displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The division to print: the manual override when chosen, otherwise
    /// computed from the date of birth for the season containing `date`.
    /// Nil when neither is available — declared as missing, never guessed.
    public func effectiveAgeDivision(
        on date: Date = Date(),
        calendar: Calendar = .current
    ) -> PlayAgeDivision? {
        if let ageDivisionOverride { return ageDivisionOverride }
        guard let dateOfBirth, dateOfBirth.isValid else { return nil }
        return PlayAgeDivision.computed(
            birthYear: dateOfBirth.year, on: date, calendar: calendar
        )
    }

    public static let `default` = UserProfile(
        cardLanguage: CardLanguage.appDefault,
        appLanguage: "it",
        competitiveFormat: .standard
    )
}
