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
            tags: buildTags(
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
                [
                    attack.name,
                    attack.text
                ]
                .compactMap { $0 }
                .joined(separator: " ")

            case let .ability(ability):
                [
                    ability.name,
                    ability.text
                ]
                .compactMap { $0 }
                .joined(separator: " ")

            case let .textBox(textBox),
                 let .reminder(textBox),
                 let .unknown(textBox):
                [
                    textBox.name,
                    textBox.text
                ]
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

    private func buildTags(
        card: PokemonCard,
        category: CardCategory,
        attackRules: [CardAttack],
        abilityRules: [CardAbility],
        maxAttackDamage: Int?
    ) -> Set<CompetitiveTag> {
        var tags = Set<CompetitiveTag>()

        addCategoryTags(
            category: category,
            tags: &tags
        )

        addTrainerTags(
            card: card,
            tags: &tags
        )

        addRuleIdentityTags(
            card: card,
            tags: &tags
        )

        addRuleTags(
            attackRules: attackRules,
            abilityRules: abilityRules,
            maxAttackDamage: maxAttackDamage,
            tags: &tags
        )

        addRetreatTags(
            card: card,
            tags: &tags
        )

        addTextBasedTags(
            card: card,
            tags: &tags
        )

        return tags
    }

    private func addCategoryTags(
        category: CardCategory,
        tags: inout Set<CompetitiveTag>
    ) {
        switch category {
        case let .pokemon(stage):
            tags.insert(.pokemon)

            if let stage {
                let normalizedStage = stage.normalizedForSearch

                if normalizedStage.contains("basic") || normalizedStage.contains("base") {
                    tags.insert(.basicPokemon)
                } else {
                    tags.insert(.evolutionPokemon)
                }
            }

        case .trainer:
            tags.insert(.trainer)

        case .energy:
            tags.insert(.energy)

        case .unknown:
            break
        }
    }

    private func addTrainerTags(
        card: PokemonCard,
        tags: inout Set<CompetitiveTag>
    ) {
        guard let trainerDetails = card.trainerDetails else {
            return
        }

        switch trainerDetails.subtype {
        case .item:
            tags.insert(.item)
        case .supporter:
            tags.insert(.supporter)
        case .stadium:
            tags.insert(.stadium)
        case .tool:
            tags.insert(.tool)
        case .technicalMachine:
            tags.insert(.technicalMachine)
        case .unknown:
            break
        }
    }

    private func addRuleIdentityTags(
        card: PokemonCard,
        tags: inout Set<CompetitiveTag>
    ) {
        if card.ruleIdentity.contains(.pokemonEx) {
            tags.insert(.pokemonEx)
        }

        if card.ruleIdentity.contains(.megaPokemonEx) {
            tags.insert(.megaPokemonEx)
        }

        if card.ruleIdentity.contains(.aceSpec) {
            tags.insert(.aceSpec)
        }

        if card.ruleIdentity.contains(.radiant) {
            tags.insert(.radiant)
        }
    }

    private func addRuleTags(
        attackRules: [CardAttack],
        abilityRules: [CardAbility],
        maxAttackDamage: Int?,
        tags: inout Set<CompetitiveTag>
    ) {
        if !attackRules.isEmpty {
            tags.insert(.hasAttack)
        }

        if !abilityRules.isEmpty {
            tags.insert(.hasAbility)
        }

        if let maxAttackDamage, maxAttackDamage >= 120 {
            tags.insert(.highDamage)
        }
    }

    private func addRetreatTags(
        card: PokemonCard,
        tags: inout Set<CompetitiveTag>
    ) {
        guard let retreatCost = card.pokemonDetails?.retreatCost else {
            return
        }

        if retreatCost == 0 {
            tags.insert(.freeRetreat)
        }

        if retreatCost <= 1 {
            tags.insert(.lowRetreat)
        }
    }

    private func addTextBasedTags(
        card: PokemonCard,
        tags: inout Set<CompetitiveTag>
    ) {
        let text = card.rules.map { rule in
            switch rule {
            case let .attack(attack):
                attack.text

            case let .ability(ability):
                ability.text

            case let .textBox(textBox),
                 let .reminder(textBox),
                 let .unknown(textBox):
                textBox.text
            }
        }
        .compactMap { $0 }
        .joined(separator: " ")
        .normalizedForSearch

        if containsAny(
            text,
            keywords: [
                "cerca",
                "search",
                "prendi",
                "metti nella tua mano"
            ]
        ) {
            tags.insert(.searchCard)
        }

        if containsAny(
            text,
            keywords: [
                "pesca",
                "draw",
                "carte"
            ]
        ) {
            tags.insert(.drawSupport)
        }

        if containsAny(
            text,
            keywords: [
                "energia",
                "energy",
                "assegna",
                "attach"
            ]
        ) {
            tags.insert(.energyAcceleration)
        }

        if containsAny(
            text,
            keywords: [
                "scambia",
                "switch",
                "panchina",
                "bench"
            ]
        ) {
            tags.insert(.switching)
        }

        if containsAny(
            text,
            keywords: [
                "cura",
                "guarisci",
                "healing",
                "heal"
            ]
        ) {
            tags.insert(.healing)
        }

        if containsAny(
            text,
            keywords: [
                "scarta",
                "discard",
                "avversario",
                "opponent"
            ]
        ) {
            tags.insert(.disruption)
        }
    }

    private func containsAny(
        _ text: String,
        keywords: [String]
    ) -> Bool {
        keywords.contains { keyword in
            text.contains(keyword.normalizedForSearch)
        }
    }
}

private extension CardRuleBlock {
    var attack: CardAttack? {
        switch self {
        case let .attack(attack):
            attack

        case .ability,
             .textBox,
             .reminder,
             .unknown:
            nil
        }
    }

    var ability: CardAbility? {
        switch self {
        case let .ability(ability):
            ability

        case .attack,
             .textBox,
             .reminder,
             .unknown:
            nil
        }
    }
}
