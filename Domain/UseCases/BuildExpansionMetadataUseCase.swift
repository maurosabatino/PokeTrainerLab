import Foundation

struct BuildExpansionMetadataUseCase {
    func execute(
        set: CardSet,
        cards: [PokemonCard]
    ) -> ExpansionComputedMetadata {
        let regularSlotIDs = Set(
            cards.map { card in
                CollectionSlotIdentity(
                    setCode: card.setCode,
                    collectorNumber: card.collectorNumber.full,
                    functionalCardID: card.identity.functionalCardID
                ).rawValue
            }
        )

        let variantIDs = Set(
            cards.map(\.identity.variantID)
        )

        return ExpansionComputedMetadata(
            setID: set.id,
            setHash: set.hash,
            regularSlotsCount: regularSlotIDs.count,
            masterVariantsCount: variantIDs.count,
            releaseDate: nil
        )
    }
}
