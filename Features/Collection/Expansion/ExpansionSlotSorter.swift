import Foundation
import PokeTrainerLabDomain

/// Pure slot ordering for the expansion grid, extracted from
/// `ExpansionViewModel` so the ViewModel only owns state and actions.
enum ExpansionSlotSorter {
    static func sort(_ slots: [CardCollectionSlot], mode: ExpansionSortMode) -> [CardCollectionSlot] {
        switch mode {
        case .collectorNumber:
            slots.sorted { lhs, rhs in
                precedes(lhs, rhs)
            }

        case .name:
            slots.sorted { lhs, rhs in
                lhs.representativeCard.name.localizedCaseInsensitiveCompare(
                    rhs.representativeCard.name
                ) == .orderedAscending
            }

        case .cardType:
            slots.sorted { lhs, rhs in
                if lhs.representativeCard.cardType == rhs.representativeCard.cardType {
                    return precedes(lhs, rhs)
                }

                return lhs.representativeCard.cardType.sortPriority < rhs.representativeCard.cardType.sortPriority
            }
        }
    }

    private static func precedes(_ lhs: CardCollectionSlot, _ rhs: CardCollectionSlot) -> Bool {
        let a = lhs.representativeCard.collectorNumber, b = rhs.representativeCard.collectorNumber
        if a.precedes(b) { return true }
        if b.precedes(a) { return false }
        return lhs.id < rhs.id
    }
}

/// Builds a cancellable presentation from immutable expansion snapshots.
enum ExpansionFiltering {
    struct Input: Sendable {
        let cards: [PokemonCard]
        let index: [PokemonCard.ID: CardSearchIndex]
        let binderSlots: [CardCollectionSlot]
        let cardFilter: CardFilter
        let competitiveIDs: Set<String>?
        let displayMode: CollectionDisplayMode
        let sort: ExpansionSortMode
        let ownershipFilter: ExpansionOwnershipFilter
        let ownerships: [String: CardOwnership]
        let ownedLanguage: CardLanguage?
        let catalogLanguage: CardLanguage
    }

    struct Output: Sendable {
        let cards: [PokemonCard]
        let slots: [CardCollectionSlot]
        let summaries: [String: CardCollectionSlotOwnershipSummary]
        let visibleIDs: Set<String>
        let ownedIDs: Set<String>
    }

    static func compute(
        _ input: Input,
        filter: FilterCardsUseCase,
        grouping: BuildCollectionSlotsUseCase,
        summaries: ExpansionOwnershipSummaryBuilder
    ) -> Output? {
        let interval = PerformanceSignpost.begin("ExpansionFilter")
        defer { PerformanceSignpost.end("ExpansionFilter", interval) }
        let unfiltered = input.competitiveIDs == nil && input.cardFilter.query.normalizedForSearch.isEmpty
            && input.cardFilter.cardTypes.isEmpty && input.cardFilter.tags.isEmpty
        let cards: [PokemonCard]
        let grouped: [CardCollectionSlot]
        if unfiltered {
            cards = input.cards
            grouped = input.binderSlots
        } else {
            guard let results = filter.execute(
                cards: input.cards, index: input.index, filter: input.cardFilter, limit: input.cards.count
            ) else { return nil }
            cards = results.cards.filter { input.competitiveIDs?.contains($0.identity.deckLimitID) ?? true }
            grouped = grouping.execute(cards: cards)
        }
        guard !Task.isCancelled else { return nil }
        let slots = input.displayMode == .regular ? grouped : grouped.flatMap(Self.separateSlot)
        let sorted = unfiltered && input.displayMode == .regular && input.sort == .collectorNumber
            ? slots : ExpansionSlotSorter.sort(slots, mode: input.sort)
        let ownedIDs = Set(input.binderSlots.lazy.filter {
            $0.variants.contains { input.ownerships[$0.id]?.isOwned == true }
        }.map(\.id))
        let visible = sorted.filter { slot in
            if let language = input.ownedLanguage,
               !slot.variants.contains(where: {
                   (input.ownerships[$0.id]?.copies(in: language, catalogLanguage: input.catalogLanguage) ?? 0) > 0
               }) { return false }
            switch input.ownershipFilter {
            case .all: return true
            case .owned: return slot.variants.contains { input.ownerships[$0.id]?.isOwned == true }
            case .missing: return !slot.variants.contains { input.ownerships[$0.id]?.isOwned == true }
            }
        }
        guard !Task.isCancelled else { return nil }
        return Output(
            cards: cards, slots: visible,
            summaries: summaries.slotSummaries(slots: visible, ownershipsByVariantID: input.ownerships),
            visibleIDs: Set(visible.map { Self.regularSlotIdentity($0.representativeCard).rawValue }),
            ownedIDs: ownedIDs
        )
    }

    private static func regularSlotIdentity(_ card: PokemonCard) -> CollectionSlotIdentity {
        CollectionSlotIdentity(
            setCode: card.setCode, collectorNumber: card.collectorNumber.full,
            functionalCardID: card.identity.functionalCardID
        )
    }

    private static func separateSlot(_ slot: CardCollectionSlot) -> [CardCollectionSlot] {
        slot.variants.map { card in
            CardCollectionSlot(
                identity: CollectionSlotIdentity(
                    setCode: slot.identity.setCode, collectorNumber: slot.identity.collectorNumber,
                    functionalCardID: card.identity.variantID
                ),
                representativeCard: card, variants: [card]
            )
        }
    }
}
