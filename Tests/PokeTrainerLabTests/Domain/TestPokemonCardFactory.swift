import Foundation
@testable import PokeTrainerLab

enum TestPokemonCardFactory {
    static func make(
        id: String,
        name: String,
        cardType: CardType,
        setCode: String,
        collectorNumber: String,
        functionalCardID: String,
        deckLimitID: String,
        regulationMark: String? = nil,
        ruleIdentity: CardRuleIdentity = CardRuleIdentity(),
        foil: CardFoil? = nil,
        energyDetails: EnergyDetails? = nil,
        setAbbreviation: String = ""
    ) -> PokemonCard {
        PokemonCard(
            id: id,
            identity: CardIdentity(
                variantID: id,
                functionalCardID: functionalCardID,
                deckLimitID: deckLimitID,
                localizedNameKey: "localized_\(cardType.rawValue)_\(name.normalizedForSearch)_en-US",
                archetypeID: functionalCardID
            ),
            name: name,
            cardType: cardType,
            language: CardLanguage(identifier: "en-US"),
            setCode: setCode,
            setAbbreviation: setAbbreviation,
            setIcon: nil,
            regulationMark: regulationMark,
            collectorNumber: CollectorNumber(
                full: "\(collectorNumber)/999",
                numerator: collectorNumber,
                denominator: "999",
                numeric: Int(collectorNumber)
            ),
            rarity: nil,
            foil: foil,
            ruleIdentity: ruleIdentity,
            sourceMetadata: CardSourceMetadata(
                provider: .malie,
                rawTags: [],
                rawSubtype: nil
            ),
            images: CardImages(
                front: nil,
                foil: nil,
                etch: nil
            ),
            pokemonDetails: nil,
            trainerDetails: nil,
            energyDetails: energyDetails,
            rules: []
        )
    }
}
