import Foundation

/// Compares deck composition against ownership counts at the `deckLimitID`
/// level. Identity confusion would over- or under-count copies, so we group on
/// the same key deck validation uses.
public struct AnalyzeDeckGapUseCase: Sendable {
    public init() {}

    public func execute(
        deck: Deck,
        ownerships: [CardOwnership],
        cardsByVariantID: [String: PokemonCard],
        loans: [CardLoan] = [],
        legality: DeckPrintingLegality? = nil
    ) -> DeckGapAnalysis {
        let baseline = execute(
            deck: deck,
            ownerships: ownerships,
            summariesByVariantID: cardsByVariantID.mapValues(CardSummary.init(card:)),
            loans: loans
        )
        guard let legality else { return baseline }
        return checkedPokemonAvailability(
            baseline, deck: deck, ownerships: ownerships, catalog: cardsByVariantID, legality: legality
        )
    }

    /// Summary variant: gap analysis only needs identity and name, so
    /// callers with a lightweight catalog projection never decode the
    /// full card payloads.
    /// Loan-aware (v1.3): outstanding lent-out copies are unavailable
    /// and borrowed-in copies complete the deck without entering
    /// ownership. The default empty `loans` keeps the pre-v1.3
    /// ownership-only behaviour for callers that cannot load loans.
    public func execute(
        deck: Deck,
        ownerships: [CardOwnership],
        summariesByVariantID: [String: CardSummary],
        loans: [CardLoan] = []
    ) -> DeckGapAnalysis {
        let cardsByVariantID = summariesByVariantID
        let ownedByDeckLimitID = buildOwnedByDeckLimitID(
            ownerships: ownerships,
            cardsByVariantID: cardsByVariantID
        )

        let availability = LoanAvailability(loans: loans)
        let groupedDeckCards = Dictionary(grouping: deck.cards, by: \.deckLimitID)

        let gaps = groupedDeckCards
            .map { deckLimitID, deckCards -> CardGap in
                let required = Int.saturatedSum(deckCards.map(\.quantity))
                let owned = ownedByDeckLimitID[deckLimitID] ?? 0
                let name = deckCards.compactMap { cardsByVariantID[$0.variantID]?.name }.first ?? deckLimitID
                return CardGap(
                    deckLimitID: deckLimitID, name: name, required: required, owned: owned,
                    lentOut: availability.lentOut(deckLimitID: deckLimitID),
                    borrowedIn: availability.borrowedIn(deckLimitID: deckLimitID),
                    available: availability.available(deckLimitID: deckLimitID, owned: owned)
                )
            }
            .sorted { $0.name < $1.name }

        return DeckGapAnalysis(gaps: gaps)
    }

    private struct MechanicsGroup {
        let source: PokemonCard
        var printingIDs: Set<PokemonCard.ID>
        var required: Int
        var owned = 0
    }

    private func checkedPokemonAvailability(
        _ baseline: DeckGapAnalysis, deck: Deck, ownerships: [CardOwnership],
        catalog: [String: PokemonCard], legality: DeckPrintingLegality
    ) -> DeckGapAnalysis {
        let byFamily = Dictionary(grouping: deck.cards, by: \.deckLimitID)
        let ownedByFamily = Dictionary(grouping: ownerships.dictionaryByVariantID().values.compactMap { row in
            guard row.isOwned, let card = catalog[row.variantID], card.cardType == .pokemon,
                  legality.isLegal(card) else { return nil as OwnedAlternativePrinting? }
            let count = row.internationalDeckCopies(catalogLanguage: card.language)
            guard count > 0 else { return nil }
            return OwnedAlternativePrinting(card: card, ownedCopies: count)
        }, by: \.card.identity.deckLimitID)
        let gaps = baseline.gaps.map { gap -> CardGap in
            let rows = byFamily[gap.deckLimitID] ?? []
            var groups = pokemonGroups(rows: rows, catalog: catalog)
            guard !groups.isEmpty else { return gap }
            for printing in ownedByFamily[gap.deckLimitID] ?? [] {
                // Exact printing first; any copy can satisfy at most one group.
                let match = groups.firstIndex { $0.printingIDs.contains(printing.card.id) }
                    ?? groups.firstIndex { DeckPrintingLegality.canSubstitute(printing.card, for: $0.source) }
                if let match { groups[match].owned = groups[match].owned.saturatedAdding(printing.ownedCopies) }
            }
            if groups.count == 1, rows.allSatisfy({ catalog[$0.variantID] != nil }) {
                return CardGap(
                    deckLimitID: gap.deckLimitID, name: gap.name, required: gap.required, owned: groups[0].owned,
                    lentOut: gap.lentOut, borrowedIn: gap.borrowedIn
                )
            }
            // Old loans are family-level; do not claim a particular printing's
            // gap is covered without enough evidence to allocate the loan.
            let usable = Int.saturatedSum(groups.map { min($0.required, $0.owned) })
            return CardGap(
                deckLimitID: gap.deckLimitID, name: gap.name, required: gap.required, owned: usable,
                lentOut: gap.lentOut, borrowedIn: gap.borrowedIn, available: max(0, usable - gap.lentOut)
            )
        }
        return DeckGapAnalysis(gaps: gaps)
    }

    private func pokemonGroups(rows: [DeckCard], catalog: [String: PokemonCard]) -> [MechanicsGroup] {
        var groups: [MechanicsGroup] = []
        for row in rows {
            guard let source = catalog[row.variantID], source.cardType == .pokemon else { continue }
            if let index = groups.firstIndex(where: { DeckPrintingLegality.canSubstitute(source, for: $0.source) }) {
                groups[index].printingIDs.insert(row.variantID)
                groups[index].required = groups[index].required.saturatedAdding(max(0, row.quantity))
            } else {
                groups.append(MechanicsGroup(source: source, printingIDs: [row.variantID], required: max(0, row.quantity)))
            }
        }
        return groups
    }

    private func buildOwnedByDeckLimitID(
        ownerships: [CardOwnership],
        cardsByVariantID: [String: CardSummary]
    ) -> [String: Int] {
        var result: [String: Int] = [:]
        for ownership in ownerships where ownership.isOwned {
            guard let card = cardsByVariantID[ownership.variantID] else { continue }
            let key = card.identity.deckLimitID
            result[key] = (result[key] ?? 0).saturatedAdding(ownership.internationalDeckCopies(catalogLanguage: card.language))
        }
        return result
    }
}
