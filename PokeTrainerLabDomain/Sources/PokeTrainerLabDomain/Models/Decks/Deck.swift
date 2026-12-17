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
    /// far (D onward), since Expanded does not rotate. Updated alongside
    /// `standardLegalMarks` when a new mark is announced; an unlisted mark
    /// is `unknown`, never silently legal.
    public static let expandedLegalMarks: Set<String> = ["D", "E", "F", "G", "H", "I", "J"]

    /// Marks that rotate out at the next Standard rotation: the oldest
    /// currently legal mark. Derived, so a rotation update only edits
    /// `standardLegalMarks`.
    public static var nextRotationMarks: Set<String> {
        standardLegalMarks.min().map { [$0] } ?? []
    }

    /// Set-code prefixes from the Expanded era (Black & White onward).
    /// Pre-regulation-mark printings carry no mark, so the set code is the
    /// only era signal in the model. Prefixes are matched against the
    /// lowercased TCGDex/Malie set code (`bw7`, `sm12`, `sv10`, `me01`).
    public static let expandedEraSetCodePrefixes = [
        "bw", "xy", "sm", "swsh", "sv", "me", "cel", "pgo"
    ]

    /// Set-code prefixes that predate Expanded (Base Set through
    /// HeartGold & SoulSilver). A printing from one of these sets is
    /// provably not Expanded-legal.
    public static let preExpandedSetCodePrefixes = [
        "base", "gym", "neo", "ecard", "dp", "pl", "hgss"
    ]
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
        Int.saturatedSum(cards.map(\.quantity))
    }

    public var pokemonCount: Int { countCards(in: .pokemon) }
    public var trainerCount: Int { countCards(in: .trainer) }
    public var energyCount: Int { countCards(in: .energy) }

    private func countCards(in section: DeckSection) -> Int {
        Int.saturatedSum(cards.filter { $0.section == section }.map(\.quantity))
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
