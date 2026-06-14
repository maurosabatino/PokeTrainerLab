import Foundation

struct PokemonCard: Identifiable, Hashable {
    let id: String
    let identity: CardIdentity
    let name: String
    let cardType: CardType
    let language: CardLanguage
    let setCode: String
    let setAbbreviation: String
    let setIcon: String?
    let regulationMark: String?
    let collectorNumber: CollectorNumber
    let rarity: CardRarity?
    let foil: CardFoil?
    let ruleIdentity: CardRuleIdentity
    let sourceMetadata: CardSourceMetadata
    let images: CardImages
    let pokemonDetails: PokemonDetails?
    let trainerDetails: TrainerDetails?
    let energyDetails: EnergyDetails?
    let rules: [CardRuleBlock]
}
