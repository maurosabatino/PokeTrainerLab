import Foundation

struct BuildCollectionSlotsUseCase {
    func execute(cards: [PokemonCard]) -> [CardCollectionSlot] {
        let groupedCards = Dictionary(grouping: cards) { card in
            CollectionSlotIdentity(
                setCode: card.setCode,
                collectorNumber: card.collectorNumber.full,
                functionalCardID: card.identity.functionalCardID
            )
        }

        return groupedCards
            .map { identity, variants in
                CardCollectionSlot(
                    identity: identity,
                    representativeCard: representativeCard(from: variants),
                    variants: sortVariants(variants)
                )
            }
            .sorted { lhs, rhs in
                sortKey(for: lhs.representativeCard) < sortKey(for: rhs.representativeCard)
            }
    }

    private func representativeCard(from variants: [PokemonCard]) -> PokemonCard {
        sortVariants(variants).first ?? variants[0]
    }

    private func sortVariants(_ variants: [PokemonCard]) -> [PokemonCard] {
        variants.sorted { lhs, rhs in
            variantPriority(lhs) < variantPriority(rhs)
        }
    }

    private func variantPriority(_ card: PokemonCard) -> Int {
        guard let foil = card.foil else {
            return 0
        }

        if foil.isReverse {
            return 10
        }

        if foil.isEtched {
            return 20
        }

        if foil.isRainbow {
            return 30
        }

        if foil.isAceFoil {
            return 40
        }

        return 50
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
