import Foundation
import PokeTrainerLabDomain

/// Preview fixture with an invented creature: no official names or artwork
/// in previews/mockups. Real card images come from catalog data at runtime.
enum TestPreviewFactory {
    static func card() -> PokemonCard {
        PokemonCard(
            id: "preview_001",
            identity: CardIdentity(
                variantID: "preview_001",
                functionalCardID: "preview_functional_001",
                deckLimitID: "preview_decklimit_001",
                localizedNameKey: "preview_foglietta",
                archetypeID: "preview_archetype_001"
            ),
            name: "Foglietta",
            cardType: .pokemon,
            language: CardLanguage.appDefault,
            setCode: "preview",
            setAbbreviation: "PRV",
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
                front: nil,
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
