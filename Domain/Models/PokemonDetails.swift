import Foundation

struct PokemonDetails: Hashable {
    let stage: String?
    let stageText: String?
    let hp: Int?
    let types: [EnergyType]
    let weakness: CardWeakness?
    let retreatCost: Int?
}
