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
        cardsByVariantID: [String: PokemonCard],
        legality: DeckPrintingLegality? = nil
    ) -> [DeckCardAlternativePrintings] {
        let deckVariantIDs = Set(deck.cards.map(\.variantID))
        let ownedByDeckLimitID = buildOwnedAlternativesByDeckLimitID(
            ownerships: ownerships,
            cardsByVariantID: cardsByVariantID,
            excluding: deckVariantIDs
        )

        let ownedByArchetype = Dictionary(grouping: ownedByDeckLimitID.values.joined().filter {
            $0.card.identity.archetypeID != nil
        }, by: { $0.card.identity.archetypeID ?? "" })
        var shown: Set<PokemonCard.ID> = []
        return deck.cards.compactMap { deckCard in
            let current = cardsByVariantID[deckCard.variantID]
            if let current, isBasicEnergy(current) { return nil }
            let candidates = ownedByDeckLimitID[deckCard.deckLimitID] ?? []
            let alternatives: [OwnedAlternativePrinting]
            if let legality {
                guard let current else { return nil }
                let family = current.identity.archetypeID.flatMap { ownedByArchetype[$0] } ?? []
                alternatives = (candidates + family).sorted(by: areInDisplayOrder).filter {
                    DeckPrintingLegality.canSubstitute($0.card, for: current)
                        && legality.isLegal($0.card) && shown.insert($0.card.id).inserted
                }
            } else {
                alternatives = candidates
            }
            guard !alternatives.isEmpty else { return nil }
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
        for ownership in ownerships.dictionaryByVariantID().values where ownership.isOwned {
            guard let card = cardsByVariantID[ownership.variantID] else { continue }
            copiesByVariantID[ownership.variantID] = ownership.internationalDeckCopies(catalogLanguage: card.language)
        }

        var result: [String: [OwnedAlternativePrinting]] = [:]
        for (variantID, copies) in copiesByVariantID {
            guard copies > 0, !deckVariantIDs.contains(variantID),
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
