import Foundation

// Internal DTOs — never leaked outside the data source layer. Every field is
// optional because TCGDex omits keys for missing data rather than sending nulls,
// and adding a required field anywhere would crash decoding on real responses.

struct TCGDexSeriesDTO: Decodable {
    let id: String
    let name: String
    let logo: String?
    let numberOfSet: Int
}

struct TCGDexSetListEntryDTO: Decodable {
    let id: String
    let name: String?
    let logo: String?
    let symbol: String?
    let cardCount: TCGDexCardCountDTO?
}

struct TCGDexSetDetailDTO: Decodable {
    let id: String
    let name: String?
    let logo: String?
    let symbol: String?
    let releaseDate: String?
    let cardCount: TCGDexCardCountDTO?
    let abbreviation: TCGDexAbbreviationDTO?
    let serie: TCGDexSeriesRefDTO?
    let legal: TCGDexLegalDTO?
    let cards: [TCGDexCardSummaryDTO]?
}

struct TCGDexCardCountDTO: Decodable {
    let total: Int?
    let official: Int?
}

struct TCGDexAbbreviationDTO: Decodable {
    let official: String?
}

struct TCGDexSeriesRefDTO: Decodable {
    let id: String?
    let name: String?
}

struct TCGDexLegalDTO: Decodable {
    let standard: Bool?
    let expanded: Bool?
}

struct TCGDexCardSummaryDTO: Decodable {
    let id: String?
    let localId: String?
    let name: String?
    let image: String?
}

struct TCGDexCardDetailDTO: Decodable {
    let id: String?
    let localId: String?
    let name: String?
    let image: String?
    let category: String?
    let illustrator: String?
    let rarity: String?
    let hp: Int?
    let evolveFrom: String?
    let stage: String?
    let retreat: Int?
    let description: String?
    let dexId: [Int]?
    let types: [String]?
    let regulationMark: String?
    let suffix: String?
    let trainerType: String?
    let energyType: String?
    let abilities: [TCGDexAbilityDTO]?
    let attacks: [TCGDexAttackDTO]?
    let weaknesses: [TCGDexWeaknessDTO]?
    let resistances: [TCGDexWeaknessDTO]?
    let legal: TCGDexLegalDTO?
    let variants: TCGDexVariantsDTO?
    let set: TCGDexSetRefDTO?
}

struct TCGDexAbilityDTO: Decodable {
    let type: String?
    let name: String?
    let effect: String?
}

struct TCGDexAttackDTO: Decodable {
    let name: String?
    let cost: [String]?
    let damage: TCGDexDamageDTO?
    let effect: String?
}

/// Damage arrives either as Int (`100`) or String (`"100"`, `"30×"`, `"10+"`).
/// Decode both shapes into a canonical string.
struct TCGDexDamageDTO: Decodable, Equatable {
    let rawValue: String?

    init(rawValue: String?) {
        self.rawValue = rawValue
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let int = try? container.decode(Int.self) {
            self.rawValue = String(int)
        } else if let string = try? container.decode(String.self) {
            self.rawValue = string
        } else if container.decodeNil() {
            self.rawValue = nil
        } else {
            self.rawValue = nil
        }
    }
}

struct TCGDexWeaknessDTO: Decodable {
    let type: String?
    let value: String?
}

struct TCGDexVariantsDTO: Decodable {
    let firstEdition: Bool?
    let holo: Bool?
    let normal: Bool?
    let reverse: Bool?
    let wPromo: Bool?
}

struct TCGDexSetRefDTO: Decodable {
    let id: String?
    let name: String?
}
