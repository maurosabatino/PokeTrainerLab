import Foundation

/// The two formats the official Play! Pokémon deck list form offers.
/// `DeckFormat.unlimited` has no box on the form, so it is not
/// representable here; the export sheet asks the player to pick one.
public enum OfficialDeckListFormat: String, Sendable, Hashable, Codable, CaseIterable {
    case standard
    case expanded

    public var displayName: String {
        switch self {
        case .standard: "Standard"
        case .expanded: "Expanded"
        }
    }

    public init?(deckFormat: DeckFormat) {
        switch deckFormat {
        case .standard: self = .standard
        case .expanded: self = .expanded
        case .unlimited: return nil
        }
    }

    /// Default for the export sheet: the profile's competitive format
    /// when the form can represent it, otherwise Standard.
    public static func `default`(profile: UserProfile) -> OfficialDeckListFormat {
        OfficialDeckListFormat(deckFormat: profile.competitiveFormat) ?? .standard
    }
}

/// A profile field the official form needs that is still empty. Declared
/// to the player before export instead of printing a silent blank.
public enum OfficialDeckListMissingField: String, Sendable, Hashable, CaseIterable {
    case playerName
    case playerID
    case dateOfBirth
    case ageDivision
}

/// One Pokémon row of the form: QTY / NAME / SET / COLL # / REG.
public struct OfficialDeckListPokemonRow: Sendable, Hashable {
    public let quantity: Int
    public let name: String
    /// Official set abbreviation (uppercased), never the internal set code
    /// when the catalog carries an abbreviation.
    public let setAbbreviation: String
    public let collectorNumber: String
    /// Regulation mark as stored in the catalog; nil prints blank and is
    /// counted in `missingRegulationMarkCount` so it can be declared.
    public let regulationMark: String?

    public init(
        quantity: Int, name: String, setAbbreviation: String,
        collectorNumber: String, regulationMark: String?
    ) {
        self.quantity = quantity
        self.name = name
        self.setAbbreviation = setAbbreviation
        self.collectorNumber = collectorNumber
        self.regulationMark = regulationMark
    }
}

/// One Trainer or Energy row of the form: QTY / NAME only.
public struct OfficialDeckListNameRow: Sendable, Hashable {
    public let quantity: Int
    public let name: String

    public init(quantity: Int, name: String) {
        self.quantity = quantity
        self.name = name
    }
}

/// A deck entry that could not be resolved against the catalog. It is
/// declared on the export (sheet warning + PDF footnote) and excluded
/// from the section rows, never silently dropped or invented.
public struct OfficialDeckListUnresolvedRow: Sendable, Hashable {
    public let quantity: Int
    /// Best available label: import-line name/set/number, or the raw
    /// variant id for a deck card missing from the catalog.
    public let label: String

    public init(quantity: Int, label: String) {
        self.quantity = quantity
        self.label = label
    }
}

/// Everything the A4 deck-list PDF prints, built once from deck +
/// catalog + profile so the sheet warnings and the PDF cannot drift.
public struct OfficialDeckListDocument: Sendable, Hashable {
    public let deckName: String
    public let format: OfficialDeckListFormat
    public let playerName: String
    public let playerID: String
    /// `MM/DD/YYYY`, or empty when no valid date of birth is stored.
    public let dateOfBirthText: String
    public let ageDivision: PlayAgeDivision?
    public let pokemonRows: [OfficialDeckListPokemonRow]
    public let trainerRows: [OfficialDeckListNameRow]
    public let energyRows: [OfficialDeckListNameRow]
    public let unresolvedRows: [OfficialDeckListUnresolvedRow]
    public let missingFields: [OfficialDeckListMissingField]
    public let missingRegulationMarkCount: Int

    public init(
        deckName: String,
        format: OfficialDeckListFormat,
        playerName: String,
        playerID: String,
        dateOfBirthText: String,
        ageDivision: PlayAgeDivision?,
        pokemonRows: [OfficialDeckListPokemonRow],
        trainerRows: [OfficialDeckListNameRow],
        energyRows: [OfficialDeckListNameRow],
        unresolvedRows: [OfficialDeckListUnresolvedRow],
        missingFields: [OfficialDeckListMissingField],
        missingRegulationMarkCount: Int
    ) {
        self.deckName = deckName
        self.format = format
        self.playerName = playerName
        self.playerID = playerID
        self.dateOfBirthText = dateOfBirthText
        self.ageDivision = ageDivision
        self.pokemonRows = pokemonRows
        self.trainerRows = trainerRows
        self.energyRows = energyRows
        self.unresolvedRows = unresolvedRows
        self.missingFields = missingFields
        self.missingRegulationMarkCount = missingRegulationMarkCount
    }

    public var pokemonTotal: Int { Int.saturatedSum(pokemonRows.map(\.quantity)) }
    public var trainerTotal: Int { Int.saturatedSum(trainerRows.map(\.quantity)) }
    public var energyTotal: Int { Int.saturatedSum(energyRows.map(\.quantity)) }

    /// Cards accounted for by the three printed sections. Unresolved
    /// entries are declared separately and do not inflate this total.
    public var totalCards: Int {
        pokemonTotal.saturatedAdding(trainerTotal).saturatedAdding(energyTotal)
    }

    public var unresolvedTotal: Int { Int.saturatedSum(unresolvedRows.map(\.quantity)) }

    /// The form expects exactly 60 cards; anything else is a warning the
    /// player sees before sharing, not a hard block on exporting.
    public var hasTotalWarning: Bool { totalCards != 60 }

    public var hasWarnings: Bool {
        hasTotalWarning || !unresolvedRows.isEmpty || !missingFields.isEmpty
            || missingRegulationMarkCount > 0
    }
}
