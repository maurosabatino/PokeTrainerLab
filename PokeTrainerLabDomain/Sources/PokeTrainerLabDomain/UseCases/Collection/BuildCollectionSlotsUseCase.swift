import Foundation

/// Groups cards by their physical-printing slot so the UI shows one tile per
/// printing (with foil/non-foil variants nested inside). Improved over the
/// original: §5.5 force-subscript on `variants[0]` replaced with explicit
/// unreachable since `Dictionary(grouping:)` guarantees non-empty groups.
public struct BuildCollectionSlotsUseCase: Sendable {
    public init() {}

    public func execute(cards: [PokemonCard]) -> [CardCollectionSlot] {
        let groupedCards = Dictionary(grouping: cards) { card in
            CollectionSlotIdentity(
                setCode: card.setCode,
                collectorNumber: card.collectorNumber.full,
                functionalCardID: card.identity.functionalCardID
            )
        }
        return groupedCards
            .compactMap { identity, variants -> CardCollectionSlot? in
                let sortedVariants = sortVariants(variants)
                // Dictionary(grouping:) only produces non-empty value arrays, but use
                // .first + guard to avoid unsafe subscripting even if the invariant changes.
                guard let representative = sortedVariants.first else { return nil }
                return CardCollectionSlot(
                    identity: identity,
                    representativeCard: representative,
                    variants: sortedVariants
                )
            }
            .sorted { lhs, rhs in
                let a = lhs.representativeCard, b = rhs.representativeCard
                if a.setCode != b.setCode { return a.setCode < b.setCode }
                if a.collectorNumber.precedes(b.collectorNumber) { return true }
                if b.collectorNumber.precedes(a.collectorNumber) { return false }
                return (a.name, a.identity.variantID) < (b.name, b.identity.variantID)
            }
    }

    // MARK: - Helpers

    private func sortVariants(_ variants: [PokemonCard]) -> [PokemonCard] {
        variants.sorted { lhs, rhs in
            let a = lhs.foil?.sortPriority ?? 0, b = rhs.foil?.sortPriority ?? 0
            return a == b ? lhs.identity.variantID < rhs.identity.variantID : a < b
        }
    }

}
