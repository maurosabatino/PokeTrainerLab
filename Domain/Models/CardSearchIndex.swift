import Foundation

struct CardSearchIndex: Hashable {
    let cardID: PokemonCard.ID
    let variantID: String
    let functionalCardID: String
    let deckLimitID: String
    let localizedNameKey: String
    let normalizedText: String
    let category: CardCategory
    let tags: Set<CompetitiveTag>
    let attackNames: [String]
    let abilityNames: [String]
    let maxAttackDamage: Int?
    let retreatCost: Int?
    let energyTypes: Set<EnergyType>

    func matches(_ query: String) -> Bool {
        let normalizedQuery = query.normalizedForSearch

        guard !normalizedQuery.isEmpty else {
            return true
        }

        return normalizedText.contains(normalizedQuery)
    }
}

extension String {
    var normalizedForSearch: String {
        folding(
            options: [
                .diacriticInsensitive,
                .caseInsensitive
            ],
            locale: .current
        )
        .lowercased()
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
