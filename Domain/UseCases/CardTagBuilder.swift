import Foundation

enum CardTagBuilder {
    static func buildTags(
        card: PokemonCard,
        category: CardCategory,
        attackRules: [CardAttack],
        abilityRules: [CardAbility],
        maxAttackDamage: Int?
    ) -> Set<CompetitiveTag> {
        var tags = Set<CompetitiveTag>()

        addCategoryTags(category: category, tags: &tags)
        addTrainerTags(card: card, tags: &tags)
        addRuleIdentityTags(card: card, tags: &tags)
        addRuleTags(attackRules: attackRules, abilityRules: abilityRules, maxAttackDamage: maxAttackDamage, tags: &tags)
        addRetreatTags(card: card, tags: &tags)
        addTextBasedTags(card: card, tags: &tags)

        return tags
    }

    private static func addCategoryTags(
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

    private static func addTrainerTags(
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

    private static func addRuleIdentityTags(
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

    private static func addRuleTags(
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

    private static func addRetreatTags(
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

    private static func addTextBasedTags(
        card: PokemonCard,
        tags: inout Set<CompetitiveTag>
    ) {
        let text = cardRulesText(card)

        for (tag, keywords) in TextKeywords.tagKeywords where containsAny(text, keywords: keywords) {
            tags.insert(tag)
        }
    }

    private static func cardRulesText(_ card: PokemonCard) -> String {
        card.rules.map { rule in
            switch rule {
            case let .attack(attack): attack.text
            case let .ability(ability): ability.text
            case let .textBox(textBox), let .reminder(textBox), let .unknown(textBox): textBox.text
            }
        }
        .compactMap { $0 }
        .joined(separator: " ")
        .normalizedForSearch
    }

    private static func containsAny(
        _ text: String,
        keywords: [String]
    ) -> Bool {
        keywords.contains { text.contains($0.normalizedForSearch) }
    }
}

private enum TextKeywords {
    static let tagKeywords: [CompetitiveTag: [String]] = [
        .searchCard: ["cerca", "search", "prendi", "metti nella tua mano"],
        .drawSupport: ["pesca", "draw", "carte"],
        .energyAcceleration: ["energia", "energy", "assegna", "attach"],
        .switching: ["scambia", "switch", "panchina", "bench"],
        .healing: ["cura", "guarisci", "healing", "heal"],
        .disruption: ["scarta", "discard", "avversario", "opponent"]
    ]
}
