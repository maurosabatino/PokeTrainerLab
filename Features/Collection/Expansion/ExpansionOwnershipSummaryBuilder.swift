import Foundation
import PokeTrainerLabDomain

/// Builds expansion- and slot-level ownership summaries from the domain use
/// cases, extracted from `ExpansionViewModel` so the ViewModel only owns
/// state and actions.
struct ExpansionOwnershipSummaryBuilder: Sendable {
    let buildExpansionMetadataUseCase: BuildExpansionMetadataUseCase
    let buildExpansionOwnershipSummaryUseCase: BuildExpansionOwnershipSummaryUseCase
    let buildSlotOwnershipSummaryUseCase: CardSlotOwnershipSummaryUseCase

    func expansionSummary(
        set: CardSet,
        cards: [PokemonCard],
        ownerships: [CardOwnership]
    ) -> ExpansionOwnershipSummary {
        let metadata = buildExpansionMetadataUseCase.execute(set: set, cards: cards)
        return buildExpansionOwnershipSummaryUseCase.execute(
            set: set,
            cards: cards,
            metadata: metadata,
            ownerships: ownerships
        )
    }

    func slotSummaries(
        slots: [CardCollectionSlot],
        ownershipsByVariantID: [String: CardOwnership]
    ) -> [String: CardCollectionSlotOwnershipSummary] {
        Dictionary(
            uniqueKeysWithValues: slots.map { slot in
                let summary = buildSlotOwnershipSummaryUseCase.execute(
                    slot: slot,
                    ownershipsByVariantID: ownershipsByVariantID
                )
                return (slot.id, summary)
            }
        )
    }
}
