import Foundation

/// Filters cards using a pre-built `CardSearchIndex` map. The deprecated
/// per-call index rebuild has been dropped in this package — pre-build with
/// `BuildCardSearchIndexUseCase.execute(cards:)` once and pass the result here.
public struct FilterCardsUseCase: Sendable {
    public init() {}

    public func execute(
        cards: [PokemonCard],
        index: [PokemonCard.ID: CardSearchIndex],
        filter: CardFilter
    ) -> [PokemonCard] {
        cards.filter { card in
            guard let cardIndex = index[card.id] else { return false }
            return matches(card: card, index: cardIndex, filter: filter)
        }
    }

    // MARK: - Matchers

    private func matches(card: PokemonCard, index: CardSearchIndex, filter: CardFilter) -> Bool {
        if !index.matches(filter.query) { return false }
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
        return true
    }
}
