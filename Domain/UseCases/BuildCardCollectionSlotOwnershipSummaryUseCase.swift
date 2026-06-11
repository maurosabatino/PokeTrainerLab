import Foundation

struct BuildCardCollectionSlotOwnershipSummaryUseCase {
    func execute(
        slot: CardCollectionSlot,
        ownershipsByVariantID: [String: CardOwnership]
    ) -> CardCollectionSlotOwnershipSummary {
        let ownedVariantSummaries = slot.variants.compactMap { card in
            ownershipsByVariantID[card.identity.variantID]
        }
        .filter(\.isOwned)

        let ownedVariantsCount = Set(
            ownedVariantSummaries.map(\.variantID)
        ).count

        let totalOwnedCopiesCount = ownedVariantSummaries.reduce(0) { partialResult, ownership in
            partialResult + ownership.copiesCount
        }

        return CardCollectionSlotOwnershipSummary(
            slotID: slot.id,
            ownedVariantsCount: ownedVariantsCount,
            totalVariantsCount: slot.variantsCount,
            totalOwnedCopiesCount: totalOwnedCopiesCount
        )
    }
}
