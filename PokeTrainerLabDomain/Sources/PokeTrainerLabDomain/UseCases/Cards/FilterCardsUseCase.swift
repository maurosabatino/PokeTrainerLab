import Foundation

/// Filters cards using a pre-built `CardSearchIndex` map. The deprecated
/// per-call index rebuild has been dropped in this package — pre-build with
/// `BuildCardSearchIndexUseCase.execute(cards:)` once and pass the result here.
public struct FilterCardsUseCase: Sendable {
    private let resolveCardFormatLegalityUseCase: ResolveCardFormatLegalityUseCase
    private let banLists: FormatBanLists

    public init(
        resolveCardFormatLegalityUseCase: ResolveCardFormatLegalityUseCase = ResolveCardFormatLegalityUseCase(),
        banLists: FormatBanLists = .empty
    ) {
        self.resolveCardFormatLegalityUseCase = resolveCardFormatLegalityUseCase
        self.banLists = banLists
    }

    public func execute(
        cards: [PokemonCard],
        index: [PokemonCard.ID: CardSearchIndex],
        filter: CardFilter
    ) -> [PokemonCard] {
        let normalizedQuery = filter.query.normalizedForSearch
        let printingReference = recognizedReference(normalizedQuery, cards: cards)
        return cards.filter { card in
            guard let cardIndex = index[card.id] else { return false }
            return matches(card: card, index: cardIndex, filter: filter, normalizedQuery: normalizedQuery, printingReference: printingReference)
        }
    }

    public struct Output: Sendable, Equatable {
        public let cards: [PokemonCard]
        public let totalCount: Int

        public var isTruncated: Bool { totalCount > cards.count }

        public init(cards: [PokemonCard], totalCount: Int) {
            self.cards = cards
            self.totalCount = totalCount
        }
    }

    /// Capped variant for the Search screen: one pass counts every match
    /// but only materializes the first `limit`, so a broad query over the
    /// whole catalog never builds (or diffs) an unbounded result array.
    /// The total lets the UI declare the truncation. Returns `nil` when
    /// the calling task is cancelled mid-scan, so a superseded keystroke
    /// never publishes partial results.
    public func execute(
        cards: [PokemonCard],
        index: [PokemonCard.ID: CardSearchIndex],
        filter: CardFilter,
        limit: Int,
        include: @Sendable (PokemonCard) -> Bool = { _ in true }
    ) -> Output? {
        let normalizedQuery = filter.query.normalizedForSearch
        let printingReference = recognizedReference(normalizedQuery, cards: cards)
        let cap = max(0, limit)
        var matched: [PokemonCard] = []
        matched.reserveCapacity(min(cap, cards.count))
        var totalCount = 0
        for (offset, card) in cards.enumerated() {
            if offset % 512 == 0, Task.isCancelled { return nil }
            guard let cardIndex = index[card.id],
                  matches(card: card, index: cardIndex, filter: filter, normalizedQuery: normalizedQuery, printingReference: printingReference),
                  include(card)
            else { continue }
            totalCount += 1
            if matched.count < cap { matched.append(card) }
        }
        return Output(cards: matched, totalCount: totalCount)
    }

    public struct PrintingOutput: Sendable, Equatable {
        public let slots: [CatalogPrintingSlot]
        public let totalCount: Int
    }

    /// Search limits physical printings, not finish rows. Count all unique
    /// matching identities, but retain full variants only for the first page
    /// of identities. Stable first-seen ordering matches the input catalog.
    public func executeGrouped(
        cards: [PokemonCard], index: [PokemonCard.ID: CardSearchIndex], filter: CardFilter, limit: Int
    ) -> PrintingOutput? {
        let normalizedQuery = filter.query.normalizedForSearch
        let printingReference = recognizedReference(normalizedQuery, cards: cards)
        let cap = max(0, limit)
        var seen = Set<CatalogPrintingIdentity>()
        var order: [CatalogPrintingIdentity] = []
        for (offset, card) in cards.enumerated() {
            if offset.isMultiple(of: 512), Task.isCancelled { return nil }
            guard let cardIndex = index[card.id],
                  self.matches(card: card, index: cardIndex, filter: filter, normalizedQuery: normalizedQuery, printingReference: printingReference)
            else { continue }
            let identity = CatalogPrintingIdentity(card: card)
            if seen.insert(identity).inserted, order.count < cap { order.append(identity) }
        }
        let selected = Set(order)
        var matches: [CatalogPrintingIdentity: [PokemonCard]] = [:]
        if !selected.isEmpty {
            // A filter selects the printing; other finishes in that exact
            // printing remain available without consuming the result cap.
            for (offset, card) in cards.enumerated() {
                if offset.isMultiple(of: 512), Task.isCancelled { return nil }
                let identity = CatalogPrintingIdentity(card: card)
                if selected.contains(identity) { matches[identity, default: []].append(card) }
            }
        }
        let slots = order.compactMap { identity -> CatalogPrintingSlot? in
            let variants = (matches[identity] ?? []).sorted {
                let left = $0.foil?.sortPriority ?? 0, right = $1.foil?.sortPriority ?? 0
                return left == right ? $0.id < $1.id : left < right
            }
            guard let representative = variants.first else { return nil }
            return CatalogPrintingSlot(identity: identity, representative: representative, variants: variants)
        }
        return PrintingOutput(slots: slots, totalCount: seen.count)
    }

    // MARK: - Matchers

    /// Only interpret a two-token phrase as a printing reference when the
    /// set is actually present in this catalog. Otherwise preserve normal
    /// gameplay/name text search (e.g. "Discard 2").
    private func recognizedReference(_ query: String, cards: [PokemonCard]) -> CardPrintingSearchReference? {
        guard let reference = CardPrintingSearchReference(query),
              cards.contains(where: { reference.matchesSet(code: $0.setCode, abbreviation: $0.setAbbreviation) })
        else { return nil }
        return reference
    }

    private func matches(
        card: PokemonCard, index: CardSearchIndex, filter: CardFilter, normalizedQuery: String,
        printingReference: CardPrintingSearchReference?
    ) -> Bool {
        if let printingReference {
            guard printingReference.matches(card) else { return false }
        } else if !index.matches(normalizedQuery: normalizedQuery) { return false }
        if !filter.cardTypes.isEmpty, !filter.cardTypes.contains(card.cardType) { return false }
        if !filter.tags.isEmpty, !filter.tags.isSubset(of: index.tags) { return false }
        if !filter.energyTypes.isEmpty, filter.energyTypes.isDisjoint(with: index.energyTypes) { return false }
        if let minDamage = filter.minimumDamage {
            guard let max = index.maxAttackDamage, max >= minDamage else { return false }
        }
        if let maxRetreat = filter.maximumRetreatCost {
            guard let retreat = index.retreatCost, retreat <= maxRetreat else { return false }
        }
        if filter.onlyCardsWithAbilities, !index.tags.contains(.hasAbility) { return false }
        if filter.onlyCardsWithAttacks, !index.tags.contains(.hasAttack) { return false }
        if let format = filter.formatFilter.deckFormat,
           !resolveCardFormatLegalityUseCase.execute(
               card: card, format: format, banList: banLists.banList(for: format)
           ) {
            return false
        }
        return true
    }
}
