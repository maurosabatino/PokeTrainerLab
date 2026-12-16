import Foundation

/// For each deck card, finds the other printings the user owns that share its
/// `deckLimitID` — "I have the Supporter in MEG, can I play it?".
///
/// Rules:
/// - Alternatives must be owned (`copiesCount > 0`); printings that exist in
///   the catalog but are not owned are excluded.
/// - Printings already in the deck list are excluded: they are not
///   alternatives, they are already being played.
/// - Basic Energy is excluded on both sides: copies are unlimited and any
///   printing is interchangeable, so listing alternatives is only noise.
///   Special Energy is copy-limited and keeps its alternatives.
public struct FindOwnedAlternativePrintingsUseCase: Sendable {
    public init() {}

    public func execute(
        deck: Deck,
        ownerships: [CardOwnership],
        cardsByVariantID: [String: PokemonCard]
    ) -> [DeckCardAlternativePrintings] {
        let deckVariantIDs = Set(deck.cards.map(\.variantID))
        let ownedByDeckLimitID = buildOwnedAlternativesByDeckLimitID(
            ownerships: ownerships,
            cardsByVariantID: cardsByVariantID,
            excluding: deckVariantIDs
        )

        return deck.cards.compactMap { deckCard in
            if let card = cardsByVariantID[deckCard.variantID], isBasicEnergy(card) {
                return nil
            }
            guard let alternatives = ownedByDeckLimitID[deckCard.deckLimitID],
                  !alternatives.isEmpty
            else { return nil }
            return DeckCardAlternativePrintings(
                deckCardID: deckCard.id,
                deckLimitID: deckCard.deckLimitID,
                alternatives: alternatives
            )
        }
    }

    private func buildOwnedAlternativesByDeckLimitID(
        ownerships: [CardOwnership],
        cardsByVariantID: [String: PokemonCard],
        excluding deckVariantIDs: Set<String>
    ) -> [String: [OwnedAlternativePrinting]] {
        var copiesByVariantID: [String: Int] = [:]
        for ownership in ownerships where ownership.isOwned {
            copiesByVariantID[ownership.variantID, default: 0] += ownership.copiesCount
        }

        var result: [String: [OwnedAlternativePrinting]] = [:]
        for (variantID, copies) in copiesByVariantID {
            guard !deckVariantIDs.contains(variantID),
                  let card = cardsByVariantID[variantID],
                  !isBasicEnergy(card)
            else { continue }
            let alternative = OwnedAlternativePrinting(card: card, ownedCopies: copies)
            result[card.identity.deckLimitID, default: []].append(alternative)
        }
        return result.mapValues { $0.sorted(by: areInDisplayOrder) }
    }

    private func isBasicEnergy(_ card: PokemonCard) -> Bool {
        card.cardType == .energy && card.energyDetails?.kind == .basic
    }

    private func areInDisplayOrder(
        _ lhs: OwnedAlternativePrinting,
        _ rhs: OwnedAlternativePrinting
    ) -> Bool {
        if lhs.card.setAbbreviation != rhs.card.setAbbreviation {
            return lhs.card.setAbbreviation < rhs.card.setAbbreviation
        }
        let lhsNumber = lhs.card.collectorNumber.numeric ?? Int.max
        let rhsNumber = rhs.card.collectorNumber.numeric ?? Int.max
        if lhsNumber != rhsNumber {
            return lhsNumber < rhsNumber
        }
        return lhs.card.id < rhs.card.id
    }
}
