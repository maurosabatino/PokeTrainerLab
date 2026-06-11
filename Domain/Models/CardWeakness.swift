import Foundation

struct CardWeakness: Hashable {
    let types: [EnergyType]
    let operatorSymbol: String?
    let amount: Int?
}
