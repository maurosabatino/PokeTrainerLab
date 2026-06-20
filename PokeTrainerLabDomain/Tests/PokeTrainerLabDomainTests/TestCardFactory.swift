import Foundation
@testable import PokeTrainerLabDomain

/// Test-only factory that builds `PokemonCard`s with sensible defaults.
/// Uses a config struct instead of a long parameter list (audit §9.4 lesson).
enum TestCardFactory {
    struct Config {
        var id: String = "set1-1"
        var name: String = "Bulbasaur"
        var cardType: CardType = .pokemon
        var setCode: String = "set1"
        var setAbbreviation: String = "SET"
        var collectorNumberFull: String = "1/100"
        var collectorNumberNumerator: String = "1"
        var collectorNumberDenominator: String = "100"
        var collectorNumberNumeric: Int? = 1
        var functionalCardID: String? = nil
        var deckLimitID: String? = nil
        var regulationMark: String? = "I"
        var ruleMarks: Set<CardRuleMark> = []
        var foil: CardFoil? = nil
        var energyKind: EnergyCardKind? = nil
        var pokemonStage: String? = "Basic"
        var retreatCost: Int? = 1
        var hp: Int? = 60
        var trainerSubtype: TrainerSubtype? = nil
        var attacks: [CardAttack] = []
        var abilities: [CardAbility] = []
    }

    static func make(_ config: Config = .init()) -> PokemonCard {
        let funcID = config.functionalCardID ?? "func_\(config.name.lowercased())"
        let deckLimitID = config.deckLimitID ?? "deck_\(config.name.lowercased())"
        let identity = CardIdentity(
            variantID: config.id,
            functionalCardID: funcID,
            deckLimitID: deckLimitID,
            localizedNameKey: "loc_\(config.name.lowercased())"
        )
        var rules: [CardRuleBlock] = config.attacks.map { .attack($0) }
        rules.append(contentsOf: config.abilities.map { .ability($0) })
        return PokemonCard(
            id: config.id,
            identity: identity,
            name: config.name,
            cardType: config.cardType,
            language: .english,
            setCode: config.setCode,
            setAbbreviation: config.setAbbreviation,
            regulationMark: config.regulationMark,
            collectorNumber: CollectorNumber(
                full: config.collectorNumberFull,
                numerator: config.collectorNumberNumerator,
                denominator: config.collectorNumberDenominator,
                numeric: config.collectorNumberNumeric
            ),
            foil: config.foil,
            ruleIdentity: CardRuleIdentity(marks: config.ruleMarks),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: nil),
            pokemonDetails: config.cardType == .pokemon
                ? PokemonDetails(stage: config.pokemonStage, hp: config.hp, retreatCost: config.retreatCost)
                : nil,
            trainerDetails: config.cardType == .trainer
                ? TrainerDetails(subtype: config.trainerSubtype ?? .unknown, rawSubtype: nil)
                : nil,
            energyDetails: config.cardType == .energy
                ? EnergyDetails(kind: config.energyKind ?? .basic)
                : nil,
            rules: rules
        )
    }
}
