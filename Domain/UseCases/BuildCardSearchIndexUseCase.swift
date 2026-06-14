import Foundation

struct BuildCardSearchIndexUseCase {
    func execute(cards: [PokemonCard]) -> [PokemonCard.ID: CardSearchIndex] {
        Dictionary(
            uniqueKeysWithValues: cards.map { card in
                (
                    card.id,
                    buildIndex(for: card)
                )
            }
        )
    }

    func execute(card: PokemonCard) -> CardSearchIndex {
        buildIndex(for: card)
    }

    private func buildIndex(for card: PokemonCard) -> CardSearchIndex {
        let category = buildCategory(for: card)
        let attackRules = card.rules.compactMap(\.attack)
        let abilityRules = card.rules.compactMap(\.ability)

        let attackNames = attackRules.map(\.name)
        let abilityNames = abilityRules.map(\.name)
        let maxAttackDamage = attackRules
            .compactMap(\.damage?.amount)
            .max()

        let energyTypes = buildEnergyTypes(
            card: card,
            attacks: attackRules
        )

        return CardSearchIndex(
            cardID: card.id,
            variantID: card.identity.variantID,
            functionalCardID: card.identity.functionalCardID,
            deckLimitID: card.identity.deckLimitID,
            localizedNameKey: card.identity.localizedNameKey,
            normalizedText: buildNormalizedText(
                card: card,
                attackNames: attackNames,
                abilityNames: abilityNames
            ),
            category: category,
            tags: CardTagBuilder.buildTags(
                card: card,
                category: category,
                attackRules: attackRules,
                abilityRules: abilityRules,
                maxAttackDamage: maxAttackDamage
            ),
            attackNames: attackNames,
            abilityNames: abilityNames,
            maxAttackDamage: maxAttackDamage,
            retreatCost: card.pokemonDetails?.retreatCost,
            energyTypes: energyTypes
        )
    }

    private func buildCategory(for card: PokemonCard) -> CardCategory {
        switch card.cardType {
        case .pokemon:
            .pokemon(stage: card.pokemonDetails?.stage)

        case .trainer:
            .trainer(subtype: card.trainerDetails?.rawSubtype)

        case .energy:
            .energy

        case .unknown:
            .unknown
        }
    }

    private func buildEnergyTypes(
        card: PokemonCard,
        attacks: [CardAttack]
    ) -> Set<EnergyType> {
        var energyTypes = Set<EnergyType>()

        if let pokemonDetails = card.pokemonDetails {
            energyTypes.formUnion(pokemonDetails.types)
        }

        for attack in attacks {
            energyTypes.formUnion(attack.cost)
        }

        return energyTypes
    }

    private func buildNormalizedText(
        card: PokemonCard,
        attackNames: [String],
        abilityNames: [String]
    ) -> String {
        let rulesText = card.rules.map { rule in
            switch rule {
            case let .attack(attack):
                [attack.name, attack.text]
                    .compactMap { $0 }
                    .joined(separator: " ")

            case let .ability(ability):
                [ability.name, ability.text]
                    .compactMap { $0 }
                    .joined(separator: " ")

            case let .textBox(textBox),
                 let .reminder(textBox),
                 let .unknown(textBox):
                [textBox.name, textBox.text]
                    .compactMap { $0 }
                    .joined(separator: " ")
            }
        }

        return [
            card.name,
            card.identity.variantID,
            card.identity.functionalCardID,
            card.identity.deckLimitID,
            card.identity.localizedNameKey,
            card.identity.archetypeID,
            card.collectorNumber.full,
            card.setCode,
            card.language.identifier,
            card.cardType.rawValue,
            card.rarity?.designation,
            card.trainerDetails?.rawSubtype,
            card.sourceMetadata.rawTags.joined(separator: " "),
            card.pokemonDetails?.stage,
            card.pokemonDetails?.types.map(\.rawValue).joined(separator: " "),
            attackNames.joined(separator: " "),
            abilityNames.joined(separator: " "),
            rulesText.joined(separator: " ")
        ]
        .compactMap { $0 }
        .joined(separator: " ")
        .normalizedForSearch
    }

}

// MARK: - CardRuleBlock helpers

private extension CardRuleBlock {
    var attack: CardAttack? {
        switch self {
        case let .attack(attack): attack
        case .ability, .textBox, .reminder, .unknown: nil
        }
    }

    var ability: CardAbility? {
        switch self {
        case let .ability(ability): ability
        case .attack, .textBox, .reminder, .unknown: nil
        }
    }
}
