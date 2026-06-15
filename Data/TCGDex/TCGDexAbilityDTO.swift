import Foundation

struct TCGDexAbilityDTO: Codable {
    let type: String?
    let name: String
    let effect: String?
}

extension TCGDexAbilityDTO {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decodeIfPresent(String.self, forKey: .type)
        name = (try container.decodeIfPresent(String.self, forKey: .name)) ?? ""
        effect = try container.decodeIfPresent(String.self, forKey: .effect)
    }
}
