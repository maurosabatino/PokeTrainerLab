import Foundation

struct CardAttack: Hashable {
    let name: String
    let text: String?
    let cost: [EnergyType]
    let damage: CardDamage?
}
