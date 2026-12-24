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
        execute(set: set, summaries: cards.map(CardSummary.init(card:)))
    }

    public func execute(set: CardSet, summaries: [CardSummary]) -> ExpansionComputedMetadata {
        let regularSlotIDs = Set(
            summaries.map { card in
                CollectionSlotIdentity(
                    setCode: card.setCode,
                    collectorNumber: card.collectorNumber.full,
                    functionalCardID: card.identity.functionalCardID
                ).rawValue
            }
        )
        let variantIDs = Set(summaries.map(\.identity.variantID))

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
        return execute(
            set: set,
            ownedCards: cards.filter { ownedVariantIDs.contains($0.identity.variantID) }.map(CardSummary.init(card:)),
            metadata: metadata
        )
    }

    public func execute(
        set: CardSet, ownedCards: [CardSummary], metadata: ExpansionComputedMetadata
    ) -> ExpansionOwnershipSummary {
        let ownedMasterVariantsCount = Set(ownedCards.map(\.identity.variantID)).count
        let ownedRegularSlotIDs = Set(ownedCards.map { card in
            CollectionSlotIdentity(
                setCode: card.setCode,
                collectorNumber: card.collectorNumber.full,
                functionalCardID: card.identity.functionalCardID
            ).rawValue
        })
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
