import Foundation

/// Shuffles the physical copies of a deck and draws an opening hand.
///
/// Every `DeckCard` quantity is expanded into that many copies, so printings
/// of the same `deckLimitID` are drawn in proportion to their quantities.
/// Copies whose variant is missing from the catalog still take part in the
/// draw (named by `deckLimitID`, like gap analysis) with an unknown Basic
/// status when their section is Pokémon. Decks smaller than the hand size
/// simply draw the whole deck; nothing crashes on empty or invalid input.
public struct SimulateHandUseCase: Sendable {
    public static let openingHandSize = 7

    public init() {}

    /// Draws with the system generator: a fresh shuffle on every call.
    public func execute(
        deck: Deck,
        cardsByVariantID: [String: PokemonCard],
        handSize: Int = SimulateHandUseCase.openingHandSize
    ) -> HandSimulation {
        var generator = SystemRandomNumberGenerator()
        return execute(deck: deck, cardsByVariantID: cardsByVariantID, handSize: handSize, using: &generator)
    }

    /// Draws with an injected generator, so tests can seed the shuffle.
    public func execute<G: RandomNumberGenerator>(
        deck: Deck,
        cardsByVariantID: [String: PokemonCard],
        handSize: Int = SimulateHandUseCase.openingHandSize,
        using generator: inout G
    ) -> HandSimulation {
        let copies = deck.cards.flatMap { deckCard in
            Array(
                repeating: simulatedCard(for: deckCard, cardsByVariantID: cardsByVariantID),
                count: max(deckCard.quantity, 0)
            )
        }
        let shuffled = copies.shuffled(using: &generator)
        let drawnCount = min(max(handSize, 0), shuffled.count)
        return HandSimulation(
            hand: Array(shuffled.prefix(drawnCount)),
            remainingDeck: Array(shuffled.dropFirst(drawnCount))
        )
    }

    private func simulatedCard(
        for deckCard: DeckCard,
        cardsByVariantID: [String: PokemonCard]
    ) -> SimulatedHandCard {
        let card = cardsByVariantID[deckCard.variantID]
        return SimulatedHandCard(
            variantID: deckCard.variantID,
            deckLimitID: deckCard.deckLimitID,
            name: card?.name ?? deckCard.deckLimitID,
            setAbbreviation: card?.setAbbreviation ?? "",
            collectorNumber: card?.collectorNumber.full ?? "",
            section: deckCard.section,
            basicStatus: basicStatus(of: card, section: deckCard.section)
        )
    }

    private func basicStatus(of card: PokemonCard?, section: DeckSection) -> BasicPokemonStatus {
        guard let card else {
            // Unknown printing: only the deck section is known.
            return section == .pokemon || section == .unknown ? .unknown : .nonBasic
        }
        guard card.cardType == .pokemon else { return .nonBasic }
        switch card.pokemonDetails?.stage?.uppercased() {
        case "BASIC":
            return .basic
        case "STAGE1", "STAGE 1", "STAGE_1", "STAGE2", "STAGE 2", "STAGE_2", "VMAX", "VSTAR":
            return .nonBasic
        default:
            return .unknown
        }
    }
}
