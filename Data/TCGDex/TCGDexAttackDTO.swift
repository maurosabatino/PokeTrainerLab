import Foundation

struct TCGDexAttackDTO: Codable {
    let name: String
    let cost: [String]?
    let damage: String?
    let effect: String?
}

extension TCGDexAttackDTO {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = (try container.decodeIfPresent(String.self, forKey: .name)) ?? ""
        cost = try container.decodeIfPresent([String].self, forKey: .cost)
        effect = try container.decodeIfPresent(String.self, forKey: .effect)

        // TCGDex inconsistency: plain numeric damage (120) is sent as Int,
        // damage with modifiers ("120+", "×20") is sent as String.
        if let intValue = try? container.decode(Int.self, forKey: .damage) {
            damage = String(intValue)
        } else {
            damage = try container.decodeIfPresent(String.self, forKey: .damage)
        }
    }
}
