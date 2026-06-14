import Foundation

struct FilterCardsUseCase {
    private let buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase

    init(buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase = BuildCardSearchIndexUseCase()) {
        self.buildCardSearchIndexUseCase = buildCardSearchIndexUseCase
    }

    // MARK: - USAGE: pre-build the search index with BuildCardSearchIndexUseCase

    /// and pass it to execute(cards:index:filter:) on every call.
    /// This overload rebuilds the full index on every invocation — O(n) per filter.
    /// Use only when an index is not available (e.g., one-off filtering of a small set).
    @available(
        *,
        deprecated,
        renamed: "execute(cards:index:filter:)",
        message: "Pre-build the index with BuildCardSearchIndexUseCase and pass it to avoid per-call rebuilding."
    )
    func execute(
        cards: [PokemonCard],
        filter: CardFilter
    ) -> [PokemonCard] {
        let indexes = buildCardSearchIndexUseCase.execute(cards: cards)
        return execute(cards: cards, index: indexes, filter: filter)
    }

    func execute(
        cards: [PokemonCard],
        index: [PokemonCard.ID: CardSearchIndex],
        filter: CardFilter
    ) -> [PokemonCard] {
        cards.filter { card in
            guard let cardIndex = index[card.id] else {
                return false
            }

            return matches(
                card: card,
                index: cardIndex,
                filter: filter
            )
        }
    }

    private func matches(
        card: PokemonCard,
        index: CardSearchIndex,
        filter: CardFilter
    ) -> Bool {
        if !index.matches(filter.query) {
            return false
        }

        if !filter.cardTypes.isEmpty, !filter.cardTypes.contains(card.cardType) {
            return false
        }

        if !filter.tags.isEmpty, !filter.tags.isSubset(of: index.tags) {
            return false
        }

        if !filter.energyTypes.isEmpty, filter.energyTypes.isDisjoint(with: index.energyTypes) {
            return false
        }

        if let minimumDamage = filter.minimumDamage {
            guard let maxAttackDamage = index.maxAttackDamage, maxAttackDamage >= minimumDamage else {
                return false
            }
        }

        if let maximumRetreatCost = filter.maximumRetreatCost {
            guard let retreatCost = index.retreatCost, retreatCost <= maximumRetreatCost else {
                return false
            }
        }

        if filter.onlyCardsWithAbilities, !index.tags.contains(.hasAbility) {
            return false
        }

        if filter.onlyCardsWithAttacks, !index.tags.contains(.hasAttack) {
            return false
        }

        return true
    }
}
