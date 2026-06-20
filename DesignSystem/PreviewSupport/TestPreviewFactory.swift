import Foundation
import PokeTrainerLabDomain

enum TestPreviewFactory {
    static func card() -> PokemonCard {
        PokemonCard(
            id: "preview_001",
            identity: CardIdentity(
                variantID: "preview_001",
                functionalCardID: "preview_functional_001",
                deckLimitID: "preview_decklimit_001",
                localizedNameKey: "preview_spinarak",
                archetypeID: "preview_archetype_001"
            ),
            name: "Spinarak",
            cardType: .pokemon,
            language: CardLanguage.appDefault,
            setCode: "me3",
            setAbbreviation: "MEE",
            setIcon: nil,
            regulationMark: nil,
            collectorNumber: CollectorNumber(
                full: "001/088",
                numerator: "001",
                denominator: "088",
                numeric: 1
            ),
            rarity: nil,
            foil: nil,
            ruleIdentity: CardRuleIdentity(),
            sourceMetadata: CardSourceMetadata(
                provider: .malie,
                rawTags: [],
                rawSubtype: nil
            ),
            images: CardImages(
                front: URL(string: "https://storage.googleapis.com/malie-io/tcgl/cards/me3/it_IT/me3_1.png"),
                foil: nil,
                etch: nil
            ),
            pokemonDetails: nil,
            trainerDetails: nil,
            energyDetails: nil,
            rules: []
        )
    }
}
