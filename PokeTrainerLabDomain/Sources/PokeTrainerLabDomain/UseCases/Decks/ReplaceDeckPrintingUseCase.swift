import Foundation

/// An exact printing, never an aggregated card-name or marketplace product.
public struct DeckReplacementCandidate: Sendable, Hashable, Identifiable {
    public let card: PokemonCard
    /// nil when ownership has not been loaded. Not the same as zero copies.
    public let ownedCopies: Int?
    public let copiesInDeck: Int
    public let availableOwnedCopies: Int?
    public let maximumQuantity: Int
    public var id: String { card.id }
}

public enum DeckReplacementResult: Sendable, Hashable {
    case updated(Deck)
    case sourceNotFound
    case invalidQuantity
    case ineligiblePrinting
    case copyLimitReached
}

/// Shared by the phone and desktop deck editors. Replacing N copies is one
/// value transformation; the caller saves the final draft once (not remove + add writes).
public struct ReplaceDeckPrintingUseCase: Sendable {
    public init() {}

    public func candidates(
        for entry: DeckCard, in deck: Deck, catalog: [PokemonCard],
        ownership: [String: CardOwnership]?, loans: [CardLoan] = [],
        legality: DeckPrintingLegality
    ) -> [DeckReplacementCandidate] {
        guard let current = deck.cards.first(where: { $0.id == entry.id }),
              let source = catalog.first(where: { $0.id == current.variantID }) else { return [] }
        var seen = Set<String>()
        return catalog.compactMap { target -> DeckReplacementCandidate? in
            guard seen.insert(target.id).inserted, target.id != source.id,
                  equivalent(target, source), legality.isLegal(target) else { return nil }
            let maximum = maximumQuantity(for: target, replacing: current, in: deck)
            guard maximum > 0 else { return nil }
            let inDeck = copies(of: target.id, in: deck)
            let owned = ownership.map { $0[target.id]?.internationalDeckCopies(catalogLanguage: target.language) ?? 0 }
            let lent = Int.saturatedSum(loans.lazy.filter { $0.variantID == target.id && $0.direction == .lentOut }.map(\.outstandingQuantity))
            return DeckReplacementCandidate(card: target, ownedCopies: owned, copiesInDeck: inDeck,
                                            availableOwnedCopies: owned.map { max(0, $0.saturatedSubtracting(inDeck).saturatedSubtracting(lent)) },
                                            maximumQuantity: maximum)
        }.sorted {
            let a = $0.availableOwnedCopies ?? 0, b = $1.availableOwnedCopies ?? 0
            if a != b { return a > b }
            if $0.card.setAbbreviation != $1.card.setAbbreviation { return $0.card.setAbbreviation < $1.card.setAbbreviation }
            if $0.card.collectorNumber != $1.card.collectorNumber { return $0.card.collectorNumber.precedes($1.card.collectorNumber) }
            return $0.id < $1.id
        }
    }

    public func execute(
        deck: Deck, sourceID: DeckCard.ID, targetID: String, quantity: Int,
        catalog: [PokemonCard], legality: DeckPrintingLegality
    ) -> DeckReplacementResult {
        guard let sourceIndex = deck.cards.firstIndex(where: { $0.id == sourceID }) else { return .sourceNotFound }
        let entry = deck.cards[sourceIndex]
        guard quantity > 0, quantity <= entry.quantity else { return .invalidQuantity }
        guard targetID != entry.variantID,
              let source = catalog.first(where: { $0.id == entry.variantID }),
              let target = catalog.first(where: { $0.id == targetID }),
              equivalent(target, source), legality.isLegal(target) else { return .ineligiblePrinting }
        var draft = deck
        if quantity == entry.quantity { draft.cards.remove(at: sourceIndex) }
        else { draft.cards[sourceIndex].quantity -= quantity }

        guard quantity <= maximumQuantity(for: target, replacing: entry, in: deck) else {
            return .copyLimitReached
        }
        if let index = draft.cards.firstIndex(where: { $0.variantID == targetID }) {
            let (newQuantity, overflow) = draft.cards[index].quantity.addingReportingOverflow(quantity)
            guard !overflow else { return .invalidQuantity }
            draft.cards[index].quantity = newQuantity
        } else {
            draft.cards.insert(DeckCard(variantID: target.id, functionalCardID: target.identity.functionalCardID,
                                        deckLimitID: target.identity.deckLimitID, section: entry.section,
                                        quantity: quantity), at: min(sourceIndex + (quantity == entry.quantity ? 0 : 1), draft.cards.count))
        }
        return .updated(draft)
    }

    /// Replacing the same card-name group leaves its total unchanged. A
    /// differently keyed equivalent must fit the destination group's limit.
    private func maximumQuantity(for target: PokemonCard, replacing entry: DeckCard, in deck: Deck) -> Int {
        guard target.identity.deckLimitID != entry.deckLimitID,
              case let .maximum(maximum) = ResolveDeckCopyLimitUseCase().execute(card: target) else {
            return max(0, entry.quantity)
        }
        let count = EditDeckCardsUseCase().copiesInDeck(deck, deckLimitID: target.identity.deckLimitID)
        return max(0, min(entry.quantity, maximum.saturatedSubtracting(count)))
    }

    private func copies(of variantID: String, in deck: Deck) -> Int {
        Int.saturatedSum(deck.cards.lazy.filter { $0.variantID == variantID }.map { max(0, $0.quantity) })
    }

    private func equivalent(_ candidate: PokemonCard, _ source: PokemonCard) -> Bool {
        // Basic Energy has a canonical type/name group and is interchangeable;
        // otherwise use the exact same mechanical predicate as deck legality.
        if candidate.energyDetails?.kind == .basic, source.energyDetails?.kind == .basic {
            return candidate.identity.deckLimitID == source.identity.deckLimitID
        }
        // Legality is checked by the injected format/policy; do not hardcode a region here.
        return FindCatalogPrintingsUseCase.isSamePhysicalPrinting(candidate, source)
            || CardReprintEquivalence.matches(source, candidate)
    }
}
