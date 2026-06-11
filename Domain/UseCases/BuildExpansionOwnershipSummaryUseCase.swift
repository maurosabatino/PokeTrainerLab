import Foundation

struct BuildExpansionOwnershipSummaryUseCase {
    func execute(
        set: CardSet,
        cards: [PokemonCard],
        metadata: ExpansionComputedMetadata,
        ownerships: [CardOwnership]
    ) -> ExpansionOwnershipSummary {
        let ownedVariantIDs = Set(
            ownerships
                .filter(\.isOwned)
                .map(\.variantID)
        )

        let ownedMasterVariantsCount = Set(
            cards
                .map(\.identity.variantID)
                .filter { ownedVariantIDs.contains($0) }
        ).count

        let ownedRegularSlotIDs = Set(
            cards
                .filter { ownedVariantIDs.contains($0.identity.variantID) }
                .map { card in
                    CollectionSlotIdentity(
                        setCode: card.setCode,
                        collectorNumber: card.collectorNumber.full,
                        functionalCardID: card.identity.functionalCardID
                    ).rawValue
                }
        )

        return ExpansionOwnershipSummary(
            setID: set.id,
            ownedRegularSlotsCount: ownedRegularSlotIDs.count,
            totalRegularSlotsCount: metadata.regularSlotsCount,
            ownedMasterVariantsCount: ownedMasterVariantsCount,
            totalMasterVariantsCount: metadata.masterVariantsCount
        )
    }
}
