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
                sortKey(for: lhs.representativeCard) < sortKey(for: rhs.representativeCard)
            }
    }

    // MARK: - Helpers

    private func sortVariants(_ variants: [PokemonCard]) -> [PokemonCard] {
        variants.sorted { lhs, rhs in
            (lhs.foil?.sortPriority ?? 0) < (rhs.foil?.sortPriority ?? 0)
        }
    }

    private func sortKey(for card: PokemonCard) -> String {
        [
            card.setCode,
            String(format: "%05d", card.collectorNumber.numeric ?? Int.max),
            card.collectorNumber.full,
            card.name
        ]
        .joined(separator: "_")
    }
}
