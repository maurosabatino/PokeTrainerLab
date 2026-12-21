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
        return cards.filter { card in
            guard let cardIndex = index[card.id] else { return false }
            return matches(card: card, index: cardIndex, filter: filter, normalizedQuery: normalizedQuery)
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
        let cap = max(0, limit)
        var matched: [PokemonCard] = []
        matched.reserveCapacity(min(cap, cards.count))
        var totalCount = 0
        for (offset, card) in cards.enumerated() {
            if offset % 512 == 0, Task.isCancelled { return nil }
            guard let cardIndex = index[card.id],
                  matches(card: card, index: cardIndex, filter: filter, normalizedQuery: normalizedQuery),
                  include(card)
            else { continue }
            totalCount += 1
            if matched.count < cap { matched.append(card) }
        }
        return Output(cards: matched, totalCount: totalCount)
    }

    // MARK: - Matchers

    private func matches(
        card: PokemonCard, index: CardSearchIndex, filter: CardFilter, normalizedQuery: String
    ) -> Bool {
        if !index.matches(normalizedQuery: normalizedQuery) { return false }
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
