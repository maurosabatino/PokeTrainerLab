import Foundation

public enum DeckSection: String, Sendable, Hashable, Codable {
    case pokemon
    case trainer
    case energy
    case unknown
}

public enum DeckFormat: String, Sendable, Hashable, Codable, CaseIterable {
    case standard
    case expanded
    case unlimited

    public var displayName: String {
        switch self {
        case .standard: "Standard"
        case .expanded: "Expanded"
        case .unlimited: "Unlimited"
        }
    }

    /// Regulation marks legal in Standard (H-series onward; E/F/G rotated out).
    /// Updated as upstream rotation announcements land.
    public static let standardLegalMarks: Set<String> = ["H", "I", "J"]

    /// Regulation marks known to be legal in Expanded: every mark issued so
    /// far (D onward), since Expanded does not rotate. Cards printed before
    /// regulation marks existed (Black & White / XY / Sun & Moon era) carry
    /// no mark in the model, so mark-based checks cannot prove them
    /// Expanded-legal; ban lists are not modelled yet either. Updated
    /// alongside `standardLegalMarks` when a new mark is announced.
    public static let expandedLegalMarks: Set<String> = ["D", "E", "F", "G", "H", "I", "J"]
}

public struct DeckCard: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public let variantID: PokemonCard.ID
    public let functionalCardID: String
    public let deckLimitID: String
    public let section: DeckSection
    public var quantity: Int

    public init(
        id: UUID = UUID(),
        variantID: PokemonCard.ID,
        functionalCardID: String,
        deckLimitID: String,
        section: DeckSection,
        quantity: Int
    ) {
        self.id = id
        self.variantID = variantID
        self.functionalCardID = functionalCardID
        self.deckLimitID = deckLimitID
        self.section = section
        self.quantity = quantity
    }
}

public struct Deck: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public var name: String
    public var cards: [DeckCard]
    public var unresolvedImportLines: [DeckImportLine]

    public init(
        id: UUID = UUID(),
        name: String,
        cards: [DeckCard] = [],
        unresolvedImportLines: [DeckImportLine] = []
    ) {
        self.id = id
        self.name = name
        self.cards = cards
        self.unresolvedImportLines = unresolvedImportLines
    }

    public var totalCardsCount: Int {
        cards.reduce(0) { $0 + $1.quantity }
    }

    public var pokemonCount: Int { countCards(in: .pokemon) }
    public var trainerCount: Int { countCards(in: .trainer) }
    public var energyCount: Int { countCards(in: .energy) }

    private func countCards(in section: DeckSection) -> Int {
        cards.filter { $0.section == section }.reduce(0) { $0 + $1.quantity }
    }
}

public enum DeckCopyLimit: Sendable, Hashable, Codable {
    case unlimited
    case maximum(Int)
}

public enum DeckValidationIssue: Sendable, Hashable, Codable {
    case invalidTotalCards(current: Int, expected: Int)
    case tooManyCopies(deckLimitID: String, quantity: Int, maximum: Int)
    case tooManyAceSpec(quantity: Int, maximum: Int)
    case tooManyRadiant(quantity: Int, maximum: Int)
    case unresolvedVariant(variantID: PokemonCard.ID)
    case illegalInFormat(cardName: String, regulationMark: String?)
}
