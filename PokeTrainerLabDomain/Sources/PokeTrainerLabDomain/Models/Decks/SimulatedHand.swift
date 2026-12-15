import Foundation

/// Whether a drawn copy can start the game as the Active Pokémon.
///
/// The catalog stores the evolution stage as a free-form string
/// (`PokemonDetails.stage`, e.g. "BASIC", "STAGE1", "VMAX"), so only the
/// values that unambiguously mean Basic or evolved are classified as such.
/// Anything else (missing stage, "V", "EX", "GX", … — a V/ex/GX can be a
/// Basic or an evolution) stays `.unknown` instead of guessing.
public enum BasicPokemonStatus: Sendable, Hashable, Codable {
    case basic
    case nonBasic
    case unknown
}

/// One physical copy drawn in a hand simulation. Copies of the same printing
/// share `variantID`; copies of equivalent printings share `deckLimitID`.
public struct SimulatedHandCard: Sendable, Hashable, Codable {
    public let variantID: PokemonCard.ID
    public let deckLimitID: String
    public let name: String
    public let setAbbreviation: String
    public let collectorNumber: String
    public let section: DeckSection
    public let basicStatus: BasicPokemonStatus

    public init(
        variantID: PokemonCard.ID,
        deckLimitID: String,
        name: String,
        setAbbreviation: String,
        collectorNumber: String,
        section: DeckSection,
        basicStatus: BasicPokemonStatus
    ) {
        self.variantID = variantID
        self.deckLimitID = deckLimitID
        self.name = name
        self.setAbbreviation = setAbbreviation
        self.collectorNumber = collectorNumber
        self.section = section
        self.basicStatus = basicStatus
    }
}

/// Copies of one printing grouped for display, in section then name order.
public struct SimulatedHandCardGroup: Sendable, Hashable, Identifiable {
    public let card: SimulatedHandCard
    public let count: Int

    public var id: PokemonCard.ID { card.variantID }

    public init(card: SimulatedHandCard, count: Int) {
        self.card = card
        self.count = count
    }
}

/// Result of shuffling a deck and drawing an opening hand: the hand plus the
/// remaining deck in draw order, so further draws need no reshuffle.
/// Prize cards are not modelled.
public struct HandSimulation: Sendable, Hashable {
    public let hand: [SimulatedHandCard]
    public let remainingDeck: [SimulatedHandCard]

    public init(hand: [SimulatedHandCard], remainingDeck: [SimulatedHandCard]) {
        self.hand = hand
        self.remainingDeck = remainingDeck
    }

    public var deckSize: Int { hand.count + remainingDeck.count }

    public var basicPokemonCount: Int {
        hand.filter { $0.basicStatus == .basic }.count
    }

    public var hasBasicPokemon: Bool { basicPokemonCount > 0 }

    /// True only when the hand certainly contains no Basic Pokémon: every
    /// drawn copy is known to be non-Basic. An ambiguous stage never counts
    /// as a mulligan.
    public var isMulligan: Bool {
        !hand.isEmpty && hand.allSatisfy { $0.basicStatus == .nonBasic }
    }

    /// No confirmed Basic, but at least one copy has an ambiguous stage, so
    /// the hand cannot be declared a mulligan from catalog data alone.
    public var basicStatusIsAmbiguous: Bool {
        !hasBasicPokemon && hand.contains { $0.basicStatus == .unknown }
    }

    public var canDrawNext: Bool { !remainingDeck.isEmpty }

    /// Moves the top card of the remaining deck into the hand. Returns the
    /// same simulation when the deck is exhausted.
    public func drawingNext() -> HandSimulation {
        guard let next = remainingDeck.first else { return self }
        return HandSimulation(hand: hand + [next], remainingDeck: Array(remainingDeck.dropFirst()))
    }

    public var groupedHand: [SimulatedHandCardGroup] {
        let sectionOrder: [DeckSection] = [.pokemon, .trainer, .energy, .unknown]
        let grouped = Dictionary(grouping: hand, by: \.variantID)
        return grouped.values
            .compactMap { copies in copies.first.map { SimulatedHandCardGroup(card: $0, count: copies.count) } }
            .sorted { lhs, rhs in
                let lhsSection = sectionOrder.firstIndex(of: lhs.card.section) ?? sectionOrder.count
                let rhsSection = sectionOrder.firstIndex(of: rhs.card.section) ?? sectionOrder.count
                if lhsSection != rhsSection { return lhsSection < rhsSection }
                return lhs.card.name < rhs.card.name
            }
    }
}
