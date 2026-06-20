import Foundation

public struct BuildCollectionOwnershipSummaryUseCase: Sendable {
    public init() {}

    public func execute(ownerships: [CardOwnership]) -> CollectionOwnershipSummary {
        let ownedOwnerships = ownerships.filter(\.isOwned)
        return CollectionOwnershipSummary(
            ownedVariantsCount: ownedOwnerships.count,
            totalOwnedCopiesCount: ownedOwnerships.reduce(0) { $0 + $1.copiesCount }
        )
    }
}

public struct BuildExpansionMetadataUseCase: Sendable {
    public init() {}

    public func execute(set: CardSet, cards: [PokemonCard]) -> ExpansionComputedMetadata {
        let regularSlotIDs = Set(
            cards.map { card in
                CollectionSlotIdentity(
                    setCode: card.setCode,
                    collectorNumber: card.collectorNumber.full,
                    functionalCardID: card.identity.functionalCardID
                ).rawValue
            }
        )
        let variantIDs = Set(cards.map(\.identity.variantID))

        return ExpansionComputedMetadata(
            setID: set.id,
            setHash: set.hash,
            regularSlotsCount: regularSlotIDs.count,
            masterVariantsCount: variantIDs.count
        )
    }
}

public struct BuildExpansionOwnershipSummaryUseCase: Sendable {
    public init() {}

    public func execute(
        set: CardSet,
        cards: [PokemonCard],
        metadata: ExpansionComputedMetadata,
        ownerships: [CardOwnership]
    ) -> ExpansionOwnershipSummary {
        let ownedVariantIDs = Set(ownerships.filter(\.isOwned).map(\.variantID))
        let ownedMasterVariantsCount = Set(
            cards.map(\.identity.variantID).filter { ownedVariantIDs.contains($0) }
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

public struct CardSlotOwnershipSummaryUseCase: Sendable {
    public init() {}

    public func execute(
        slot: CardCollectionSlot,
        ownershipsByVariantID: [String: CardOwnership]
    ) -> CardCollectionSlotOwnershipSummary {
        let ownedVariantSummaries = slot.variants
            .compactMap { card in ownershipsByVariantID[card.identity.variantID] }
            .filter(\.isOwned)

        let ownedVariantsCount = Set(ownedVariantSummaries.map(\.variantID)).count
        let totalOwnedCopiesCount = ownedVariantSummaries.reduce(0) { $0 + $1.copiesCount }

        return CardCollectionSlotOwnershipSummary(
            slotID: slot.id,
            ownedVariantsCount: ownedVariantsCount,
            totalVariantsCount: slot.variantsCount,
            totalOwnedCopiesCount: totalOwnedCopiesCount
        )
    }
}
