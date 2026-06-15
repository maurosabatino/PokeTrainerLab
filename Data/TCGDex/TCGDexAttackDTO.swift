import Foundation

struct TCGDexAttackDTO: Codable {
    let name: String
    let cost: [String]?
    let damage: String?
    let effect: String?
}
