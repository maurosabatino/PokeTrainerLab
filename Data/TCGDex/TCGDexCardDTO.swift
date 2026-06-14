import Foundation

struct TCGDexCardDTO: Codable {
    let id: String
    let localId: String
    let name: String
    let image: String?
    let effect: String?
    let category: String?
    let hp: Int?
    let types: [String]?
    let evolveFrom: String?
    let stage: String?
    let suffix: String?
    let description: String?
    let retreat: Int?
    let regulationMark: String?
    let rarity: String?
    let illustrator: String?
    let trainerType: String?
    let energyType: String?
    let variants: TCGDexVariantsDTO?
    let attacks: [TCGDexAttackDTO]?
    let abilities: [TCGDexAbilityDTO]?
    let weaknesses: [TCGDexWeaknessDTO]?
    let resistances: [TCGDexWeaknessDTO]?
    let legal: TCGDexLegalDTO?
    let set: TCGDexSetRefDTO?
}

struct TCGDexVariantsDTO: Codable {
    let normal: Bool?
    let holo: Bool?
    let reverse: Bool?
    let firstEdition: Bool?
    let wPromo: Bool?
}

struct TCGDexAttackDTO: Codable {
    let name: String
    let cost: [String]?
    let damage: String?
    let effect: String?
}

struct TCGDexAbilityDTO: Codable {
    let type: String?
    let name: String
    let effect: String?
}

struct TCGDexWeaknessDTO: Codable {
    let type: String
    let value: String?
}

struct TCGDexLegalDTO: Codable {
    let standard: Bool?
    let expanded: Bool?
}

struct TCGDexSetRefDTO: Codable {
    let id: String
    let name: String
}
